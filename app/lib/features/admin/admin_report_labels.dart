import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'admin_models.dart';

const reportDecisions = ['dismiss', 'trash', 'suspend', 'trash_and_suspend'];
const reportReasonCodes = [
  'inappropriate',
  'harassment',
  'personal_data',
  'false_data',
  'spam',
  'other',
];
const reportLateHours = 24;

String reportReasonLabel(String code) => t.moderation.reasons[code] ?? code;

String reportKindLabel(String type) => t.admin.reports_screen.kind[type] ?? type;

String reportAgeLabel(int hours) {
  final a = t.admin.reports_screen;
  if (hours < 1) return a.age_lt_hour;
  if (hours < 48) return a.age_hours(hours: hours);
  return a.age_days(days: hours ~/ 24);
}

String reportAgeText(AdminReportGroup group, DateTime now) {
  final hours = group.ageHours(now);
  final age = reportAgeLabel(hours);
  final a = t.admin.reports_screen;
  return hours > reportLateHours ? a.age_late(age: age) : a.age(age: age);
}

String reportAuthorLine(AdminReportGroup group) {
  final a = t.admin.reports_screen;
  if (group.targetType == 'user') return a.profile;
  final who = group.targetAuthorPseudonym;
  return group.targetAuthorId == null || who == null ? a.author_deleted : a.author(pseudonym: who);
}

String reportRecap(AdminReportGroup group) {
  final r = t.admin.report;
  final decision = group.decision;
  if (decision == null) return '';
  final recap = r.recap[decision] ?? decision;
  final at = group.resolvedAt;
  return at == null ? recap : r.resolved_on(recap: recap, date: SbFormat.date(at.toLocal()));
}

String reportEffectText(String decision, AdminReportGroup group, String reason) {
  final r = t.admin.report;
  final what = r.definite[group.targetType] ?? '';
  final who = group.targetAuthorPseudonym ?? r.unknown_author;
  final warned = r.warned(who: who, reason: reportReasonLabel(reason).toLowerCase());
  return switch (decision) {
    'dismiss' => r.effect_dismiss(what: what),
    'trash' => r.effect_trash(what: what, warned: warned),
    'suspend' =>
      group.targetType == 'user'
          ? r.effect_suspend_user(who: who, warned: warned)
          : r.effect_suspend(who: who, warned: warned),
    _ => r.effect_trash_and_suspend(what: what, who: who, warned: warned),
  };
}

String reportDoneMessage(AdminReportGroup group) {
  final r = t.admin.report;
  final what = r.definite[group.targetType] ?? '';
  final who = group.targetAuthorPseudonym ?? r.unknown_author;
  return switch (group.decision) {
    'trash' => r.done_trash(what: what),
    'suspend' => r.done_suspend(who: who),
    'trash_and_suspend' => r.done_trash_and_suspend(what: what, who: who),
    _ => r.done_dismiss,
  };
}
