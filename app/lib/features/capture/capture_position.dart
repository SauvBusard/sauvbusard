import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/ui/map_tiles.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../nests/territory_notice.dart';
import 'capture_controller.dart';
import 'capture_keys.dart';
import 'location_picker_screen.dart';

const _lowAccuracyMeters = 50;
const _miniMapZoom = 16.0;

double _accuracyRadiusPx(double meters, double lat) {
  final metersPerPixel =
      156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, _miniMapZoom);
  return (meters / metersPerPixel).clamp(6, 44).toDouble();
}

class CapturePosition extends ConsumerWidget {
  const CapturePosition({super.key, required this.editId});

  final String? editId;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final provider = captureFormProvider(editId);
    final state = ref.read(provider);
    final start = state.hasLocation ? LatLng(state.lat!, state.lon!) : null;
    final picked = await context.push<LatLng>(
      '/location-picker',
      extra: LocationPickerArgs(initial: start),
    );
    if (picked != null) {
      ref.read(provider.notifier).setMapPoint(picked.latitude, picked.longitude);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = captureFormProvider(editId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final online = ref.watch(onlineProvider).value ?? true;
    final sb = context.sb;
    final c = sb.colors;
    final stacked = sbTextScale(context) > 1.5;

    if (!state.hasLocation && state.gps == GpsStatus.unavailable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbNotice(
            message: t.capture.gps_denied,
            kind: SbNoticeKind.warning,
            qaKey: CaptureKeys.gpsDenied,
          ),
          const SizedBox(height: 8),
          SbButton(
            label: t.capture.location.choose_on_map,
            expanded: true,
            leading: const Icon(Icons.edit_location_alt_outlined),
            qaKey: CaptureKeys.locationEditOnMap,
            onPressed: () => _pick(context, ref),
          ),
          sbQa(
            CaptureKeys.locationRetry,
            SbButton(
              label: t.capture.location.retry,
              kind: SbButtonKind.text,
              leading: const Icon(Icons.my_location_rounded),
              onPressed: controller.retryGps,
            ),
          ),
        ],
      );
    }

    final locating = !state.hasLocation;
    final accuracy = state.source == LocationSource.gps ? state.accuracyM : null;
    final low = accuracy != null && accuracy > _lowAccuracyMeters;
    final coordinates = state.hasLocation
        ? SbFormat.coordinates(state.lat!, state.lon!)
        : '';

    String summary;
    if (locating) {
      summary = t.capture.location.locating;
    } else if (state.source == LocationSource.map) {
      summary = t.capture.location.map_point;
    } else if (low) {
      summary = t.capture.location.low_accuracy(
        accuracy: SbFormat.accuracy(accuracy),
      );
    } else if (accuracy != null) {
      summary = '${SbFormat.accuracy(accuracy)} \u00B7 ${t.capture.location.gps}';
    } else {
      summary = t.capture.location.gps;
    }

    final SbMiniMapKind kind;
    if (locating) {
      kind = SbMiniMapKind.loading;
    } else if (!online) {
      kind = SbMiniMapKind.coordinates;
    } else {
      kind = SbMiniMapKind.position;
    }

    final miniMap = SbMiniMap(
      kind: kind,
      coordinates: coordinates,
      accuracyRadius: accuracy == null || !state.hasLocation
          ? null
          : _accuracyRadiusPx(accuracy, state.lat!),
      semanticLabel: t.capture.location.map_label,
      map: state.hasLocation && online
          ? IgnorePointer(
              child: FlutterMap(
                key: ValueKey(
                  '${state.lat!.toStringAsFixed(4)},${state.lon!.toStringAsFixed(4)}',
                ),
                options: MapOptions(
                  initialCenter: LatLng(state.lat!, state.lon!),
                  initialZoom: _miniMapZoom,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: const [BusardTileLayer()],
              ),
            )
          : null,
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        sbQa(
          CaptureKeys.locationSummary,
          Text(
            summary,
            style: sb.text.label.copyWith(color: low ? c.warning : c.ink),
          ),
        ),
        const SizedBox(height: 8),
        SbButton(
          label: t.capture.location.adjust,
          kind: SbButtonKind.outline,
          leading: const Icon(Icons.edit_location_alt_outlined),
          qaKey: CaptureKeys.locationEditOnMap,
          onPressed: () => _pick(context, ref),
        ),
        if (state.source == LocationSource.map)
          sbQa(
            CaptureKeys.locationRetry,
            SbButton(
              label: t.capture.location.retry,
              kind: SbButtonKind.text,
              leading: const Icon(Icons.my_location_rounded),
              onPressed: controller.retryGps,
            ),
          ),
      ],
    );

    final notice = TerritoryNotice(lat: state.lat, lon: state.lon);
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [miniMap, const SizedBox(height: 8), info, notice],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 5, child: miniMap),
            const SizedBox(width: 12),
            Expanded(flex: 4, child: info),
          ],
        ),
        notice,
      ],
    );
  }
}
