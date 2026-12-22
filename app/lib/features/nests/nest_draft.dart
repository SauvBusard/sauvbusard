import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../../i18n/strings.g.dart';
import 'nest_record.dart';
import 'nest_rules.dart';

class NestDraft {
  NestDraft({
    required this.id,
    required this.seasonYear,
    this.status = 'suspected',
    this.sheetType = 'NID',
    this.nestType = 'birth',
    this.species = 'unknown',
  });

  factory NestDraft.fromRecord(NestRecord r) {
    String text(String key) => r.str(key) ?? '';
    String number(String key) => r.integer(key)?.toString() ?? '';
    return NestDraft(
      id: r.id,
      seasonYear: r.seasonYear,
      status: r.status,
      sheetType: r.str('sheet_type') ?? 'NID',
      nestType: r.str('nest_type') ?? 'birth',
      species: r.species,
    )
      ..lat = r.lat
      ..lon = r.lon
      ..localCode = text('local_code')
      ..communeInsee = text('commune_insee')
      ..lieuDit = text('lieu_dit')
      ..habitat = text('habitat')
      ..pairFoundOn = r.str('pair_found_on')
      ..nestFoundOn = r.str('nest_found_on')
      ..firstVisitOn = r.str('first_visit_on')
      ..layingEstimatedOn = r.str('laying_estimated_on')
      ..fledgingOn = r.str('fledging_on')
      ..harvestOn = r.str('harvest_on')
      ..harvestPrecision = r.str('harvest_precision') ?? 'exact'
      ..broodStage = text('brood_stage_first_visit')
      ..droneUsed = r.flag('drone_used')
      ..droneFlights = r.integer('drone_flights')?.toString() ?? '0'
      ..eggsCount = number('eggs_count')
      ..layingCode = text('laying_code')
      ..eggsUnhatched = number('eggs_unhatched')
      ..chicksMax = number('chicks_max')
      ..chicksDeadInNest = number('chicks_dead_in_nest')
      ..chicksMissing = number('chicks_missing')
      ..chicksRinged = number('chicks_ringed')
      ..fledgedBeforeHarvest = number('fledged_before_harvest')
      ..fledgedAfterHarvest = number('fledged_after_harvest')
      ..fledgedRinged = number('fledged_ringed')
      ..deadAfterFledging = number('dead_after_fledging')
      ..failureCause = text('failure_cause')
      ..protectionMethod = r.str('protection_method') ?? 'NON'
      ..stakes = r.flag('stakes')
      ..protectionInstalledOn = r.str('protection_installed_on')
      ..protectionRemovedOn = r.str('protection_removed_on')
      ..moves = [for (final m in r.moves) '$m']
      ..maleIdentity = r.str('male_identity') ?? 'unknown'
      ..maleTagCode = text('male_tag_code')
      ..maleRing = text('male_ring')
      ..maleMelanistic = r.flag('male_melanistic')
      ..femaleIdentity = r.str('female_identity') ?? 'unknown'
      ..femaleTagCode = text('female_tag_code')
      ..femaleRing = text('female_ring')
      ..femaleMelanistic = r.flag('female_melanistic')
      ..farmerAgreement = r.str('farmer_agreement') ?? 'pending'
      ..farmerContactedOn = r.str('farmer_contacted_on')
      ..farmerContact = text('farmer_contact')
      ..remarks = text('remarks');
  }

  final String id;
  int seasonYear;
  String status;
  String sheetType;
  String nestType;
  String species;
  double? lat;
  double? lon;
  String localCode = '';
  String communeInsee = '';
  String lieuDit = '';
  String habitat = '';
  String? pairFoundOn;
  String? nestFoundOn;
  String? firstVisitOn;
  String? layingEstimatedOn;
  String? fledgingOn;
  String? harvestOn;
  String harvestPrecision = 'exact';
  String broodStage = '';
  bool droneUsed = false;
  String droneFlights = '0';
  String eggsCount = '';
  String layingCode = '';
  String eggsUnhatched = '';
  String chicksMax = '';
  String chicksDeadInNest = '';
  String chicksMissing = '';
  String chicksRinged = '';
  String fledgedBeforeHarvest = '';
  String fledgedAfterHarvest = '';
  String fledgedRinged = '';
  String deadAfterFledging = '';
  String failureCause = '';
  String protectionMethod = 'NON';
  bool stakes = false;
  String? protectionInstalledOn;
  String? protectionRemovedOn;
  List<String> moves = [];
  String maleIdentity = 'unknown';
  String maleTagCode = '';
  String maleRing = '';
  bool maleMelanistic = false;
  String femaleIdentity = 'unknown';
  String femaleTagCode = '';
  String femaleRing = '';
  bool femaleMelanistic = false;
  String farmerAgreement = 'pending';
  String? farmerContactedOn;
  String farmerContact = '';
  String remarks = '';

  bool get hasLocation => lat != null && lon != null;

  int? get fledgedTotal => sumOrNull(
        parseNonNegative(fledgedBeforeHarvest),
        parseNonNegative(fledgedAfterHarvest),
      );

  int get movesTotal => moves.fold(0, (sum, m) => sum + (parseNonNegative(m) ?? 0));

  String? _clean(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  NestsCompanion toCompanion({
    required DateTime now,
    required DateTime createdAt,
    String? authorId,
    String? authorPseudonym,
    String? historyJson,
  }) {
    return NestsCompanion(
      id: Value(id),
      authorId: authorId == null ? const Value.absent() : Value(authorId),
      authorPseudonym:
          authorPseudonym == null ? const Value.absent() : Value(authorPseudonym),
      createdAt: Value(createdAt.toUtc()),
      updatedAt: Value(now.toUtc()),
      species: Value(species),
      seasonYear: Value(seasonYear),
      sheetType: Value(sheetType),
      nestType: Value(nestType),
      status: Value(status),
      localCode: Value(_clean(localCode)),
      lat: Value(lat!),
      lon: Value(lon!),
      communeInsee: Value(_clean(communeInsee)),
      lieuDit: Value(_clean(lieuDit)),
      pairFoundOn: Value(pairFoundOn),
      nestFoundOn: Value(nestFoundOn),
      firstVisitOn: Value(firstVisitOn),
      layingEstimatedOn: Value(layingEstimatedOn),
      fledgingOn: Value(fledgingOn),
      harvestOn: Value(harvestOn),
      harvestPrecision: Value(harvestPrecision),
      broodStageFirstVisit: Value(_clean(broodStage)),
      droneUsed: Value(droneUsed),
      droneFlights: Value(parseNonNegative(droneFlights) ?? 0),
      eggsCount: Value(parseNonNegative(eggsCount)),
      layingCode: Value(_clean(layingCode)),
      eggsUnhatched: Value(parseNonNegative(eggsUnhatched)),
      chicksMax: Value(parseNonNegative(chicksMax)),
      chicksDeadInNest: Value(parseNonNegative(chicksDeadInNest)),
      chicksMissing: Value(parseNonNegative(chicksMissing)),
      chicksRinged: Value(parseNonNegative(chicksRinged)),
      fledgedBeforeHarvest: Value(parseNonNegative(fledgedBeforeHarvest)),
      fledgedAfterHarvest: Value(parseNonNegative(fledgedAfterHarvest)),
      fledgedRinged: Value(parseNonNegative(fledgedRinged)),
      deadAfterFledging: Value(parseNonNegative(deadAfterFledging)),
      failureCause: Value(_clean(failureCause)),
      habitat: Value(_clean(habitat)),
      protectionMethod: Value(protectionMethod),
      stakes: Value(stakes),
      protectionInstalledOn: Value(protectionInstalledOn),
      protectionRemovedOn: Value(protectionRemovedOn),
      protectionMoves: Value(
        '[${moves.map((m) => parseNonNegative(m) ?? 0).join(',')}]',
      ),
      maleIdentity: Value(maleIdentity),
      maleTagCode: Value(_clean(maleTagCode.toUpperCase())),
      maleRing: Value(_clean(maleRing)),
      maleMelanistic: Value(maleMelanistic),
      femaleIdentity: Value(femaleIdentity),
      femaleTagCode: Value(_clean(femaleTagCode.toUpperCase())),
      femaleRing: Value(_clean(femaleRing)),
      femaleMelanistic: Value(femaleMelanistic),
      farmerAgreement: Value(farmerAgreement),
      farmerContactedOn: Value(farmerContactedOn),
      farmerContact: Value(_clean(farmerContact)),
      remarks: Value(_clean(remarks)),
      fledgedTotal: Value(fledgedTotal),
      protectionMovesTotalM: Value(movesTotal),
      statusHistory:
          historyJson == null ? const Value.absent() : Value(historyJson),
      syncError: const Value(null),
    );
  }

  List<String> errors() {
    final f = t.nests.fields;
    final v = t.nests.validation;
    final out = <String>[];
    if (!hasLocation) out.add(v.location);
    if (seasonYear < 1990 || seasonYear > 2100) out.add(v.year);
    final insee = communeInsee.trim().toUpperCase();
    if (insee.isNotEmpty && !inseePattern.hasMatch(insee)) out.add(v.commune);
    final numbers = <String, String>{
      f.drone_flights: droneFlights,
      f.eggs_count: eggsCount,
      f.eggs_unhatched: eggsUnhatched,
      f.chicks_max: chicksMax,
      f.chicks_dead_in_nest: chicksDeadInNest,
      f.chicks_missing: chicksMissing,
      f.chicks_ringed: chicksRinged,
      f.fledged_before_harvest: fledgedBeforeHarvest,
      f.fledged_after_harvest: fledgedAfterHarvest,
      f.fledged_ringed: fledgedRinged,
      f.dead_after_fledging: deadAfterFledging,
      for (var i = 0; i < moves.length; i++) f.move(n: '${i + 1}'): moves[i],
    };
    numbers.forEach((label, value) {
      if (!isBlankOrNonNegative(value)) out.add(v.number(field: label));
    });
    final limits = <String, ({String value, int max})>{
      f.local_code: (value: localCode, max: 32),
      f.lieu_dit: (value: lieuDit, max: 128),
      f.brood_stage: (value: broodStage, max: 128),
      f.failure_cause: (value: failureCause, max: 256),
      f.tag_code: (value: maleTagCode, max: 16),
      f.farmer_contact: (value: farmerContact, max: 512),
      f.remarks: (value: remarks, max: 2000),
    };
    limits.forEach((label, rule) {
      if (rule.value.length > rule.max) {
        out.add(v.too_long(field: label, max: '${rule.max}'));
      }
    });
    if (femaleTagCode.length > 16) {
      out.add(v.too_long(field: f.tag_code, max: '16'));
    }
    if (moves.length > 6) out.add(v.moves_max);
    return out;
  }

  List<String> warnings() => [for (final w in _warnings()) w.$2];

  Map<String, String> fieldWarnings() => {
    for (final w in _warnings())
      if (w.$1 != null) w.$1!: w.$2,
  };

  List<(String?, String)> _warnings() {
    final w = t.nests.warnings;
    final out = <(String?, String)>[];
    final eggs = parseNonNegative(eggsCount);
    final chicks = parseNonNegative(chicksMax);
    final fledged = fledgedTotal;
    final flights = parseNonNegative(droneFlights);
    final ringed = parseNonNegative(chicksRinged);
    if (eggs != null && eggs > 8) out.add(('eggs_count', w.eggs(value: '$eggs')));
    if (chicks != null && chicks > 8) {
      out.add(('chicks_max', w.chicks(value: '$chicks')));
    }
    if (eggs != null && chicks != null && chicks > eggs) {
      out.add(('chicks_max', w.chicks_vs_eggs));
    }
    if (chicks != null && fledged != null && fledged > chicks) {
      out.add(('fledged_before_harvest', w.fledged_vs_chicks));
    }
    if (chicks != null && ringed != null && ringed > chicks) {
      out.add(('chicks_ringed', w.ringed_vs_chicks));
    }
    if (flights != null && flights > 20) {
      out.add(('drone_flights', w.drone_flights(value: '$flights')));
    }
    if (movesTotal > 500) out.add((null, w.moves(value: '$movesTotal')));
    if (_datesDisordered) out.add((null, w.dates_order));
    return out;
  }

  bool get _datesDisordered {
    final ordered = [
      nestFoundOn,
      firstVisitOn,
      fledgingOn,
    ].whereType<String>().toList();
    for (var i = 1; i < ordered.length; i++) {
      if (ordered[i].compareTo(ordered[i - 1]) < 0) return true;
    }
    return false;
  }

  @visibleForTesting
  static NestDraft blank(String id, int year) => NestDraft(id: id, seasonYear: year);
}
