import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const _today = '2026-06-15';
const _passengerDay = '2026-06-14';

Future<List<dynamic>> _serverDays(WidgetTester tester, QaApi api) async {
  final page = await api.get(tester, '/api/v1/field-days?mine=true') as Map<String, dynamic>;
  return page['items'] as List<dynamic>;
}

Map<String, dynamic>? _dayOn(List<dynamic> days, String day) {
  for (final d in days) {
    if ((d as Map<String, dynamic>)['day'] == day) return d;
  }
  return null;
}

Future<void> _openSettings(WidgetTester tester) async {
  if (byQa('settings.field_days').evaluate().isNotEmpty) return;
  await tapQa(tester, 'shell.nav.settings');
  await waitFor(tester, byQa('settings.field_days'));
}

Future<void> _openFieldDays(WidgetTester tester) async {
  await _openSettings(tester);
  await tapQa(tester, 'settings.field_days');
  await waitFor(tester, byQa('fieldday.list.screen'));
}

Future<void> _openTrash(WidgetTester tester) async {
  await _openSettings(tester);
  await tapQa(tester, 'settings.trash');
  await waitFor(tester, byQa('trash.screen'));
}

void main() {
  initBinding();

  testWidgets('P68 Journées de terrain', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final alice = QaApi();
    await alice.login(tester, 'obs_alice');

    await qaStep(tester, 'P68.01', 'Commune de départ : Toul', () async {
      await tapQa(tester, 'shell.nav.settings');
      await expectTextIn(tester, 'settings.home_commune', contains('Aucune'));
      await tapQa(tester, 'settings.home_commune');
      await waitFor(tester, byQa('fieldday.commune.screen'));
      await enterQa(tester, 'fieldday.commune.input', 'Toul');
      await waitFor(tester, byQa('fieldday.commune.option.54528'));
      await tapQa(tester, 'fieldday.commune.option.54528');
      await waitFor(tester, byQa('settings.home_commune'));
      await expectTextIn(tester, 'settings.home_commune', contains('Toul'));
      final me = await alice.get(tester, '/api/v1/me') as Map<String, dynamic>;
      expect((me['home_commune'] as Map)['insee'], '54528');
    });

    late String estimateKm;
    await qaStep(tester, 'P68.02', 'Saisie du jour : la carte propose la journée', () async {
      await tapQa(tester, 'shell.nav.map');
      await quickCapture(tester);
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      await waitToastGone(tester);
      await tapQa(tester, 'shell.nav.map');
      await waitFor(tester, byQa('fieldday.card'));
      await expectTextIn(
        tester,
        'fieldday.card',
        matches(RegExp(r'Journée de terrain du 15/06 : \d+ saisies? · estimation \d+ km')),
      );
      await waitFor(tester, byQa('fieldday.card.open'));
      await waitFor(tester, byQa('fieldday.card.dismiss'));
    });

    await qaStep(tester, 'P68.03', 'Renseigner : utiliser l\'estimation puis corriger', () async {
      await tapQa(tester, 'fieldday.card.open');
      await waitFor(tester, byQa('fieldday.form.screen'));
      await expectTextIn(
        tester,
        'fieldday.form.estimate',
        matches(RegExp(r'^Estimation : \d+ km — Corrigez avec votre compteur$')),
      );
      estimateKm = RegExp(r'\d+').firstMatch(textIn(tester, 'fieldday.form.estimate').substring(13))!.group(0)!;
      await tapQa(tester, 'fieldday.form.use_estimate');
      expect(fieldValue(tester, 'fieldday.form.km'), estimateKm);
      await enterQa(tester, 'fieldday.form.km', '52');
      await enterQa(tester, 'fieldday.form.duration', '4,5');
      await enterQa(tester, 'fieldday.form.notes', 'Prospection busards plaine');
      await tapQa(tester, 'fieldday.form.save');
      await waitGone(tester, byQa('fieldday.form.screen'));
      await expectAbsent(tester, 'fieldday.card');
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      final day = _dayOn(await _serverDays(tester, alice), _today)!;
      expect(day['km'], 52);
      expect(day['duration_min'], 270);
      expect(day['mode'], 'car');
      expect(day['counted_km'], 52);
      expect(day['notes'], 'Prospection busards plaine');
    });

    await qaStep(tester, 'P68.04', 'Mes journées : ligne et totaux de saison', () async {
      await _openFieldDays(tester);
      await waitFor(tester, byQa('fieldday.row.$_today'));
      await expectTextIn(tester, 'fieldday.row.$_today', contains('52 km'));
      await expectTextIn(tester, 'fieldday.row.$_today', contains('4,5 h'));
      await expectTextIn(tester, 'fieldday.season.2026', equals('2026 : 1 journée · 52 km · 4,5 h'));
      await expectTextIn(tester, 'fieldday.status', equals('Statut : bénévole'));
    });

    await qaStep(tester, 'P68.05', 'Modifier hors ligne puis resynchroniser', () async {
      await setOnline(tester, false);
      await tapQa(tester, 'fieldday.row.$_today');
      await waitFor(tester, byQa('fieldday.form.screen'));
      await enterQa(tester, 'fieldday.form.km', '60');
      await tapQa(tester, 'fieldday.form.save');
      await waitGone(tester, byQa('fieldday.form.screen'));
      await expectTextIn(tester, 'fieldday.season.2026', contains('60 km'));
      await expectPending(tester, 1);
      await setOnline(tester, true);
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      expect(_dayOn(await _serverDays(tester, alice), _today)!['km'], 60);
    });

    await qaStep(tester, 'P68.06', 'Date déjà prise : erreur', () async {
      await tapQa(tester, 'fieldday.add');
      await waitFor(tester, byQa('fieldday.form.screen'));
      await expectTextIn(
        tester,
        'fieldday.form.error',
        equals('Vous avez déjà une journée le 15/06/2026.'),
      );
      await goBack(tester);
      await waitFor(tester, byQa('fieldday.list.screen'));
    });

    await qaStep(tester, 'P68.07', 'Covoiturage (passager) : km non comptés', () async {
      await tapQa(tester, 'fieldday.add');
      await waitFor(tester, byQa('fieldday.form.screen'));
      await pickDate(tester, 'fieldday.form.day', '14/06/2026');
      await tapQa(tester, 'fieldday.form.mode.option.carpool_passenger');
      await waitFor(tester, byQa('fieldday.form.passenger_help'));
      await expectTextIn(
        tester,
        'fieldday.form.passenger_help',
        contains('Les kilomètres d\'un passager ne comptent pas'),
      );
      await enterQa(tester, 'fieldday.form.km', '30');
      await tapQa(tester, 'fieldday.form.save');
      await waitGone(tester, byQa('fieldday.form.screen'));
      await waitFor(tester, byQa('fieldday.row.$_passengerDay'));
      await expectTextIn(tester, 'fieldday.season.2026', equals('2026 : 2 journées · 60 km · 4,5 h'));
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      expect(_dayOn(await _serverDays(tester, alice), _passengerDay)!['counted_km'], 0);
    });

    late String deletedId;
    await qaStep(tester, 'P68.08', 'Supprimer : corbeille puis restauration', () async {
      await tapQa(tester, 'fieldday.row.$_passengerDay');
      await waitFor(tester, byQa('fieldday.form.screen'));
      await tapQa(tester, 'fieldday.form.delete');
      await tapQa(tester, 'fieldday.form.delete.confirm');
      await waitGone(tester, byQa('fieldday.row.$_passengerDay'));
      await expectTextIn(tester, 'fieldday.season.2026', equals('2026 : 1 journée · 60 km · 4,5 h'));
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      await waitToastGone(tester);
      final trash = await alice.get(tester, '/api/v1/me/trash') as Map<String, dynamic>;
      deletedId = (trash['items'] as List).firstWhere((i) => i['type'] == 'field_day')['id'] as String;
      await goBack(tester);
      await _openTrash(tester);
      await waitFor(tester, byQa('trash.item.$deletedId'));
      await tapQa(tester, 'trash.item.$deletedId.restore');
      await waitGone(tester, byQa('trash.item.$deletedId'));
      await goBack(tester);
      await _openFieldDays(tester);
      await waitFor(tester, byQa('fieldday.row.$_passengerDay'));
      await expectTextIn(tester, 'fieldday.season.2026', equals('2026 : 2 journées · 60 km · 4,5 h'));
    });

    await qaStep(tester, 'P68.09', 'Sans commune de départ : estimation partielle', () async {
      await goBack(tester);
      await _openSettings(tester);
      await tapQa(tester, 'settings.home_commune');
      await waitFor(tester, byQa('fieldday.commune.screen'));
      await tapQa(tester, 'fieldday.commune.clear');
      await waitFor(tester, byQa('settings.home_commune'));
      await expectTextIn(tester, 'settings.home_commune', contains('Aucune'));
      final me = await alice.get(tester, '/api/v1/me') as Map<String, dynamic>;
      expect(me['home_commune'], isNull);
      await tapQa(tester, 'settings.field_days');
      await waitFor(tester, byQa('fieldday.list.screen'));
      await tapQa(tester, 'fieldday.row.$_today');
      await waitFor(tester, byQa('fieldday.form.screen'));
      await expectTextIn(
        tester,
        'fieldday.form.estimate',
        contains('estimation partielle (sans trajet aller-retour)'),
      );
      await goBack(tester);
    });

    await qaStep(tester, 'P68.10', 'Nouveau jour : la carte revient et se masque', () async {
      fixedClock(tester).advance(const Duration(days: 1));
      await tapQa(tester, 'shell.nav.map');
      await quickCapture(tester);
      await waitToastGone(tester);
      await tapQa(tester, 'shell.nav.map');
      await waitFor(tester, byQa('fieldday.card'));
      await expectTextIn(tester, 'fieldday.card', contains('Journée de terrain du 16/06'));
      await tapQa(tester, 'fieldday.card.dismiss');
      await waitGone(tester, byQa('fieldday.card'));
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'shell.nav.map');
      await expectAbsent(tester, 'fieldday.card');
    });
    qaFinish();
  });
}
