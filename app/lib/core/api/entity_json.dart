import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';

String _iso(DateTime value) => value.toUtc().toIso8601String();

DateTime _dt(Object? value) => DateTime.parse(value as String).toUtc();

DateTime? _dtn(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toUtc();

double? _dbl(Object? value) => (value as num?)?.toDouble();

int? _int(Object? value) => (value as num?)?.toInt();

Value<T> _v<T>(T value) => Value(value);

Map<String, dynamic> observationToPushJson(Observation o) => {
      'id': o.id,
      'created_at': _iso(o.createdAt),
      'updated_at': _iso(o.updatedAt),
      'deleted_at': o.deletedAt == null ? null : _iso(o.deletedAt!),
      'observed_at': _iso(o.observedAt),
      'lat': o.lat,
      'lon': o.lon,
      'location_source': o.locationSource,
      'gps_accuracy_m': o.gpsAccuracyM,
      'species': o.species,
      'sex': o.sex,
      'breeding_index': o.breedingIndex,
      'tag_status': o.tagStatus,
      'wing_tag_code': o.tagStatus == 'read' ? o.wingTagCode : null,
      'ring_number': o.tagStatus == 'read' ? o.ringNumber : null,
      'melanistic': o.melanistic,
      'count': o.count,
      'notes': o.notes,
      'nest_id': o.nestId,
    };

ObservationsCompanion observationFromServer(
  Map<String, dynamic> json, {
  String? syncError,
}) =>
    ObservationsCompanion(
      id: _v(json['id'] as String),
      authorId: _v(json['author_id'] as String?),
      authorPseudonym: _v(json['author_pseudonym'] as String?),
      createdAt: _v(_dt(json['created_at'])),
      updatedAt: _v(_dt(json['updated_at'])),
      deletedAt: _v(_dtn(json['deleted_at'])),
      observedAt: _v(_dt(json['observed_at'])),
      lat: _v((json['lat'] as num).toDouble()),
      lon: _v((json['lon'] as num).toDouble()),
      locationSource: _v(json['location_source'] as String),
      gpsAccuracyM: _v(_dbl(json['gps_accuracy_m'])),
      species: _v(json['species'] as String),
      sex: _v(json['sex'] as String),
      breedingIndex: _v(_int(json['breeding_index'])!),
      tagStatus: _v(json['tag_status'] as String),
      wingTagCode: _v(json['wing_tag_code'] as String?),
      ringNumber: _v(json['ring_number'] as String?),
      melanistic: _v(json['melanistic'] as bool? ?? false),
      count: _v(_int(json['count']) ?? 1),
      notes: _v(json['notes'] as String? ?? ''),
      nestId: _v(json['nest_id'] as String?),
      locationPrecision: _v(json['location_precision'] as String? ?? 'exact'),
      sensitive: _v(json['sensitive'] as bool? ?? false),
      regionCode: _v(json['region_code'] as String?),
      departementCode: _v(json['departement_code'] as String?),
      sectorId: _v(json['sector_id'] as String?),
      votesUp: _v(_int(json['votes_up']) ?? 0),
      votesDown: _v(_int(json['votes_down']) ?? 0),
      score: _v(_dbl(json['score']) ?? 0),
      myVote: _v(_int(json['my_vote'])),
      syncError: _v(syncError),
    );

Map<String, dynamic> nestToPushJson(Nest n) => {
      'id': n.id,
      'created_at': _iso(n.createdAt),
      'updated_at': _iso(n.updatedAt),
      'deleted_at': n.deletedAt == null ? null : _iso(n.deletedAt!),
      'species': n.species,
      'season_year': n.seasonYear,
      'sheet_type': n.sheetType,
      'nest_type': n.nestType,
      'status': n.status,
      'local_code': n.localCode,
      'lat': n.lat,
      'lon': n.lon,
      'commune_insee': n.communeInsee,
      'lieu_dit': n.lieuDit,
      'pair_found_on': n.pairFoundOn,
      'nest_found_on': n.nestFoundOn,
      'first_visit_on': n.firstVisitOn,
      'laying_estimated_on': n.layingEstimatedOn,
      'fledging_on': n.fledgingOn,
      'harvest_on': n.harvestOn,
      'harvest_precision': n.harvestPrecision,
      'brood_stage_first_visit': n.broodStageFirstVisit,
      'drone_used': n.droneUsed,
      'drone_flights': n.droneFlights,
      'eggs_count': n.eggsCount,
      'laying_code': n.layingCode,
      'eggs_unhatched': n.eggsUnhatched,
      'chicks_max': n.chicksMax,
      'chicks_dead_in_nest': n.chicksDeadInNest,
      'chicks_missing': n.chicksMissing,
      'chicks_ringed': n.chicksRinged,
      'fledged_before_harvest': n.fledgedBeforeHarvest,
      'fledged_after_harvest': n.fledgedAfterHarvest,
      'fledged_ringed': n.fledgedRinged,
      'dead_after_fledging': n.deadAfterFledging,
      'failure_cause': n.failureCause,
      'habitat': n.habitat,
      'protection_method': n.protectionMethod,
      'stakes': n.stakes,
      'protection_installed_on': n.protectionInstalledOn,
      'protection_removed_on': n.protectionRemovedOn,
      'protection_moves': jsonDecode(n.protectionMoves),
      'male_identity': n.maleIdentity,
      'male_tag_code': n.maleTagCode,
      'male_ring': n.maleRing,
      'male_melanistic': n.maleMelanistic,
      'female_identity': n.femaleIdentity,
      'female_tag_code': n.femaleTagCode,
      'female_ring': n.femaleRing,
      'female_melanistic': n.femaleMelanistic,
      'farmer_agreement': n.farmerAgreement,
      'farmer_contacted_on': n.farmerContactedOn,
      'farmer_contact': n.farmerContact,
      'remarks': n.remarks,
    };

NestsCompanion nestFromServer(Map<String, dynamic> json, {String? syncError}) =>
    NestsCompanion(
      id: _v(json['id'] as String),
      authorId: _v(json['author_id'] as String?),
      authorPseudonym: _v(json['author_pseudonym'] as String?),
      createdAt: _v(_dt(json['created_at'])),
      updatedAt: _v(_dt(json['updated_at'])),
      deletedAt: _v(_dtn(json['deleted_at'])),
      species: _v(json['species'] as String),
      seasonYear: _v(_int(json['season_year'])!),
      sheetType: _v(json['sheet_type'] as String),
      nestType: _v(json['nest_type'] as String),
      status: _v(json['status'] as String),
      localCode: _v(json['local_code'] as String?),
      lat: _v((json['lat'] as num).toDouble()),
      lon: _v((json['lon'] as num).toDouble()),
      communeInsee: _v(json['commune_insee'] as String?),
      lieuDit: _v(json['lieu_dit'] as String?),
      pairFoundOn: _v(json['pair_found_on'] as String?),
      nestFoundOn: _v(json['nest_found_on'] as String?),
      firstVisitOn: _v(json['first_visit_on'] as String?),
      layingEstimatedOn: _v(json['laying_estimated_on'] as String?),
      fledgingOn: _v(json['fledging_on'] as String?),
      harvestOn: _v(json['harvest_on'] as String?),
      harvestPrecision: _v(json['harvest_precision'] as String? ?? 'exact'),
      broodStageFirstVisit: _v(json['brood_stage_first_visit'] as String?),
      droneUsed: _v(json['drone_used'] as bool? ?? false),
      droneFlights: _v(_int(json['drone_flights']) ?? 0),
      eggsCount: _v(_int(json['eggs_count'])),
      layingCode: _v(json['laying_code'] as String?),
      eggsUnhatched: _v(_int(json['eggs_unhatched'])),
      chicksMax: _v(_int(json['chicks_max'])),
      chicksDeadInNest: _v(_int(json['chicks_dead_in_nest'])),
      chicksMissing: _v(_int(json['chicks_missing'])),
      chicksRinged: _v(_int(json['chicks_ringed'])),
      fledgedBeforeHarvest: _v(_int(json['fledged_before_harvest'])),
      fledgedAfterHarvest: _v(_int(json['fledged_after_harvest'])),
      fledgedRinged: _v(_int(json['fledged_ringed'])),
      deadAfterFledging: _v(_int(json['dead_after_fledging'])),
      failureCause: _v(json['failure_cause'] as String?),
      habitat: _v(json['habitat'] as String?),
      protectionMethod: _v(json['protection_method'] as String? ?? 'NON'),
      stakes: _v(json['stakes'] as bool? ?? false),
      protectionInstalledOn: _v(json['protection_installed_on'] as String?),
      protectionRemovedOn: _v(json['protection_removed_on'] as String?),
      protectionMoves: _v(jsonEncode(json['protection_moves'] ?? const <int>[])),
      maleIdentity: _v(json['male_identity'] as String? ?? 'unknown'),
      maleTagCode: _v(json['male_tag_code'] as String?),
      maleRing: _v(json['male_ring'] as String?),
      maleMelanistic: _v(json['male_melanistic'] as bool? ?? false),
      femaleIdentity: _v(json['female_identity'] as String? ?? 'unknown'),
      femaleTagCode: _v(json['female_tag_code'] as String?),
      femaleRing: _v(json['female_ring'] as String?),
      femaleMelanistic: _v(json['female_melanistic'] as bool? ?? false),
      farmerAgreement: _v(json['farmer_agreement'] as String? ?? 'pending'),
      farmerContactedOn: _v(json['farmer_contacted_on'] as String?),
      farmerContact: _v(json['farmer_contact'] as String?),
      remarks: _v(json['remarks'] as String?),
      locationPrecision: _v(json['location_precision'] as String? ?? 'exact'),
      nationalCode: _v(json['national_code'] as String?),
      regionCode: _v(json['region_code'] as String?),
      departementCode: _v(json['departement_code'] as String?),
      sectorId: _v(json['sector_id'] as String?),
      fledgedTotal: _v(_int(json['fledged_total'])),
      protectionMovesTotalM: _v(_int(json['protection_moves_total_m']) ?? 0),
      statusHistory: _v(jsonEncode(json['status_history'] ?? const <dynamic>[])),
      syncError: _v(syncError),
    );

Map<String, dynamic> nestVisitToPushJson(NestVisit v) => {
      'id': v.id,
      'created_at': _iso(v.createdAt),
      'updated_at': _iso(v.updatedAt),
      'deleted_at': v.deletedAt == null ? null : _iso(v.deletedAt!),
      'nest_id': v.nestId,
      'visited_at': _iso(v.visitedAt),
      'eggs_seen': v.eggsSeen,
      'chicks_seen': v.chicksSeen,
      'notes': v.notes,
    };

NestVisitsCompanion nestVisitFromServer(
  Map<String, dynamic> json, {
  String? syncError,
}) =>
    NestVisitsCompanion(
      id: _v(json['id'] as String),
      nestId: _v(json['nest_id'] as String),
      authorId: _v(json['author_id'] as String?),
      createdAt: _v(_dt(json['created_at'])),
      updatedAt: _v(_dt(json['updated_at'])),
      deletedAt: _v(_dtn(json['deleted_at'])),
      visitedAt: _v(_dt(json['visited_at'])),
      eggsSeen: _v(_int(json['eggs_seen'])),
      chicksSeen: _v(_int(json['chicks_seen'])),
      notes: _v(json['notes'] as String?),
      syncError: _v(syncError),
    );

Map<String, dynamic> nestChickToPushJson(NestChick c) => {
      'id': c.id,
      'created_at': _iso(c.createdAt),
      'updated_at': _iso(c.updatedAt),
      'deleted_at': c.deletedAt == null ? null : _iso(c.deletedAt!),
      'nest_id': c.nestId,
      'ring_number': c.ringNumber,
      'weight_g': c.weightG,
      'sex': c.sex,
      'wing_mm': c.wingMm,
      'ringed_on': c.ringedOn,
    };

NestChicksCompanion nestChickFromServer(
  Map<String, dynamic> json, {
  String? syncError,
}) =>
    NestChicksCompanion(
      id: _v(json['id'] as String),
      nestId: _v(json['nest_id'] as String),
      authorId: _v(json['author_id'] as String?),
      createdAt: _v(_dt(json['created_at'])),
      updatedAt: _v(_dt(json['updated_at'])),
      deletedAt: _v(_dtn(json['deleted_at'])),
      ringNumber: _v(json['ring_number'] as String?),
      weightG: _v(_int(json['weight_g'])),
      sex: _v(json['sex'] as String? ?? '?'),
      wingMm: _v(_int(json['wing_mm'])),
      ringedOn: _v(json['ringed_on'] as String?),
      ageDays: _v(_int(json['age_days'])),
      birthOn: _v(json['birth_on'] as String?),
      syncError: _v(syncError),
    );

Map<String, dynamic> fieldDayToPushJson(FieldDay d) => {
      'id': d.id,
      'created_at': _iso(d.createdAt),
      'updated_at': _iso(d.updatedAt),
      'deleted_at': d.deletedAt == null ? null : _iso(d.deletedAt!),
      'day': d.day,
      'km': d.km,
      'duration_min': d.durationMin,
      'mode': d.mode,
      'sector_id': d.sectorId,
      'notes': d.notes,
    };

FieldDaysCompanion fieldDayFromServer(
  Map<String, dynamic> json, {
  String? syncError,
}) {
  final mode = json['mode'] as String? ?? 'car';
  final km = _int(json['km']) ?? 0;
  return FieldDaysCompanion(
    id: _v(json['id'] as String),
    authorId: _v(json['author_id'] as String?),
    authorPseudonym: _v(json['author_pseudonym'] as String?),
    day: _v(json['day'] as String),
    km: _v(km),
    durationMin: _v(_int(json['duration_min'])),
    mode: _v(mode),
    sectorId: _v(json['sector_id'] as String?),
    notes: _v(json['notes'] as String? ?? ''),
    staff: _v(json['staff'] as bool? ?? false),
    countedKm: _v(
      _int(json['counted_km']) ?? (mode == 'carpool_passenger' ? 0 : km),
    ),
    createdAt: _v(_dt(json['created_at'])),
    updatedAt: _v(_dt(json['updated_at'])),
    deletedAt: _v(_dtn(json['deleted_at'])),
    updatedBy: _v(json['updated_by'] as String?),
    syncError: _v(syncError),
  );
}
