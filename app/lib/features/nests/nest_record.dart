import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/api/entity_json.dart';
import '../../core/db/database.dart';

@immutable
class NestRecord {
  const NestRecord(this.json);

  factory NestRecord.fromRow(Nest n, {String? nationalCode}) {
    final json = nestToPushJson(n);
    json['author_id'] = n.authorId;
    json['author_pseudonym'] = n.authorPseudonym;
    json['location_precision'] = n.locationPrecision;
    json['national_code'] = n.nationalCode ?? nationalCode;
    json['region_code'] = n.regionCode;
    json['departement_code'] = n.departementCode;
    json['sector_id'] = n.sectorId;
    json['fledged_total'] = n.fledgedTotal;
    json['protection_moves_total_m'] = n.protectionMovesTotalM;
    return NestRecord(json);
  }

  final Map<String, dynamic> json;

  String get id => json['id'] as String;
  String get species => json['species'] as String? ?? 'unknown';
  String get status => json['status'] as String? ?? 'suspected';
  int get seasonYear => (json['season_year'] as num?)?.toInt() ?? 0;
  String? get authorId => json['author_id'] as String?;
  String? get sectorId => json['sector_id'] as String?;
  bool get blurred => json['location_precision'] == 'blurred';
  bool get authorHidden => json['author_hidden'] == true;
  bool get underReview => json['under_review'] == true;
  String? get authorPseudonym => json['author_pseudonym'] as String?;
  double get lat => (json['lat'] as num).toDouble();
  double get lon => (json['lon'] as num).toDouble();

  String? str(String key) {
    final value = json[key];
    if (value == null) return null;
    final text = value.toString();
    return text.isEmpty ? null : text;
  }

  int? integer(String key) => (json[key] as num?)?.toInt();
  bool flag(String key) => json[key] as bool? ?? false;

  List<int> get moves => [
        for (final m in (json['protection_moves'] as List<dynamic>? ?? const []))
          (m as num).toInt(),
      ];
}

@immutable
class VisitView {
  const VisitView({
    required this.id,
    required this.visitedAt,
    this.eggsSeen,
    this.chicksSeen,
    this.notes,
    this.authorId,
  });

  factory VisitView.fromRow(NestVisit v) => VisitView(
        id: v.id,
        visitedAt: v.visitedAt,
        eggsSeen: v.eggsSeen,
        chicksSeen: v.chicksSeen,
        notes: v.notes,
        authorId: v.authorId,
      );

  factory VisitView.fromJson(Map<String, dynamic> json) => VisitView(
        id: json['id'] as String,
        visitedAt: DateTime.parse(json['visited_at'] as String).toUtc(),
        eggsSeen: (json['eggs_seen'] as num?)?.toInt(),
        chicksSeen: (json['chicks_seen'] as num?)?.toInt(),
        notes: json['notes'] as String?,
        authorId: json['author_id'] as String?,
      );

  final String id;
  final DateTime visitedAt;
  final int? eggsSeen;
  final int? chicksSeen;
  final String? notes;
  final String? authorId;
}

@immutable
class ChickView {
  const ChickView({
    required this.id,
    required this.sex,
    this.ringNumber,
    this.weightG,
    this.wingMm,
    this.ringedOn,
    this.ageDays,
    this.birthOn,
  });

  factory ChickView.fromRow(NestChick c) => ChickView(
        id: c.id,
        sex: c.sex,
        ringNumber: c.ringNumber,
        weightG: c.weightG,
        wingMm: c.wingMm,
        ringedOn: c.ringedOn,
        ageDays: c.ageDays,
        birthOn: c.birthOn,
      );

  factory ChickView.fromJson(Map<String, dynamic> json) => ChickView(
        id: json['id'] as String,
        sex: json['sex'] as String? ?? '?',
        ringNumber: json['ring_number'] as String?,
        weightG: (json['weight_g'] as num?)?.toInt(),
        wingMm: (json['wing_mm'] as num?)?.toInt(),
        ringedOn: json['ringed_on'] as String?,
        ageDays: (json['age_days'] as num?)?.toInt(),
        birthOn: json['birth_on'] as String?,
      );

  final String id;
  final String sex;
  final String? ringNumber;
  final int? weightG;
  final int? wingMm;
  final String? ringedOn;
  final int? ageDays;
  final String? birthOn;
}

@immutable
class StatusEvent {
  const StatusEvent({
    required this.id,
    required this.from,
    required this.to,
    required this.changedAt,
    this.actorPseudonym,
    this.note,
  });

  factory StatusEvent.fromJson(Map<String, dynamic> json) => StatusEvent(
        id: json['id'] as String? ?? '',
        from: json['from_status'] as String?,
        to: json['to_status'] as String? ?? 'suspected',
        changedAt: DateTime.parse(json['changed_at'] as String).toUtc(),
        actorPseudonym: json['actor_pseudonym'] as String?,
        note: json['note'] as String?,
      );

  final String id;
  final String? from;
  final String to;
  final DateTime changedAt;
  final String? actorPseudonym;
  final String? note;
}

List<StatusEvent> parseHistory(Object? raw) {
  final decoded = raw is String ? jsonDecode(raw) : raw;
  final events = [
    for (final e in (decoded as List<dynamic>? ?? const []))
      StatusEvent.fromJson(e as Map<String, dynamic>),
  ]..sort((a, b) => a.changedAt.compareTo(b.changedAt));
  return events;
}

String encodeEvent({
  required String id,
  required String? from,
  required String to,
  required DateTime at,
  required String? actor,
  String? note,
}) =>
    jsonEncode({
      'id': id,
      'from_status': from,
      'to_status': to,
      'changed_at': at.toUtc().toIso8601String(),
      'actor_pseudonym': actor,
      'note': note,
    });

@immutable
class NestDetailData {
  const NestDetailData({
    required this.nest,
    required this.visits,
    required this.chicks,
    required this.history,
    required this.local,
  });

  final NestRecord nest;
  final List<VisitView> visits;
  final List<ChickView> chicks;
  final List<StatusEvent> history;
  final bool local;
}
