import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/map_tiles.dart';
import '../../i18n/strings.g.dart';
import 'capture_keys.dart';

const defaultMapCenter = LatLng(48.69, 6.18);

class LocationPickerArgs {
  const LocationPickerArgs({this.initial});

  final LatLng? initial;
}

class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({super.key, this.args});

  final LocationPickerArgs? args;

  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  final _controller = MapController();
  late LatLng _center = widget.args?.initial ?? defaultMapCenter;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _recenter() async {
    final service = ref.read(locationServiceProvider);
    if (await service.ensurePermission() != LocationPermissionState.granted) {
      return;
    }
    final fix = await service.current();
    if (fix == null) return;
    _controller.move(LatLng(fix.lat, fix.lon), _controller.camera.zoom);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.locationPicker.title),
        leading: QaId(
          CaptureKeys.pickerCancel,
          child: IconButton(
            tooltip: t.common.cancel,
            icon: const Icon(Icons.close),
            onPressed: () => context.pop(),
          ),
        ),
      ),
      body: QaId(
        CaptureKeys.pickerScreen,
        child: Stack(
          children: [
            Positioned.fill(
              child: QaId(
                CaptureKeys.pickerMap,
                child: FlutterMap(
                  mapController: _controller,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: widget.args?.initial == null ? 9 : 16,
                    minZoom: 3,
                    maxZoom: 19,
                    onPositionChanged: (camera, _) {
                      setState(() => _center = camera.center);
                    },
                  ),
                  children: const [BusardTileLayer()],
                ),
              ),
            ),
            IgnorePointer(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 36),
                  child: Icon(
                    Icons.location_on,
                    size: 48,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: SafeArea(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        QaId(
                          CaptureKeys.pickerCoords,
                          child: Text(
                            '${_center.latitude.toStringAsFixed(5)}, '
                            '${_center.longitude.toStringAsFixed(5)}',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: QaId(
                                CaptureKeys.pickerRecenter,
                                child: OutlinedButton.icon(
                                  onPressed: _recenter,
                                  icon: const Icon(Icons.my_location),
                                  label: Text(t.locationPicker.recenter),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: QaId(
                                CaptureKeys.pickerConfirm,
                                child: FilledButton(
                                  onPressed: () => context.pop(_center),
                                  child: Text(t.locationPicker.confirm),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
