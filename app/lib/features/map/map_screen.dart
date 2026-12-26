import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../field_days/field_day_estimate.dart' show localDay;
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

const _positionColor = Color(0xFF1D5E86);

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
    if (await service.ensurePermission() != LocationPermissionState.granted) {
      return false;
    }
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
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(t.map.position.unavailable)));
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

  void _select(MapItem? item) {
    setState(() {
      _selected = item;
      if (item != null) _legendOpen = false;
    });
  }

  void _openLegend() {
    setState(() {
      _legendOpen = true;
      _selected = null;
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
    if (picked != null && mounted) _select(picked);
  }

  List<Marker> _buildMarkers(
    VisibleMap visible,
    Set<String> pending,
    String? me,
  ) {
    final key = (visible, pending, me);
    if (_markersKey == key) return _markers;
    _markersKey = key;
    final groups = groupMapItems(visible);
    _markers = [
      for (final g in groups)
        exactMarker(
          g,
          pending: pending,
          me: me,
          onItem: _select,
          onStack: (g) => _openStack(g, pending, me),
        ),
    ];
    return _markers;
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
    final markers = _buildMarkers(visible, pending, me);
    final fetchedAt = data.fetchedAt;
    final noCache = data.fromCache && fetchedAt == null;
    final selected = _selected;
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
            actionLabel: t.map.offline_empty.observe,
            onAction: () => context.push('/capture'),
          ),
        ),
      );
    }

    final countText = t.map.count(
      observations: SbFormat.integer(visible.observations.length),
      nests: SbFormat.integer(visible.nests.length),
    );
    final cacheLabel = !data.fromCache
        ? null
        : noCache
        ? t.map.no_cache
        : fetchedAt == null
        ? null
        : t.map.cache_notice(
            date: SbFormat.shortDate(fetchedAt.toLocal()),
            time: SbFormat.time(fetchedAt.toLocal()),
          );

    return Stack(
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
                          Marker(
                            point: s.labelPoint,
                            width: 160,
                            height: 28,
                            child: IgnorePointer(
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  color: c.surface.withValues(alpha: 0.7),
                                  child: Text(
                                    s.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: sb.text.label.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                QaId(
                  MapKeys.cluster,
                  child: MarkerClusterLayerWidget(
                    key: ObjectKey(markers),
                    options: MarkerClusterLayerOptions(
                      maxClusterRadius: 32,
                      disableClusteringAtZoom: 14,
                      size: const Size(clusterBox, clusterBox),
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
                            color: _positionColor.withValues(alpha: 0.12),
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
                              color: _positionColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFFFFFFF),
                                width: 3,
                              ),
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
        if (remote.isLoading)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Semantics(
              label: t.map.loading,
              child: LinearProgressIndicator(
                minHeight: 3,
                color: c.primary,
                backgroundColor: c.primaryContainer,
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
              const MapPeriodBar(),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: cacheLabel == null
                            ? null
                            : QaId(
                                MapKeys.cacheNotice,
                                child: MapChip(
                                  icon: Icons.cloud_off_rounded,
                                  tone: SbTone.info,
                                  label: cacheLabel,
                                  semanticLabel:
                                      '$cacheLabel. ${t.map.cache_notice_hint}',
                                  onTap: remote.isLoading
                                      ? null
                                      : () => ref
                                            .read(remoteMapProvider.notifier)
                                            .refresh(),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    MapLayersButton(onTap: () => showMapLayersSheet(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_legendOpen)
          Positioned.fill(
            child: MapLegendPanel(countText: countText, onClose: _closeLegend),
          ),
        if (remote.hasError && !remote.hasValue)
          Positioned(
            left: 8,
            right: 8,
            top: 120,
            child: isMembershipDenial(remote.error)
                ? const MembersOnlyNotice(qaKey: MapKeys.membersOnly)
                : SbErrorState(
                    title: t.map.load_error,
                    retryLabel: t.common.retry,
                    onRetry: () =>
                        ref.read(remoteMapProvider.notifier).refresh(),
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
                  FieldDayCard(day: localDay(ref.read(clockProvider).now())),
                if (!_legendOpen)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: MapFilterPill(
                            active: filters.hasLayerFilters,
                            countText: countText,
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
                if (selected != null) ...[
                  const SizedBox(height: 8),
                  MapPopup(
                    item: selected,
                    own:
                        selected.observation != null &&
                        me != null &&
                        selected.author == me,
                    onClose: () => _select(null),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
