import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/qa/qa_id.dart';
import '../../core/sync/sync_service.dart' show fieldDayExistsCode;
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../nests/form_widgets.dart' show displayDate, parseIsoDate;
import '../settings/settings_page.dart';
import 'field_day_estimate.dart';
import 'field_days_keys.dart';
import 'field_days_providers.dart';

IconData modeIcon(String mode) => switch (mode) {
  'bike' => Icons.directions_bike_outlined,
  'foot' => Icons.directions_walk_rounded,
  'carpool_passenger' => Icons.airline_seat_recline_normal_outlined,
  _ => Icons.directions_car_outlined,
};

String modeLabel(String mode) => switch (mode) {
  'bike' => t.fieldDays.modes.bike,
  'foot' => t.fieldDays.modes.foot,
  'carpool_passenger' => t.fieldDays.modes.carpool_passenger,
  _ => t.fieldDays.modes.car,
};

class FieldDaysListScreen extends ConsumerWidget {
  const FieldDaysListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = t.fieldDays;
    final sb = context.sb;
    final days = ref.watch(liveFieldDaysProvider).value ?? const <FieldDay>[];
    final staff = ref.watch(currentUserProvider.select((u) => u?.staff ?? false));
    final seasons = seasonTotals(days);
    final used = <String>{};
    return QaId(
      FieldDaysKeys.listScreen,
      child: SettingsPage(
        title: s.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QaId(
              FieldDaysKeys.status,
              child: Text(
                staff ? s.status_staff : s.status_volunteer,
                style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
              ),
            ),
            const SizedBox(height: 12),
            SbButton(
              qaKey: FieldDaysKeys.add,
              label: s.add,
              expanded: true,
              leading: const Icon(Icons.add_rounded),
              onPressed: () => context.push('/settings/field-days/new'),
            ),
            const SizedBox(height: 16),
            if (days.isEmpty)
              SizedBox(
                height: 280,
                child: SbEmptyState(
                  qaKey: FieldDaysKeys.empty,
                  illustration: SbIllustrationKind.field,
                  title: s.empty,
                  message: s.empty_hint,
                ),
              )
            else
              for (final season in seasons) ...[
                _SeasonLine(totals: season),
                SettingsGroup(
                  children: [
                    for (final d in days)
                      if (d.day.startsWith('${season.year}-'))
                        _DayRow(
                          day: d,
                          qaKey: used.add(d.day)
                              ? FieldDaysKeys.row(d.day)
                              : '${FieldDaysKeys.row(d.day)}.${d.id}',
                        ),
                  ],
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _SeasonLine extends StatelessWidget {
  const _SeasonLine({required this.totals});

  final SeasonTotals totals;

  @override
  Widget build(BuildContext context) {
    final s = t.fieldDays;
    final sb = context.sb;
    final days = totals.days == 1
        ? s.season_days_one(count: totals.days)
        : s.season_days_other(count: totals.days);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: QaId(
        FieldDaysKeys.season(totals.year),
        child: Text(
          s.season(
            season: totals.year,
            days: days,
            km: totals.km,
            hours: formatHours(totals.minutes),
          ),
          style: sb.text.label,
        ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.qaKey});

  final FieldDay day;
  final String qaKey;

  @override
  Widget build(BuildContext context) {
    final s = t.fieldDays;
    final sb = context.sb;
    final parsed = parseIsoDate(day.day);
    final passenger = day.mode == 'carpool_passenger';
    final minutes = day.durationMin;
    final parts = [
      passenger ? s.row_passenger(km: day.km) : s.row_km(km: day.km),
      if (minutes != null) s.row_hours(hours: formatHours(minutes)),
      modeLabel(day.mode),
    ];
    final error = day.syncError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbListRow(
          qaKey: qaKey,
          leading: Icon(modeIcon(day.mode), color: sb.colors.inkMuted),
          title: parsed == null ? day.day : displayDate.format(parsed),
          subtitle: parts.join(' · '),
          chevron: true,
          onTap: () => context.push('/settings/field-days/${day.id}'),
        ),
        if (error != null)
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 12),
            child: Text(
              error == fieldDayExistsCode ? s.row_sync_exists : s.row_sync_error,
              style: sb.text.caption.copyWith(color: sb.colors.danger),
            ),
          ),
      ],
    );
  }
}
