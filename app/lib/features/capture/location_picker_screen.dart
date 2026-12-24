import 'package:flutter_map/flutter_map.dart';
import '../../core/reference/territory.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/map_tiles.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'capture_keys.dart';

const defaultMapCenter = LatLng(48.69, 6.18);

class LocationPickerArgs {
  const LocationPickerArgs({this.initial});

  final LatLng? initial;
}

class _PickerReticle extends CustomPainter {
  const _PickerReticle();

  static const ink = Color(0xFF0F1A21);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final ring = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawCircle(center, 22, ring);
    final white = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final p in [white, line]) {
      canvas.drawLine(
        center + const Offset(-22, 0),
        center + const Offset(-4, 0),
        p,
      );
      canvas.drawLine(
        center + const Offset(4, 0),
        center + const Offset(22, 0),
        p,
      );
      canvas.drawLine(
        center + const Offset(0, -22),
        center + const Offset(0, -4),
        p,
      );
      canvas.drawLine(
        center + const Offset(0, 4),
        center + const Offset(0, 22),
        p,
      );
    }
    canvas.drawCircle(center, 3, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(center, 2, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_PickerReticle old) => false;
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
  late LatLng _center = widget.args?.initial ??
      ref.read(territoryBoundsProvider)?.center ??
      defaultMapCenter;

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
    final sb = context.sb;
    final c = sb.colors;
    final coords =
        '${_center.latitude.toStringAsFixed(5)}, '
        '${_center.longitude.toStringAsFixed(5)}';
    return Scaffold(
      backgroundColor: c.background,
      appBar: SbAppBar.preferred(
        context,
        SbAppBar(
          title: t.locationPicker.title,
          leading: SbLeading.close,
          leadingLabel: t.common.cancel,
          leadingQaKey: CaptureKeys.pickerCancel,
          onLeading: () => context.pop(),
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
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: CustomPaint(painter: const _PickerReticle()),
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(
                child: QaId(
                  CaptureKeys.pickerCoords,
                  child: Semantics(
                    label: t.locationPicker.coords_label,
                    value: coords,
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(SbRadius.full),
                        border: Border.all(
                          color: sb.isSun ? c.lineStrong : c.line,
                          width: sb.borderWidth,
                        ),
                        boxShadow: sb.floatShadow,
                      ),
                      child: Text(coords, style: sb.text.mono),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: sb.margin,
              bottom: 16,
              child: QaId(
                CaptureKeys.pickerRecenter,
                child: SbPressable(
                  onTap: _recenter,
                  radius: 28,
                  semanticLabel: t.locationPicker.recenter,
                  excludeChildSemantics: true,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: sb.isSun ? c.lineStrong : c.line,
                        width: sb.borderWidth,
                      ),
                      boxShadow: sb.floatShadow,
                    ),
                    child: Icon(Icons.my_location_rounded, color: c.primary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SbStickyActionBar(
        primary: SbButton(
          label: t.locationPicker.confirm,
          expanded: true,
          qaKey: CaptureKeys.pickerConfirm,
          onPressed: () => context.pop(_center),
        ),
      ),
    );
  }
}
