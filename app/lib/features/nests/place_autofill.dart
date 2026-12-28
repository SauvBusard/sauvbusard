import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'nest_draft.dart';
import 'nest_rules.dart';
import 'places.dart';

enum PlaceField { commune, lieuDit, localCode }

class PlaceAutofill {
  final _auto = <PlaceField, String>{};
  Place? place;
  bool outOfArea = false;

  bool isAuto(PlaceField field, String value) =>
      value.trim().isNotEmpty && _auto[field] == value;

  bool _free(PlaceField field, String value) =>
      value.trim().isEmpty || _auto[field] == value;

  void markEdited(PlaceField field) => _auto.remove(field);

  void observe(Place? found) {
    place = found;
    outOfArea = found == null;
  }

  void apply(
    NestDraft draft,
    Place? found, {
    bool force = false,
    String Function(String communeName)? localCode,
  }) {
    observe(found);
    final insee = found?.commune.insee ?? '';
    if (force ? found != null : _free(PlaceField.commune, draft.communeInsee)) {
      draft.communeInsee = insee;
      _auto[PlaceField.commune] = insee;
    }
    final lieuDit = found?.lieuDit?.name ?? '';
    if (force ? lieuDit.isNotEmpty : _free(PlaceField.lieuDit, draft.lieuDit)) {
      draft.lieuDit = lieuDit;
      _auto[PlaceField.lieuDit] = lieuDit;
    }
    if (localCode != null && _free(PlaceField.localCode, draft.localCode)) {
      final name = found?.commune.name;
      final code = name == null ? '' : localCode(name);
      draft.localCode = code;
      _auto[PlaceField.localCode] = code;
    }
  }

  bool refreshLocalCode(
    NestDraft draft,
    String Function(String communeName)? localCode,
  ) {
    final name = place?.commune.name;
    if (localCode == null || name == null) return false;
    if (!_free(PlaceField.localCode, draft.localCode)) return false;
    final code = localCode(name);
    if (code == draft.localCode) return false;
    draft.localCode = code;
    _auto[PlaceField.localCode] = code;
    return true;
  }

  List<({PlaceField field, String from, String to})> changes(NestDraft draft) {
    final p = place;
    if (p == null) return const [];
    final out = <({PlaceField field, String from, String to})>[];
    final insee = draft.communeInsee.trim().toUpperCase();
    if (insee != p.commune.insee) {
      out.add((field: PlaceField.commune, from: insee, to: p.commune.label));
    }
    final lieuDit = p.lieuDit?.name;
    if (lieuDit != null && draft.lieuDit.trim() != lieuDit) {
      out.add((field: PlaceField.lieuDit, from: draft.lieuDit.trim(), to: lieuDit));
    }
    return out;
  }

  bool differs(NestDraft draft) {
    final p = place;
    if (p == null) return false;
    return draft.communeInsee.trim().toUpperCase() != p.commune.insee ||
        (p.lieuDit != null && draft.lieuDit.trim() != p.lieuDit!.name);
  }
}

String shortCommune(String name) {
  final plain = name
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[ÀÂÄ]'), 'A')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[ÉÈÊË]'), 'E')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ÎÏ]'), 'I')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ÔÖ]'), 'O')
      .replaceAll(RegExp('[ùûü]'), 'u')
      .replaceAll(RegExp('[ÙÛÜ]'), 'U')
      .replaceAll('ç', 'c')
      .replaceAll('Ç', 'C')
      .replaceAll('œ', 'oe')
      .replaceAll('Œ', 'Oe')
      .replaceAll('ÿ', 'y')
      .replaceAll(RegExp(r"[\s'’]+"), '-')
      .replaceAll(RegExp('^Saint-'), 'St-')
      .replaceAll(RegExp('^Sainte-'), 'Ste-')
      .replaceAll(RegExp('-Saint-'), '-St-')
      .replaceAll(RegExp('-Sainte-'), '-Ste-')
      .replaceAll(RegExp('[^A-Za-z0-9-]'), '');
  final cut = plain.length > 20 ? plain.substring(0, 20) : plain;
  return cut.replaceAll(RegExp(r'-+$'), '');
}

String suggestLocalCode({
  required String communeName,
  required int seasonYear,
  required Iterable<({String? code, int year})> mine,
}) {
  final taken = {
    for (final n in mine)
      if (n.code != null && n.code!.trim().isNotEmpty) n.code!.trim().toLowerCase(),
  };
  final yy = seasonYearSuffix(seasonYear);
  final prefix = '${shortCommune(communeName)}-$yy-';
  var n = mine.where((m) => m.year == seasonYear).length + 1;
  while (taken.contains('$prefix$n'.toLowerCase())) {
    n++;
  }
  return '$prefix$n';
}

typedef JsonGet = Future<Object?> Function(Uri uri);

String round3(double v) => v.toStringAsFixed(3);

class OnlinePlaceLookup {
  OnlinePlaceLookup(this._get);

  final JsonGet _get;

  Future<Place?> lookup(double lat, double lon) async {
    final at = {'lat': round3(lat), 'lon': round3(lon)};
    final communes = await _get(
      Uri.https('geo.api.gouv.fr', '/communes', {
        ...at,
        'fields': 'nom,code,codesPostaux,departement,region',
      }),
    );
    if (communes is! List || communes.isEmpty) return null;
    final c = communes.first as Map<String, dynamic>;
    final dep = (c['departement'] as Map?) ?? const {};
    final region = (c['region'] as Map?) ?? const {};
    final commune = Commune(
      insee: c['code'] as String,
      name: c['nom'] as String,
      postcodes: [for (final p in (c['codesPostaux'] as List? ?? const [])) '$p'],
      departementCode: '${dep['code'] ?? ''}',
      departementName: '${dep['nom'] ?? ''}',
      regionCode: '${region['code'] ?? ''}',
      regionName: '${region['nom'] ?? ''}',
      core: false,
    );
    LieuDit? lieuDit;
    try {
      final poi = await _get(
        Uri.https('data.geopf.fr', '/geocodage/reverse', {
          ...at,
          'index': 'poi',
          'limit': '10',
        }),
      );
      final features = poi is Map ? poi['features'] : null;
      for (final f in features is List ? features : const []) {
        final p = (f as Map)['properties'] as Map? ?? const {};
        final categories = [for (final c in (p['category'] as List? ?? const [])) '$c'];
        final distance = (p['distance'] as num?)?.round() ?? lieuDitRadiusM + 1;
        final name = p['toponym'] as String?;
        if (name == null || distance > lieuDitRadiusM) continue;
        if (!categories.any((c) => c.startsWith('lieu-dit') || c == 'bois')) continue;
        lieuDit = LieuDit(name, distance);
        break;
      }
    } on Object {
      lieuDit = null;
    }
    return Place(commune, lieuDit);
  }
}

final onlinePlaceLookupProvider = Provider<OnlinePlaceLookup>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );
  ref.onDispose(dio.close);
  return OnlinePlaceLookup((uri) async => (await dio.getUri<Object?>(uri)).data);
});
