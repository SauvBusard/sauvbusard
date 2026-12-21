import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import 'map_keys.dart';
import 'map_models.dart';

const markerSize = 40.0;

Marker observationMarker(MapObservation o, VoidCallback onTap) {
  return Marker(
    point: LatLng(o.lat, o.lon),
    width: markerSize,
    height: markerSize,
    child: QaId(
      MapKeys.marker(o.id),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: codes.speciesColors[o.species],
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white,
              width: o.blurred ? 1 : 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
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
  );
}

Marker nestMarker(MapNest n, VoidCallback onTap) {
  final status = nestStatusColors[n.status] ?? Colors.grey;
  return Marker(
    point: LatLng(n.lat, n.lon),
    width: markerSize,
    height: markerSize,
    child: QaId(
      MapKeys.marker(n.id),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: status,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: codes.speciesColors[n.species] ?? Colors.grey,
              width: 4,
            ),
          ),
          child: const Icon(Icons.egg, color: Colors.white, size: 20),
        ),
      ),
    ),
  );
}

Widget clusterBubble(BuildContext context, int count) {
  final scheme = Theme.of(context).colorScheme;
  return Container(
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: scheme.primary,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Text(
      '$count',
      style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.bold),
    ),
  );
}
