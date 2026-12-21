import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/map_tiles.dart';
import '../../i18n/strings.g.dart';
import '../capture/location_picker_screen.dart' show defaultMapCenter;
import 'geo.dart';
import 'map_filter_strip.dart';
import 'map_keys.dart';
import 'map_legend.dart';
import 'map_markers.dart';
import 'map_models.dart';
import 'map_popup.dart';
import 'map_providers.dart';

final _noteFormat = DateFormat('dd/MM/yyyy HH:mm');

const _noAnimation = AnimationsOptions(
  zoom: Duration.zero,
  fitBound: Duration.zero,
  centerMarker: Duration.zero,
  spiderfy: Duration.zero,
);

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _controller = MapController();
  GeoFix? _fix;
  bool _legendOpen = false;
  MapObservation? _selectedObservation;
  MapNest? _selectedNest;
  VisibleMap? _markersFor;
  List<Marker> _markers = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_locate(move: false));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _locate({required bool move}) async {
    final service = ref.read(locationServiceProvider);
    if (await service.ensurePermission() != LocationPermissionState.granted) {
      return;
    }
    final fix = await service.current();
    if (!mounted || fix == null) return;
    setState(() => _fix = fix);
    if (move) _controller.move(LatLng(fix.lat, fix.lon), 15);
  }

  void _select({MapObservation? observation, MapNest? nest}) {
    setState(() {
      _selectedObservation = observation;
      _selectedNest = nest;
      _legendOpen = false;
    });
  }

  void _clearSelection() => _select();

  List<Marker> _buildMarkers(VisibleMap visible) {
    if (identical(_markersFor, visible)) return _markers;
    _markersFor = visible;
    _markers = [
      for (final o in visible.observations)
        observationMarker(o, () => _select(observation: o)),
      for (final n in visible.nests) nestMarker(n, () => _select(nest: n)),
    ];
    return _markers;
  }

  List<Polygon> _blurPolygons(VisibleMap visible, int gridM, Color color) {
    final seen = <String>{};
    final polygons = <Polygon>[];
    void add(double lat, double lon) {
      if (!seen.add('${lat.toStringAsFixed(5)},${lon.toStringAsFixed(5)}')) {
        return;
      }
      polygons.add(
        Polygon(
          points: blurCellCorners(lat, lon, gridM),
          color: color.withValues(alpha: 0.10),
          borderColor: color,
          borderStrokeWidth: 1.5,
        ),
      );
    }

    for (final o in visible.observations) {
      if (o.blurred) add(o.lat, o.lon);
    }
    for (final n in visible.nests) {
      if (n.blurred) add(n.lat, n.lon);
    }
    return polygons;
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(mapDataProvider);
    final visible = ref.watch(visibleMapProvider);
    final filters = ref.watch(mapFiltersProvider);
    final remote = ref.watch(remoteMapProvider);
    final gridM =
        ref.watch(referenceProvider).value?.blurGridM ?? data.blurGridM;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fix = _fix;
    final markers = _buildMarkers(visible);
    final fetchedAt = data.fetchedAt;
    final noCache = data.fromCache && fetchedAt == null;
    final selection = _selectedObservation != null || _selectedNest != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.map.title),
        actions: [
          QaId(
            MapKeys.refresh,
            child: IconButton(
              tooltip: t.map.refresh,
              onPressed: remote.isLoading
                  ? null
                  : () => ref.read(remoteMapProvider.notifier).refresh(),
              icon: remote.isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ),
        ],
      ),
      body: Stack(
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
                  onTap: (_, _) {
                    if (selection) _clearSelection();
                  },
                ),
                children: [
                  BusardTileLayer(basemap: filters.basemap),
                  if (filters.sectors && data.sectors.isNotEmpty)
                    PolygonLayer(
                      polygons: [
                        for (final s in data.sectors)
                          for (final ring in s.rings)
                            Polygon(
                              points: ring,
                              color: scheme.primary.withValues(alpha: 0.12),
                              borderColor: scheme.primary,
                              borderStrokeWidth: 2,
                              label: s.name,
                              labelStyle: TextStyle(
                                color: scheme.primary,
                                fontWeight: FontWeight.bold,
                                backgroundColor: scheme.surface.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                      ],
                    ),
                  if (filters.blurCells)
                    PolygonLayer(
                      polygons: _blurPolygons(visible, gridM, scheme.tertiary),
                    ),
                  QaId(
                    MapKeys.cluster,
                    child: MarkerClusterLayerWidget(
                      key: ObjectKey(markers),
                      options: MarkerClusterLayerOptions(
                        maxClusterRadius: 60,
                        size: const Size(markerSize, markerSize),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(40),
                        maxZoom: 19,
                        animationsOptions: _noAnimation,
                        markers: markers,
                        builder: (context, clustered) =>
                            clusterBubble(context, clustered.length),
                      ),
                    ),
                  ),
                  if (fix != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(fix.lat, fix.lon),
                          width: 24,
                          height: 24,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  SimpleAttributionLayer(
                    builder: (context) => Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        t.map.attribution,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 64,
            top: 8,
            child: MapFilterStrip(visible: visible),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: Column(
              children: [
                QaId(
                  MapKeys.legendToggle,
                  child: FloatingActionButton.small(
                    heroTag: 'map-legend',
                    tooltip: t.map.legend.toggle,
                    onPressed: () => setState(() {
                      _legendOpen = !_legendOpen;
                      if (_legendOpen) {
                        _selectedObservation = null;
                        _selectedNest = null;
                      }
                    }),
                    child: Icon(_legendOpen ? Icons.close : Icons.layers),
                  ),
                ),
                const SizedBox(height: 8),
                QaId(
                  MapKeys.myLocation,
                  child: FloatingActionButton.small(
                    heroTag: 'map-my-location',
                    tooltip: t.map.my_location,
                    onPressed: () => _locate(move: true),
                    child: const Icon(Icons.my_location),
                  ),
                ),
              ],
            ),
          ),
          if (data.fromCache)
            Positioned(
              left: 8,
              top: 112,
              child: QaId(
                MapKeys.cacheNotice,
                child: Chip(
                  avatar: const Icon(Icons.cloud_off, size: 18),
                  label: Text(
                    noCache
                        ? t.map.no_cache
                        : t.map.cache_notice(
                            date: _noteFormat.format(fetchedAt!.toLocal()),
                          ),
                  ),
                ),
              ),
            ),
          if (_legendOpen)
            Positioned(
              left: 8,
              right: 64,
              top: 112,
              bottom: 8,
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: MapLegendPanel(blurGridM: gridM),
                ),
              ),
            ),
          if (selection)
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: _selectedObservation != null
                  ? MapPopup.observation(
                      observation: _selectedObservation!,
                      blurGridM: gridM,
                      onClose: _clearSelection,
                    )
                  : MapPopup.nest(
                      nest: _selectedNest!,
                      blurGridM: gridM,
                      onClose: _clearSelection,
                    ),
            ),
        ],
      ),
    );
  }
}
