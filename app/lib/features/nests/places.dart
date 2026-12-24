import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:latlong2/latlong.dart';

const placesAsset = 'assets/geodata/places.bin';
const lieuDitRadiusM = 1500;
const _edgeToleranceM = 250.0;
const _communeQ = 1e5;
const _placeQ = 1e4;

class Commune {
  const Commune({
    required this.insee,
    required this.name,
    required this.postcodes,
    required this.departementCode,
    required this.departementName,
    required this.regionCode,
    required this.regionName,
    required this.core,
  });

  final String insee;
  final String name;
  final List<String> postcodes;
  final String departementCode;
  final String departementName;
  final String regionCode;
  final String regionName;
  final bool core;

  String get label => postcodes.isEmpty ? name : '$name (${postcodes.first})';
}

class LieuDit {
  const LieuDit(this.name, this.distanceM);

  final String name;
  final int distanceM;
}

class Place {
  const Place(this.commune, this.lieuDit);

  final Commune commune;
  final LieuDit? lieuDit;
}

class _Shape {
  _Shape(this.commune, this.bbox, this.rings);

  final Commune commune;
  final Int32List bbox;
  final List<Int32List> rings;

  bool contains(int x, int y) {
    var hit = false;
    for (final r in rings) {
      for (var i = 0, j = r.length - 2; i < r.length; j = i, i += 2) {
        final xi = r[i], yi = r[i + 1], xj = r[j], yj = r[j + 1];
        if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
          hit = !hit;
        }
      }
    }
    return hit;
  }

  ({double lat, double lon})? centroid() {
    Int32List? ring;
    var best = 0.0;
    for (final r in rings) {
      final a = _signedArea(r).abs();
      if (a > best) {
        best = a;
        ring = r;
      }
    }
    if (ring == null) return null;
    final x0 = ring[0], y0 = ring[1];
    var area = 0.0, cx = 0.0, cy = 0.0;
    for (var i = 0, j = ring.length - 2; i < ring.length; j = i, i += 2) {
      final xj = (ring[j] - x0).toDouble(), yj = (ring[j + 1] - y0).toDouble();
      final xi = (ring[i] - x0).toDouble(), yi = (ring[i + 1] - y0).toDouble();
      final cross = xj * yi - xi * yj;
      area += cross;
      cx += (xj + xi) * cross;
      cy += (yj + yi) * cross;
    }
    if (area == 0) return null;
    final x = x0 + cx / (3 * area);
    final y = y0 + cy / (3 * area);
    return (
      lat: _round3(y / _communeQ),
      lon: _round3(x / _communeQ),
    );
  }

  static double _signedArea(Int32List r) {
    var sum = 0.0;
    for (var i = 0, j = r.length - 2; i < r.length; j = i, i += 2) {
      sum += (r[j] - r[0]).toDouble() * (r[i + 1] - r[1]) -
          (r[i] - r[0]).toDouble() * (r[j + 1] - r[1]);
    }
    return sum / 2;
  }

  double edgeDistance(int x, int y, double kx, double ky) {
    var best = double.infinity;
    for (final r in rings) {
      for (var i = 0, j = r.length - 2; i < r.length; j = i, i += 2) {
        final ax = r[j] * kx, ay = r[j + 1] * ky;
        final dx = r[i] * kx - ax, dy = r[i + 1] * ky - ay;
        final px = x * kx - ax, py = y * ky - ay;
        final len = dx * dx + dy * dy;
        final t = len == 0 ? 0.0 : ((px * dx + py * dy) / len).clamp(0.0, 1.0);
        final ex = px - t * dx, ey = py - t * dy;
        best = math.min(best, math.sqrt(ex * ex + ey * ey));
      }
    }
    return best;
  }
}

double _round3(double v) => (v * 1000).round() / 1000;

const _plain = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'è': 'e', 'é': 'e',
  'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u',
  'û': 'u', 'ü': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
};

String foldText(String text) {
  final out = StringBuffer();
  for (final ch in text.toLowerCase().split('')) {
    out.write(_plain[ch] ?? ch);
  }
  return out.toString().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
}

double _metresX(double lat) => 111320 * math.cos(lat * math.pi / 180);
const _metresY = 110540.0;

class Gazetteer {
  Gazetteer._(this.edition, this._shapes, this._names, this._xs, this._ys)
      : _index = {for (final s in _shapes) s.commune.insee: s.commune},
        _folded = [for (final s in _shapes) foldText(s.commune.name)];

  factory Gazetteer.decode(Uint8List bytes) {
    var at = 0;
    int uvar() {
      var n = 0;
      var mul = 1;
      while (true) {
        final b = bytes[at++];
        n += (b & 0x7f) * mul;
        if (b < 0x80) return n;
        mul *= 128;
      }
    }

    int svar() {
      final n = uvar();
      return n.isOdd ? -(n + 1) ~/ 2 : n ~/ 2;
    }

    String str() {
      final len = uvar();
      final s = utf8.decode(Uint8List.sublistView(bytes, at, at + len));
      at += len;
      return s;
    }

    if (ascii.decode(Uint8List.sublistView(bytes, 0, 4)) != 'SBG1') {
      throw const FormatException('places.bin');
    }
    at = 4;
    final edition = str();
    final regions = [
      for (var n = uvar(); n > 0; n--) (code: str(), name: str()),
    ];
    final deps = [
      for (var n = uvar(); n > 0; n--)
        (code: str(), name: str(), region: regions[uvar()], core: uvar() == 1),
    ];
    final shapes = <_Shape>[];
    for (var n = uvar(); n > 0; n--) {
      final insee = str();
      final name = str();
      final dep = deps[uvar()];
      final postcodes = [
        for (var p = uvar(); p > 0; p--) uvar().toString().padLeft(5, '0'),
      ];
      final bbox = Int32List.fromList([1 << 30, 1 << 30, -(1 << 30), -(1 << 30)]);
      final rings = <Int32List>[];
      var px = 0, py = 0;
      for (var r = uvar(); r > 0; r--) {
        final ring = Int32List(uvar() * 2);
        for (var i = 0; i < ring.length; i += 2) {
          px += svar();
          py += svar();
          ring[i] = px;
          ring[i + 1] = py;
          bbox[0] = math.min(bbox[0], px);
          bbox[1] = math.min(bbox[1], py);
          bbox[2] = math.max(bbox[2], px);
          bbox[3] = math.max(bbox[3], py);
        }
        rings.add(ring);
      }
      shapes.add(
        _Shape(
          Commune(
            insee: insee,
            name: name,
            postcodes: postcodes,
            departementCode: dep.code,
            departementName: dep.name,
            regionCode: dep.region.code,
            regionName: dep.region.name,
            core: dep.core,
          ),
          bbox,
          rings,
        ),
      );
    }
    final count = uvar();
    final names = List<String>.filled(count, '');
    final xs = Int32List(count);
    final ys = Int32List(count);
    var px = 0, py = 0;
    for (var i = 0; i < count; i++) {
      names[i] = str();
      px += svar();
      py += svar();
      xs[i] = px;
      ys[i] = py;
    }
    return Gazetteer._(edition, shapes, names, xs, ys);
  }

  final String edition;
  final List<_Shape> _shapes;
  final List<String> _names;
  final Int32List _xs;
  final Int32List _ys;
  final Map<String, Commune> _index;
  final List<String> _folded;

  Iterable<Commune> get communes => _shapes.map((s) => s.commune);

  Commune? byInsee(String insee) => _index[insee.trim().toUpperCase()];

  ({double lat, double lon})? centroidOf(String insee) {
    final key = insee.trim().toUpperCase();
    for (final s in _shapes) {
      if (s.commune.insee == key) return s.centroid();
    }
    return null;
  }

  LatLngBounds? boundsOf(Set<String> departements) {
    var minX = 1 << 30, minY = 1 << 30, maxX = -(1 << 30), maxY = -(1 << 30);
    var any = false;
    for (final s in _shapes) {
      if (!departements.contains(s.commune.departementCode)) continue;
      any = true;
      minX = math.min(minX, s.bbox[0]);
      minY = math.min(minY, s.bbox[1]);
      maxX = math.max(maxX, s.bbox[2]);
      maxY = math.max(maxY, s.bbox[3]);
    }
    if (!any) return null;
    return LatLngBounds(
      LatLng(minY / _communeQ, minX / _communeQ),
      LatLng(maxY / _communeQ, maxX / _communeQ),
    );
  }

  Commune? communeAt(double lat, double lon) => _communeAt(lat, lon);

  List<Commune> search(
    String query, {
    int limit = 20,
    Set<String>? departements,
  }) {
    final q = foldText(query);
    if (q.isEmpty) return const [];
    final hits = [
      for (var i = 0; i < _shapes.length; i++)
        if ((departements == null ||
                departements.contains(_shapes[i].commune.departementCode)) &&
            (_folded[i].startsWith(q) ||
                _shapes[i].commune.postcodes.any((p) => p.startsWith(q))))
          _shapes[i].commune,
    ]..sort((a, b) {
        if (a.core != b.core) return a.core ? -1 : 1;
        final byLength = a.name.length.compareTo(b.name.length);
        return byLength != 0 ? byLength : foldText(a.name).compareTo(foldText(b.name));
      });
    return hits.take(limit).toList();
  }

  Place? lookup(double lat, double lon) {
    final commune = _communeAt(lat, lon);
    return commune == null ? null : Place(commune, _lieuDitAt(lat, lon));
  }

  Commune? _communeAt(double lat, double lon) {
    final x = (lon * _communeQ).round();
    final y = (lat * _communeQ).round();
    final kx = _metresX(lat) / _communeQ;
    const ky = _metresY / _communeQ;
    final pad = (_edgeToleranceM / _metresY * _communeQ * 2).ceil();
    Commune? near;
    var nearest = _edgeToleranceM;
    for (final s in _shapes) {
      final b = s.bbox;
      if (x < b[0] - pad || x > b[2] + pad || y < b[1] - pad || y > b[3] + pad) {
        continue;
      }
      if (x >= b[0] && x <= b[2] && y >= b[1] && y <= b[3] && s.contains(x, y)) {
        return s.commune;
      }
      final d = s.edgeDistance(x, y, kx, ky);
      if (d <= nearest) {
        near = s.commune;
        nearest = d;
      }
    }
    return near;
  }

  LieuDit? _lieuDitAt(double lat, double lon) {
    final mx = _metresX(lat);
    final dx = (lieuDitRadiusM / mx * _placeQ).ceil();
    const dy = lieuDitRadiusM / _metresY * _placeQ;
    final x = lon * _placeQ;
    final y = lat * _placeQ;
    var lo = 0, hi = _xs.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_xs[mid] < x - dx) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    LieuDit? best;
    for (var i = lo; i < _xs.length && _xs[i] <= x + dx; i++) {
      if ((_ys[i] - y).abs() > dy) continue;
      final ex = (_xs[i] - x) / _placeQ * mx;
      final ey = (_ys[i] - y) / _placeQ * _metresY;
      final d = math.sqrt(ex * ex + ey * ey);
      if (d <= lieuDitRadiusM && (best == null || d < best.distanceM)) {
        best = LieuDit(_names[i], d.round());
      }
    }
    return best;
  }
}

Future<Gazetteer> loadGazetteer(AssetBundle bundle) async {
  final data = await bundle.load(placesAsset);
  return compute(
    Gazetteer.decode,
    Uint8List.sublistView(data),
    debugLabel: 'places',
  );
}

final gazetteerProvider = FutureProvider<Gazetteer>(
  (ref) => loadGazetteer(rootBundle),
);
