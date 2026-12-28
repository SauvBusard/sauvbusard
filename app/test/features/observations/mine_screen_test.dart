import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/observations/observations_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'obs_test_support.dart';

Future<FeatureApp> _open(WidgetTester tester, AppDatabase db) async {
  tester.view.physicalSize = const Size(420, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = FeatureApp(db, (options) async {
    return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
  });
  await app.open(tester, '/mine');
  return app;
}

Future<void> _chip(WidgetTester tester, String code) async {
  final chip = qa(ObservationsKeys.mineFilter(code));
  await tester.ensureVisible(chip);
  await tester.pump();
  await tester.tap(chip);
  await settle(tester);
}

Future<void> _seed(AppDatabase db) async {
  final now = DateTime.utc(2026, 6, 15, 8);
  await db.observationsDao.saveLocal(
    observationRow('A', count: 3, breeding: 5, at: DateTime.utc(2026, 6, 15, 8)),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow(
      'B',
      species: 'unknown',
      sex: 'unknown',
      at: DateTime.utc(2026, 6, 15, 7, 12),
      error: 'photo trop lourde',
    ),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow('C', species: 'cyaneus', sex: 'female', at: DateTime.utc(2026, 6, 14, 9)),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow('D', species: 'aeruginosus', at: DateTime.utc(2025, 6, 10, 9)),
    now: now,
  );
  for (final id in ['C', 'D']) {
    await db.outboxDao.remove(OutboxEntity.observation, id);
  }
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('empty state invites to observe', (tester) async {
    await _open(tester, db);
    expect(qa(ObservationsKeys.mineEmpty), findsOneWidget);
    expect(find.text("Aucune saisie pour l'instant"), findsOneWidget);
    expect(find.text('Observer'), findsWidgets);
    expect(qa(ObservationsKeys.mineEmptyAction), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('lists entries grouped by day with their sync state', (tester) async {
    await _seed(db);
    await _open(tester, db);
    expect(find.text("AUJOURD'HUI"), findsOneWidget);
    expect(find.text('HIER'), findsOneWidget);
    expect(find.text('10 JUIN'), findsOneWidget);
    expect(find.text('Busard cendré · Mâle · 3'), findsOneWidget);
    expect(find.text('Erreur, toucher pour corriger'), findsOneWidget);
    expect(find.textContaining('Passage de proie · indice 5'), findsOneWidget);
    expect(qa(ObservationsKeys.mineItem('A')), findsOneWidget);
    expect(
      tester
          .widget<Tooltip>(
            find.descendant(
              of: qa(ObservationsKeys.mineItemSync('A')),
              matching: find.byType(Tooltip),
            ),
          )
          .message,
      "En attente d'envoi",
    );
    expect(
      tester
          .widget<Tooltip>(
            find.descendant(
              of: qa(ObservationsKeys.mineItemSync('C')),
              matching: find.byType(Tooltip),
            ),
          )
          .message,
      'Envoyée',
    );
    await disposeApp(tester);
  });

  testWidgets('filters narrow the list and the empty filter offers to reset', (
    tester,
  ) async {
    await _seed(db);
    await _open(tester, db);
    expect(find.text('À envoyer 1'), findsOneWidget);

    await _chip(tester, 'pending');
    await settle(tester);
    expect(qa(ObservationsKeys.mineItem('A')), findsOneWidget);
    expect(qa(ObservationsKeys.mineItem('C')), findsNothing);

    await _chip(tester, 'error');
    await settle(tester);
    expect(qa(ObservationsKeys.mineItem('B')), findsOneWidget);
    expect(qa(ObservationsKeys.mineItem('A')), findsNothing);

    await _chip(tester, 'season');
    await settle(tester);
    expect(qa(ObservationsKeys.mineItem('C')), findsOneWidget);
    expect(qa(ObservationsKeys.mineItem('D')), findsNothing);

    await _chip(tester, 'all');
    await settle(tester);
    expect(qa(ObservationsKeys.mineItem('D')), findsOneWidget);

    await db.outboxDao.remove(OutboxEntity.observation, 'A');
    await db.outboxDao.remove(OutboxEntity.observation, 'B');
    await _chip(tester, 'pending');
    await settle(tester);
    expect(find.text('Aucune saisie ne correspond'), findsOneWidget);
    await tester.tap(find.text('Tout afficher'));
    await settle(tester);
    expect(qa(ObservationsKeys.mineItem('D')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('swipe to delete trashes the entry and the toast undoes it', (
    tester,
  ) async {
    await _seed(db);
    await _open(tester, db);

    await tester.drag(qa(ObservationsKeys.mineItem('C')), const Offset(-500, 0));
    await settle(tester);
    expect(qa(ObservationsKeys.mineItem('C')), findsNothing);
    expect((await db.observationsDao.byId('C'))!.deletedAt, isNotNull);
    expect(find.text('Observation mise à la corbeille'), findsOneWidget);

    await tester.tap(find.text('Annuler'));
    await settle(tester);
    expect((await db.observationsDao.byId('C'))!.deletedAt, isNull);
    expect(qa(ObservationsKeys.mineItem('C')), findsOneWidget);
    await disposeApp(tester);
  });
}
