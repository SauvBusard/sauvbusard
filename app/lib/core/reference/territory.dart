import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;

import '../../features/nests/places.dart';
import 'reference_repository.dart';

const defaultTerritoryCodes = ['54', '55', '88'];
const _defaultTerritoryLabel = 'Meurthe-et-Moselle, Meuse, Vosges';

class Territory {
  const Territory({required this.codes, required this.label});

  factory Territory.fromJson(Object? json) {
    if (json is Map<String, dynamic>) {
      final codes = [
        for (final c in (json['departements'] as List<dynamic>? ?? const []))
          '$c',
      ];
      if (codes.isNotEmpty) {
        return Territory(
          codes: codes,
          label: json['label_fr'] as String? ?? codes.join(', '),
        );
      }
    }
    return fallback;
  }

  static const fallback = Territory(
    codes: defaultTerritoryCodes,
    label: _defaultTerritoryLabel,
  );

  final List<String> codes;
  final String label;

  bool contains(String? code) => code != null && codes.contains(code);

  String get message => 'Hors du territoire suivi : $label';
}

final territoryProvider = Provider<Territory>(
  (ref) => ref.watch(referenceProvider).value?.territory ?? Territory.fallback,
);

Territory? outsideTerritory(Gazetteer? g, Territory territory, double lat, double lon) {
  final commune = g?.communeAt(lat, lon);
  if (commune == null || territory.contains(commune.departementCode)) {
    return null;
  }
  return territory;
}

final territoryBoundsProvider = Provider<LatLngBounds?>((ref) {
  final g = ref.watch(gazetteerProvider).value;
  if (g == null) return null;
  return g.boundsOf(ref.watch(territoryProvider).codes.toSet());
});
