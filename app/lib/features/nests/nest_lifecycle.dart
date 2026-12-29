import 'package:flutter/widgets.dart';

import '../../core/api/models.dart';
import '../../core/db/database.dart' show Nest;
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'nest_record.dart';
import 'nest_rules.dart';

const finalStatuses = {'fledged_cleared', 'failed'};
const failureStatuses = {'failed', 'failed_protected'};
const staleVisitDays = 7;
const maxNestPhotos = 12;
const maxNestVideos = 2;

bool isFinalStatus(String status) => finalStatuses.contains(status);

bool isFailureStatus(String status) => failureStatuses.contains(status);

enum NestFilter { active, todo, done, all, outside }

String? naturalTransition(String status, Iterable<String> allowed) {
  final index = sbLifecycleSteps.indexOf(status);
  final next = switch (status) {
    'failed_protected' => 'failed',
    _ => index >= 0 && index < sbLifecycleSteps.length - 1 ? sbLifecycleSteps[index + 1] : null,
  };
  return next != null && allowed.contains(next) ? next : null;
}

DateTime? statusSince(List<StatusEvent> history, String status) {
  for (final e in history.reversed) {
    if (e.to == status) return e.changedAt;
  }
  return null;
}

Map<String, DateTime> reachedDates(List<StatusEvent> history) {
  final out = <String, DateTime>{};
  for (final e in history) {
    out.putIfAbsent(e.to, () => e.changedAt);
  }
  return out;
}

bool needsAction({
  required String status,
  required DateTime now,
  DateTime? lastVisit,
  DateTime? since,
}) {
  if (isFinalStatus(status)) return false;
  if (status == 'located' || status == 'marked') return true;
  final reference = lastVisit ?? since;
  if (reference == null) return false;
  return now.difference(reference).inDays > staleVisitDays;
}

bool matchesFilter(
  NestFilter filter,
  String status,
  bool todo, {
  bool outside = false,
}) => switch (filter) {
  NestFilter.active => !isFinalStatus(status),
  NestFilter.todo => todo,
  NestFilter.done => isFinalStatus(status),
  NestFilter.all => true,
  NestFilter.outside => outside,
};

bool canSeeFarmerContact(Me? me, NestRecord nest) {
  if (me == null || nest.str('farmer_contact') == null) return false;
  return nest.authorId == me.id || hasSectorAuthority(me, nest);
}

String? isoDateShort(String? iso) {
  final parsed = iso == null ? null : DateTime.tryParse(iso);
  return parsed == null ? null : SbFormat.date(parsed);
}

double scaledSize(BuildContext context, double size) =>
    MediaQuery.textScalerOf(context).scale(size);

String? todoReason({
  required String status,
  required DateTime now,
  DateTime? lastVisit,
  DateTime? since,
}) {
  if (!needsAction(status: status, now: now, lastVisit: lastVisit, since: since)) {
    return null;
  }
  final l = t.nests.list;
  if (status == 'located' || status == 'marked') return l.todo_reason_protection;
  if (lastVisit != null) {
    return l.todo_reason_visit_days(n: now.difference(lastVisit).inDays);
  }
  return l.todo_reason_status_days(n: now.difference(since!).inDays);
}

String nestSyncReason(String raw) {
  final r = t.nests.detail.sync_reason;
  return switch (raw) {
    'Invalid status transition' => r.invalid_transition,
    'Forbidden' => r.forbidden,
    'Validation failed' => r.validation,
    'Not found' => r.not_found,
    'Payload too large' => r.payload_too_large,
    _ => r.other,
  };
}

bool nestMatchesSearch(Nest nest, String query, String? communeName, String Function(String) fold) {
  final q = fold(query);
  if (q.isEmpty) return true;
  final haystack = fold(
    [
      nest.localCode,
      nest.lieuDit,
      nest.nationalCode,
      nest.communeInsee,
      communeName,
    ].whereType<String>().join(' '),
  );
  return haystack.contains(q);
}
