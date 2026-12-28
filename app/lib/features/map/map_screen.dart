import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/map_tiles.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/members_only_notice.dart';
import '../../core/reference/territory.dart';
import '../capture/location_picker_screen.dart' show defaultMapCenter;
import '../field_days/field_day_card.dart';
import '../onboarding/onboarding_controller.dart';
import '../onboarding/tutorial_model.dart';
import 'map_controls.dart';
import 'map_keys.dart';
import 'map_layers.dart';
import 'map_legend.dart';
import 'map_markers.dart';
import 'map_models.dart';
import 'map_popup.dart';
import 'map_providers.dart';
import 'map_stack_sheet.dart';

const _noAnimation = AnimationsOptions(
  zoom: Duration.zero,
  fitBound: Duration.zero,
  centerMarker: Duration.zero,
  spiderfy: Duration.zero,
);

const _softAnimation = AnimationsOptions(
  zoom: Duration(milliseconds: 280),
  fitBound: Duration(milliseconds: 280),
  centerMarker: Duration.zero,
  spiderfy: Duration.zero,
  fadeInCurve: Curves.easeOutCubic,
  fadeOutCurve: Curves.easeOutCubic,
  clusterExpandCurve: Curves.easeOutCubic,
  clusterCollapseCurve: Curves.easeOutCubic,
);

const _popupFraction = 0.45;
const _popupMaxFraction = 0.6;
const _sectorMaxTextScale = 1.3;

final mapTileLayerProvider = Provider<Widget Function(Basemap)>(
  (ref) =>
      (basemap) => BusardTileLayer(basemap: basemap),
);

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _controller = MapController();
  GeoFix? _fix;
  PositionMode _mode = PositionMode.free;
  StreamSubscription<GeoFix>? _follow;
  bool _legendOpen = false;
  MapItem? _selected;
  MapGroup? _selectedFrom;
  LocationPermissionState _permission = LocationPermissionState.granted;

  Object? _markersKey;
  List<Marker> _markers = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_locate(move: false));
    ref.listenManual(territoryBoundsProvider, (_, _) => _fitTerritory());
  }

  bool _mapReady = false;
  bool _fitted = false;

  void _fitTerritory() {
    if (_fitted || !_mapReady) return;
    final bounds = ref.read(territoryBoundsProvider);
    if (bounds == null) return;
    _fitted = true;
    _controller.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(24)),
    );
  }

  @override
  void dispose() {
    _follow?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<bool> _locate({required bool move}) async {
    final service = ref.read(locationServiceProvider);
    _permission = await service.ensurePermission();
    if (_permission != LocationPermissionState.granted) return false;
    final fix = await service.current();
    if (!mounted || fix == null) return false;
    setState(() => _fix = fix);
    if (move) _controller.move(LatLng(fix.lat, fix.lon), 15);
    return true;
  }

  Future<void> _onPosition() async {
    switch (_mode) {
      case PositionMode.free:
        if (await _locate(move: true)) {
          if (mounted) setState(() => _mode = PositionMode.centered);
        } else if (mounted) {
          final message = switch (_permission) {
            LocationPermissionState.denied ||
            LocationPermissionState.deniedForever => t.map.position.denied,
            LocationPermissionState.serviceDisabled => t.map.position.disabled,
            LocationPermissionState.granted => t.map.position.no_fix,
          };
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(message),
                action: SnackBarAction(
                  key: const ValueKey(MapKeys.positionRetry),
                  label: t.common.retry,
                  onPressed: () => unawaited(_onPosition()),
                ),
              ),
            );
        }
      case PositionMode.centered:
        _follow = ref.read(locationServiceProvider).watch().listen((fix) {
          if (!mounted) return;
          setState(() => _fix = fix);
          _controller.move(LatLng(fix.lat, fix.lon), _controller.camera.zoom);
        });
        setState(() => _mode = PositionMode.following);
      case PositionMode.following:
        unawaited(_follow?.cancel());
        _follow = null;
        setState(() => _mode = PositionMode.free);
    }
  }

  void _stopFollowing() {
    if (_mode == PositionMode.free) return;
    unawaited(_follow?.cancel());
    _follow = null;
    setState(() => _mode = PositionMode.free);
  }

  void _select(MapItem? item, {MapGroup? from}) {
    setState(() {
      _selected = item;
      _selectedFrom = item == null ? null : from;
      if (item != null) _legendOpen = false;
    });
    if (item != null) _revealSelected(item);
  }

  void _revealSelected(MapItem item) {
    if (!_mapReady) return;
    final camera = _controller.camera;
    final shift = camera.size.height * _popupFraction / 2;
    final target = camera.projectAtZoom(LatLng(item.lat, item.lon));
    _controller.move(
      camera.unprojectAtZoom(Offset(target.dx, target.dy + shift)),
      camera.zoom,
    );
  }

  Future<void> _refresh() async {
    await ref.read(remoteMapProvider.notifier).refresh();
    if (!mounted) return;
    final data = ref.read(mapDataProvider);
    if (!data.fromCache) return;
    final fetchedAt = data.fetchedAt;
    final message = fetchedAt == null
        ? t.map.still_offline_empty
        : t.map.still_offline(
            date: SbFormat.shortDate(fetchedAt.toLocal()),
            time: SbFormat.time(fetchedAt.toLocal()),
          );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openLegend() {
    setState(() {
      _legendOpen = true;
      _selected = null;
      _selectedFrom = null;
    });
    ref.read(onboardingProvider.notifier).markTask(FirstStepTask.legend);
  }

  void _closeLegend() => setState(() => _legendOpen = false);

  Future<void> _openStack(
    MapGroup group,
    Set<String> pending,
    String? me,
  ) async {
    final picked = await showMapStackSheet(
      context,
      group,
      pending: pending,
      me: me,
    );
    if (picked != null && mounted) _select(picked, from: group);
  }

  List<Marker> _buildMarkers(
    VisibleMap visible,
    Set<String> pending,
    String? me,
    String? selectedId,
    bool sun,
  ) {
    final key = (visible, pending, me, selectedId, sun);
    if (_markersKey == key) return _markers;
    _markersKey = key;
    final groups = groupMapItems(visible);
    _markers = [
      for (final g in groups)
        exactMarker(
          g,
          pending: pending,
          me: me,
          selectedId: selectedId,
          sun: sun,
          onItem: _select,
          onStack: (g) => _openStack(g, pending, me),
        ),
    ];
    return _markers;
  }

  Marker _sectorLabel(BuildContext context, MapSector s) {
    final sb = context.sb;
    final c = sb.colors;
    final scaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: _sectorMaxTextScale);
    final style = sb.text.label.copyWith(
      color: c.primary,
      fontWeight: FontWeight.w700,
    );
    final painter = TextPainter(
      text: TextSpan(text: s.name, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width + 14;
    final height = painter.height + 6;
    painter.dispose();
    return Marker(
      point: s.labelPoint,
      width: width,
      height: height,
      child: IgnorePointer(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: _sectorMaxTextScale,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            color: c.surface.withValues(alpha: 0.7),
            child: Text(
              s.name,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(mapDataProvider);
    final visible = ref.watch(visibleMapProvider);
    final filters = ref.watch(mapFiltersProvider);
    final remote = ref.watch(remoteMapProvider);
    final pending =
        ref.watch(mapPendingObservationIdsProvider).value ?? const <String>{};
    final me = ref.watch(currentUserProvider)?.pseudonym;
    final sb = context.sb;
    final c = sb.colors;
    final fix = _fix;
    final selected = _selected;
    final markers = _buildMarkers(
      visible,
      pending,
      me,
      selected?.id,
      sb.isSun,
    );
    final fetchedAt = data.fetchedAt;
    final noCache = data.fromCache && fetchedAt == null;
    final everythingEmpty = data.observations.isEmpty && data.nests.isEmpty;

    if (noCache && everythingEmpty) {
      return QaId(
        MapKeys.cacheNotice,
        child: ColoredBox(
          color: c.background,
          child: SbEmptyState(
            illustration: SbIllustrationKind.offline,
            title: t.map.offline_empty.title,
            message: t.map.offline_empty.message,
          ),
        ),
      );
    }

    final countText = t.map.count(
      observations: SbFormat.integer(visible.observations.length),
      nests: SbFormat.integer(visible.nests.length),
    );
    final loading = remote.isLoading;
    final cached = data.fromCache;
    final freshnessLabel = noCache
        ? t.map.no_cache
        : fetchedAt == null
        ? null
        : cached
        ? t.map.cache_notice(
            date: SbFormat.shortDate(fetchedAt.toLocal()),
            time: SbFormat.time(fetchedAt.toLocal()),
          )
        : t.map.fresh_notice(time: SbFormat.time(fetchedAt.toLocal()));
    final showChip = freshnessLabel != null || loading;
    final chipLabel = freshnessLabel ?? t.map.loading;
    final noVisible = visible.observations.isEmpty && visible.nests.isEmpty;
    final filteredEmpty =
        !everythingEmpty && noVisible && filters.hasLayerFilters;
    final trulyEmpty =
        everythingEmpty && !loading && !remote.hasError && !noCache;
    final showError = remote.hasError && !remote.hasValue;

    Widget? chip;
    if (showChip) {
      final freshness = MapFreshnessChip(
        label: chipLabel,
        semanticLabel:
            '$chipLabel. ${loading
                ? t.map.loading
                : cached
                ? t.map.cache_notice_hint
                : t.map.refresh}',
        cached: cached,
        loading: loading,
        onTap: loading ? null : () => unawaited(_refresh()),
      );
      chip = cached ? QaId(MapKeys.cacheNotice, child: freshness) : freshness;
    }

    final box = markerBoxFor(sb.isSun);

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Positioned.fill(
            child: QaId(
              MapKeys.view,
              child: FlutterMap(
                mapController: _controller,
                options: MapOptions(
                  initialCenter: defaultMapCenter,
                  initialZoom: 9,
                  minZoom: 3,
                  maxZoom: 19,
                  onMapReady: () {
                    _mapReady = true;
                    _fitTerritory();
                  },
                  backgroundColor: c.surfaceSunken,
                  onTap: (_, _) {
                    if (_selected != null) _select(null);
                    if (_legendOpen) _closeLegend();
                  },
                  onPositionChanged: (_, hasGesture) {
                    if (hasGesture) _stopFollowing();
                  },
                ),
                children: [
                  ref.watch(mapTileLayerProvider)(filters.basemap),
                  if (filters.sectors && data.sectors.isNotEmpty)
                    PolygonLayer(
                      polygons: [
                        for (final s in data.sectors)
                          for (final ring in s.rings)
                            Polygon(
                              points: ring,
                              color: c.primary.withValues(alpha: 0.12),
                              borderColor: c.primary,
                              borderStrokeWidth: 2,
                            ),
                      ],
                    ),
                  if (filters.sectors && data.sectors.isNotEmpty)
                    MarkerLayer(
                      markers: [
                        for (final s in data.sectors)
                          if (s.name.isNotEmpty && s.rings.isNotEmpty)
                            _sectorLabel(context, s),
                      ],
                    ),
                  QaId(
                    MapKeys.cluster,
                    child: MarkerClusterLayerWidget(
                      key: ObjectKey(markers),
                      options: MarkerClusterLayerOptions(
                        maxClusterRadius: (box + 12).round(),
                        disableClusteringAtZoom: 17,
                        size: Size(box, box),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(40),
                        maxZoom: 19,
                        animationsOptions:
                            (MediaQuery.maybeDisableAnimationsOf(context) ??
                                false)
                            ? _noAnimation
                            : _softAnimation,
                        markers: markers,
                        builder: clusterBuilder,
                      ),
                    ),
                  ),
                  if (fix != null) ...[
                    if (fix.accuracyM != null)
                      IgnorePointer(
                        child: CircleLayer(
                          circles: [
                            CircleMarker(
                              point: LatLng(fix.lat, fix.lon),
                              radius: fix.accuracyM!,
                              useRadiusInMeter: true,
                              color: c.info.withValues(alpha: 0.12),
                            ),
                          ],
                        ),
                      ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(fix.lat, fix.lon),
                          width: 20,
                          height: 20,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: c.info,
                                shape: BoxShape.circle,
                                border: Border.all(color: c.surface, width: 3),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  SimpleAttributionLayer(
                    backgroundColor: c.surface.withValues(alpha: 0.8),
                    builder: (context) => MediaQuery.withNoTextScaling(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          t.map.attribution,
                          style: sb.text.caption.copyWith(color: c.inkMuted),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (chip != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Align(alignment: Alignment.topLeft, child: chip),
                  ),
                if (showError)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: isMembershipDenial(remote.error)
                        ? const MembersOnlyNotice(qaKey: MapKeys.membersOnly)
                        : SbErrorState(
                            title: t.map.load_error,
                            retryLabel: t.common.retry,
                            onRetry: () =>
                                ref.read(remoteMapProvider.notifier).refresh(),
                          ),
                  ),
                if (!_legendOpen && !showError && filteredEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: _MapNotice(
                      qaKey: MapKeys.filteredEmpty,
                      title: t.map.filtered_empty.title,
                      actionKey: MapKeys.filteredEmptyReset,
                      actionLabel: t.map.filtered_empty.reset,
                      onAction: () =>
                          ref.read(mapFiltersProvider.notifier).reset(),
                    ),
                  ),
                if (!_legendOpen && !showError && trulyEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: _MapNotice(
                      qaKey: MapKeys.empty,
                      title: t.map.empty,
                    ),
                  ),
              ],
            ),
          ),
          if (_legendOpen)
            Positioned.fill(
              child: MapLegendPanel(
                countText: countText,
                onClose: _closeLegend,
              ),
            ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 0,
            child: Padding(
              padding: EdgeInsets.only(bottom: selected == null ? 28 : 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_legendOpen && selected == null)
                    FieldDayCard(
                      day: SbFormat.localDay(ref.read(clockProvider).now()),
                    ),
                  if (!_legendOpen && selected == null)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: MapFilterPill(
                              active: filters.hasLayerFilters,
                              countText: countText,
                              total:
                                  visible.observations.length +
                                  visible.nests.length,
                              onTap: _openLegend,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const MapQuickBasemap(),
                            const SizedBox(height: 8),
                            MapPositionButton(mode: _mode, onTap: _onPosition),
                          ],
                        ),
                      ],
                    ),
                  if (selected != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * _popupMaxFraction,
                      ),
                      child: MapPopup(
                        item: selected,
                        own:
                            selected.observation != null &&
                            me != null &&
                            selected.author == me,
                        unsynced:
                            selected.observation != null &&
                            pending.contains(selected.id),
                        onBack: _selectedFrom == null
                            ? null
                            : () {
                                final group = _selectedFrom!;
                                _select(null);
                                unawaited(_openStack(group, pending, me));
                              },
                        onClose: () => _select(null),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapNotice extends StatelessWidget {
  const _MapNotice({
    required this.qaKey,
    required this.title,
    this.actionKey,
    this.actionLabel,
    this.onAction,
  });

  final String qaKey;
  final String title;
  final String? actionKey;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return SbCard(
      floating: true,
      qaKey: qaKey,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(child: Text(title, style: sb.text.body)),
          if (actionLabel != null) ...[
            const SizedBox(width: 8),
            SbButton(
              qaKey: actionKey,
              label: actionLabel!,
              kind: SbButtonKind.tonal,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
