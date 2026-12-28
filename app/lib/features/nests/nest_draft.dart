import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../../i18n/strings.g.dart';
import 'nest_record.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';

typedef NestIssue = ({String key, String message});

const nestChoiceFields = [
  'status',
  'sheet_type',
  'nest_type',
  'species',
  'harvest_precision',
  'protection_method',
  'farmer_agreement',
  'male_identity',
  'female_identity',
  'nest_found_on',
];

class NestDraft {
  NestDraft({
    required this.id,
    required int seasonYear,
    this.status = 'suspected',
    this.sheetType = 'CPL',
    this.nestType = 'birth',
    this.species = 'unknown',
  }) : seasonText = '$seasonYear';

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
      ..chosen.addAll(nestChoiceFields)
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
  String seasonText;
  int get seasonYear => int.tryParse(seasonText.trim()) ?? 0;
  set seasonYear(int value) => seasonText = '$value';
  final Set<String> chosen = {};
  String? baseline;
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
      sheetType: Value(resolvedSheetType),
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
      maleRing: Value(_clean(maleRing.toUpperCase())),
      maleMelanistic: Value(maleMelanistic),
      femaleIdentity: Value(femaleIdentity),
      femaleTagCode: Value(_clean(femaleTagCode.toUpperCase())),
      femaleRing: Value(_clean(femaleRing.toUpperCase())),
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

  bool isDefault(String field) => !chosen.contains(field);

  void choose(String field) => chosen.add(field);

  String get resolvedSheetType {
    if (chosen.contains('sheet_type')) return sheetType;
    final seen = (parseNonNegative(eggsCount) ?? 0) > 0 ||
        (parseNonNegative(chicksMax) ?? 0) > 0;
    return seen || status != 'suspected' ? 'NID' : 'CPL';
  }

  String get signature => jsonEncode([
        id,
        seasonText.trim(),
        status,
        resolvedSheetType,
        nestType,
        species,
        lat,
        lon,
        localCode,
        communeInsee,
        lieuDit,
        habitat,
        pairFoundOn,
        nestFoundOn,
        firstVisitOn,
        layingEstimatedOn,
        fledgingOn,
        harvestOn,
        harvestPrecision,
        broodStage,
        droneUsed,
        droneFlights,
        eggsCount,
        layingCode,
        eggsUnhatched,
        chicksMax,
        chicksDeadInNest,
        chicksMissing,
        chicksRinged,
        fledgedBeforeHarvest,
        fledgedAfterHarvest,
        fledgedRinged,
        deadAfterFledging,
        failureCause,
        protectionMethod,
        stakes,
        protectionInstalledOn,
        protectionRemovedOn,
        moves,
        maleIdentity,
        maleTagCode,
        maleRing,
        maleMelanistic,
        femaleIdentity,
        femaleTagCode,
        femaleRing,
        femaleMelanistic,
        farmerAgreement,
        farmerContactedOn,
        farmerContact,
        remarks,
      ]);

  void markBaseline() => baseline = signature;

  bool get isDirty => baseline != null && baseline != signature;

  bool get seasonValid => seasonYear >= 1990 && seasonYear <= 2100;

  List<String> errors() => [for (final i in issues()) i.message];

  List<NestIssue> issues() {
    final f = t.nests.fields;
    final v = t.nests.validation;
    final out = <NestIssue>[];
    if (!hasLocation) {
      out.add((key: NestsKeys.formLocationPick, message: v.location));
    }
    if (!seasonValid) {
      out.add((key: NestsKeys.formSeasonYear, message: v.year));
    }
    final insee = communeInsee.trim().toUpperCase();
    if (insee.isNotEmpty && !inseePattern.hasMatch(insee)) {
      out.add((key: NestsKeys.formCommune, message: v.commune));
    }
    final numbers = <(String, String, String)>[
      (NestsKeys.formDroneFlights, f.drone_flights, droneFlights),
      (NestsKeys.formEggsCount, f.eggs_count, eggsCount),
      (NestsKeys.formEggsUnhatched, f.eggs_unhatched, eggsUnhatched),
      (NestsKeys.formChicksMax, f.chicks_max, chicksMax),
      (NestsKeys.formChicksDeadInNest, f.chicks_dead_in_nest, chicksDeadInNest),
      (NestsKeys.formChicksMissing, f.chicks_missing, chicksMissing),
      (NestsKeys.formChicksRinged, f.chicks_ringed, chicksRinged),
      (NestsKeys.formFledgedBeforeHarvest, f.fledged_before_harvest, fledgedBeforeHarvest),
      (NestsKeys.formFledgedAfterHarvest, f.fledged_after_harvest, fledgedAfterHarvest),
      (NestsKeys.formFledgedRinged, f.fledged_ringed, fledgedRinged),
      (NestsKeys.formDeadAfterFledging, f.dead_after_fledging, deadAfterFledging),
      for (var i = 0; i < moves.length; i++)
        (NestsKeys.formMove(i), f.move(n: '${i + 1}'), moves[i]),
    ];
    for (final (key, label, value) in numbers) {
      if (!isBlankOrNonNegative(value)) {
        out.add((key: key, message: v.number(field: label)));
      }
    }
    final male = '${f.male} · ${f.tag_code}';
    final female = '${f.female} · ${f.tag_code}';
    final limits = <(String, String, String, int)>[
      (NestsKeys.formLocalCode, f.local_code, localCode, 32),
      (NestsKeys.formLieuDit, f.lieu_dit, lieuDit, 128),
      (NestsKeys.formBroodStage, f.brood_stage, broodStage, 128),
      (NestsKeys.formFailureCause, f.failure_cause, failureCause, 256),
      (NestsKeys.formMaleTagCode, male, maleTagCode, 16),
      (NestsKeys.formFemaleTagCode, female, femaleTagCode, 16),
      (NestsKeys.formMaleRing, '${f.male} · ${f.ring}', maleRing, 32),
      (NestsKeys.formFemaleRing, '${f.female} · ${f.ring}', femaleRing, 32),
      (NestsKeys.formFarmerContact, f.farmer_contact, farmerContact, 512),
      (NestsKeys.formRemarks, f.remarks, remarks, 2000),
    ];
    for (final (key, label, value, max) in limits) {
      if (value.length > max) {
        out.add((key: key, message: v.too_long(field: label, max: '$max')));
      }
    }
    if (moves.length > 6) {
      out.add((key: NestsKeys.formMoveAdd, message: v.moves_max));
    }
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
    if (eggs != null && eggs > 8) {
      out.add((NestsKeys.formEggsCount, w.eggs(value: '$eggs')));
    }
    if (chicks != null && chicks > 8) {
      out.add((NestsKeys.formChicksMax, w.chicks(value: '$chicks')));
    }
    if (eggs != null && chicks != null && chicks > eggs) {
      out.add((NestsKeys.formChicksMax, w.chicks_vs_eggs));
    }
    if (chicks != null && fledged != null && fledged > chicks) {
      out.add((NestsKeys.formFledgedBeforeHarvest, w.fledged_vs_chicks));
    }
    if (chicks != null && ringed != null && ringed > chicks) {
      out.add((NestsKeys.formChicksRinged, w.ringed_vs_chicks));
    }
    if (droneUsed && flights != null && flights > 20) {
      out.add((NestsKeys.formDroneFlights, w.drone_flights(value: '$flights')));
    }
    if (movesTotal > 500) {
      out.add((NestsKeys.formMovesTotal, w.moves(value: '$movesTotal')));
    }
    final disorder = datesDisorder;
    if (disorder != null) {
      out.add((
        disorder.laterKey,
        w.dates_order(later: disorder.later, earlier: disorder.earlier),
      ));
    }
    return out;
  }

  ({String laterKey, String later, String earlier})? get datesDisorder {
    final f = t.nests.fields;
    final ordered = <(String, String, String?)>[
      (NestsKeys.formNestFoundOn, f.nest_found_on, nestFoundOn),
      (NestsKeys.formFirstVisitOn, f.first_visit_on, firstVisitOn),
      (NestsKeys.formFledgingOn, f.fledging_on, fledgingOn),
    ].where((d) => d.$3 != null).toList();
    for (var i = 1; i < ordered.length; i++) {
      if (ordered[i].$3!.compareTo(ordered[i - 1].$3!) < 0) {
        return (
          laterKey: ordered[i].$1,
          later: ordered[i].$2,
          earlier: ordered[i - 1].$2,
        );
      }
    }
    return null;
  }

  @visibleForTesting
  static NestDraft blank(String id, int year) => NestDraft(id: id, seasonYear: year);
}
