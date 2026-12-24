import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/territory.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../nests/places.dart';
import '../settings/settings_page.dart';
import 'field_days_keys.dart';

class HomeCommuneScreen extends ConsumerStatefulWidget {
  const HomeCommuneScreen({super.key});

  @override
  ConsumerState<HomeCommuneScreen> createState() => _HomeCommuneScreenState();
}

class _HomeCommuneScreenState extends ConsumerState<HomeCommuneScreen> {
  final _query = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _save(Map<String, dynamic>? value, String done) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final me = await ref.read(apiClientProvider).updateMe({'home_commune': value});
      ref.read(sessionProvider.notifier).updateUser(me);
      if (!mounted) return;
      SbToast.show(context, message: done);
      leaveTo(context, '/settings');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isNetwork ? t.common.error_network : t.common.error_generic;
      });
    }
  }

  void _pick(Gazetteer gazetteer, Commune commune) {
    final centroid = gazetteer.centroidOf(commune.insee);
    if (centroid == null) return;
    _save(
      HomeCommune(
        insee: commune.insee,
        name: commune.name,
        lat: centroid.lat,
        lon: centroid.lon,
      ).toJson(),
      t.fieldDays.commune.saved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = t.fieldDays.commune;
    final sb = context.sb;
    final home = ref.watch(currentUserProvider.select((u) => u?.homeCommune));
    final gazetteer = ref.watch(gazetteerProvider).value;
    final query = _query.text;
    final results = gazetteer == null ? const <Commune>[] : gazetteer.search(
            query,
            departements: ref.watch(territoryProvider).codes.toSet(),
          );
    return QaId(
      FieldDaysKeys.communeScreen,
      child: SettingsPage(
        title: s.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QaId(
              FieldDaysKeys.communeCurrent,
              child: Text(
                home == null ? s.none : s.current(name: home.name),
                style: sb.text.titleSmall,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              s.help,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
            const SizedBox(height: 16),
            SbTextField(
              qaKey: FieldDaysKeys.communeInput,
              controller: _query,
              label: s.search,
              hint: s.search_hint,
              textInputAction: TextInputAction.search,
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              onChanged: (_) => setState(() {}),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!, qaKey: FieldDaysKeys.communeError),
            ],
            const SizedBox(height: 12),
            if (results.isNotEmpty)
              SettingsGroup(
                children: [
                  for (final c in results)
                    SbListRow(
                      qaKey: FieldDaysKeys.communeOption(c.insee),
                      leading: const Icon(Icons.place_outlined),
                      title: c.label,
                      subtitle: c.departementName,
                      enabled: !_busy,
                      onTap: () => _pick(gazetteer!, c),
                    ),
                ],
              )
            else if (query.trim().length >= 2 && gazetteer != null)
              Text(
                s.no_result,
                style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
              ),
            if (home != null) ...[
              const SizedBox(height: 8),
              SbButton(
                qaKey: FieldDaysKeys.communeClear,
                label: s.clear,
                kind: SbButtonKind.outline,
                expanded: true,
                loading: _busy,
                leading: const Icon(Icons.close_rounded),
                onPressed: () => _save(null, s.cleared),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
