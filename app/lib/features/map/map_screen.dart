import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/ui/map_tiles.dart';
import '../../i18n/strings.g.dart';
import '../capture/location_picker_screen.dart' show defaultMapCenter;
import '../observations/mine_screen.dart';
import 'map_keys.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _controller = MapController();
  GeoFix? _fix;
  StreamSubscription<GeoFix>? _sub;

  @override
  void initState() {
    super.initState();
    unawaited(_startLocation());
  }

  Future<void> _startLocation() async {
    final service = ref.read(locationServiceProvider);
    if (await service.ensurePermission() != LocationPermissionState.granted) {
      return;
    }
    _sub = service.watch().listen((fix) {
      if (mounted) setState(() => _fix = fix);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _goToMe() {
    final fix = _fix;
    if (fix == null) return;
    _controller.move(LatLng(fix.lat, fix.lon), 15);
  }

  @override
  Widget build(BuildContext context) {
    final observations = ref.watch(liveObservationsProvider).value ?? const [];
    final scheme = Theme.of(context).colorScheme;
    final fix = _fix;
    return Scaffold(
      appBar: AppBar(title: Text(t.map.title)),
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
                ),
                children: [
                  const BusardTileLayer(),
                  MarkerLayer(
                    markers: [
                      for (final o in observations)
                        Marker(
                          point: LatLng(o.lat, o.lon),
                          width: 44,
                          height: 44,
                          child: QaId(
                            MapKeys.marker(o.id),
                            child: GestureDetector(
                              onTap: () => context.push('/observations/${o.id}'),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: codes.speciesColors[o.species],
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                                child: Text(
                                  codes.speciesAbbr[o.species] ?? 'B?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (fix != null)
                        Marker(
                          point: LatLng(fix.lat, fix.lon),
                          width: 24,
                          height: 24,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.primary,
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
            right: 16,
            top: 16,
            child: QaId(
              MapKeys.myLocation,
              child: FloatingActionButton.small(
                heroTag: 'map-my-location',
                tooltip: t.map.my_location,
                onPressed: _goToMe,
                child: const Icon(Icons.my_location),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
