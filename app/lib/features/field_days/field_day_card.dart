import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'field_days_keys.dart';
import 'field_days_providers.dart';

String fieldDayCardText(FieldDayCardState card) {
  final c = t.fieldDays.card;
  final date = '${card.day.substring(8, 10)}/${card.day.substring(5, 7)}';
  final one = card.entries == 1;
  final e = card.estimate;
  if (e == null) {
    return one
        ? c.summary_none_one(date: date, count: card.entries)
        : c.summary_none_other(date: date, count: card.entries);
  }
  if (e.partial) {
    return one
        ? c.summary_partial_one(date: date, count: card.entries, km: e.km)
        : c.summary_partial_other(date: date, count: card.entries, km: e.km);
  }
  return one
      ? c.summary_one(date: date, count: card.entries, km: e.km)
      : c.summary_other(date: date, count: card.entries, km: e.km);
}

class FieldDayCard extends ConsumerWidget {
  const FieldDayCard({super.key, required this.day});

  final String day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = ref.watch(fieldDayCardProvider(day));
    if (card == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FieldDayCardView(
        card: card,
        onOpen: () => context.push('/settings/field-days/new?day=${card.day}'),
        onDismiss: () => dismissFieldDayCard(ref, card.day),
      ),
    );
  }
}

class FieldDayCardView extends StatelessWidget {
  const FieldDayCardView({
    super.key,
    required this.card,
    required this.onOpen,
    required this.onDismiss,
  });

  final FieldDayCardState card;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return QaId(
      FieldDaysKeys.card,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(SbRadius.m),
          border: Border.all(
            color: sb.isSun ? c.lineStrong : c.line,
            width: sb.borderWidth,
          ),
          boxShadow: sb.floatShadow,
        ),
        child: Row(
          children: [
            Icon(Icons.directions_car_outlined, size: 20, color: c.inkMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                fieldDayCardText(card),
                style: sb.text.bodySmall,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SbButton(
              qaKey: FieldDaysKeys.cardOpen,
              label: t.fieldDays.card.open,
              kind: SbButtonKind.text,
              onPressed: onOpen,
            ),
            sbQa(
              FieldDaysKeys.cardDismiss,
              SbPressable(
                onTap: onDismiss,
                radius: 20,
                semanticLabel: t.fieldDays.card.dismiss,
                excludeChildSemantics: true,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.close_rounded, size: 18, color: c.inkMuted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
