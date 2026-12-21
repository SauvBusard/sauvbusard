import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _earthRadiusM = 6371008.8;
const _metersPerDegree = 111320.0;

double _rad(double deg) => deg * math.pi / 180;
double _deg(double rad) => rad * 180 / math.pi;

double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadiusM * math.asin(math.min(1, math.sqrt(a)));
}

double bearingDegrees(double lat1, double lon1, double lat2, double lon2) {
  final dLon = _rad(lon2 - lon1);
  final y = math.sin(dLon) * math.cos(_rad(lat2));
  final x =
      math.cos(_rad(lat1)) * math.sin(_rad(lat2)) -
      math.sin(_rad(lat1)) * math.cos(_rad(lat2)) * math.cos(dLon);
  return (_deg(math.atan2(y, x)) + 360) % 360;
}

const _directions = ['n', 'ne', 'e', 'se', 's', 'sw', 'w', 'nw'];

String directionCode(double bearing) =>
    _directions[((bearing + 22.5) % 360 ~/ 45) % 8];

String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  final km = (meters / 100).round() / 10;
  return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
}

List<LatLng> blurCellCorners(double centerLat, double centerLon, int gridM) {
  final dLat = gridM / _metersPerDegree;
  final dLon = dLat / math.cos(_rad(centerLat));
  final south = centerLat - dLat / 2;
  final north = centerLat + dLat / 2;
  final west = centerLon - dLon / 2;
  final east = centerLon + dLon / 2;
  return [
    LatLng(south, west),
    LatLng(south, east),
    LatLng(north, east),
    LatLng(north, west),
  ];
}
