import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';
import 'package:sauvbusard/features/settings/trash/trash_keys.dart';

import '../../../support/feature_app.dart';
import '../../../support/test_app.dart';
import '../settings_support.dart' show tallScreen, tapQa;
import 'trash_support.dart';

void main() {
  late AppDatabase db;
  late TrashServer server;

  setUp(() {
    db = memoryDatabase();
    server = TrashServer();
  });
  tearDown(() => db.close());

  FeatureApp app() => FeatureApp(db, server.handle);

  testWidgets('Moi opens the trash and lists the items with the days left', (
    tester,
  ) async {
    await tallScreen(tester);
    final feature = app();
    await feature.open(tester, '/settings');

    await tapQa(tester, SettingsKeys.trash);

    expect(qa(TrashKeys.screen), findsOneWidget);
    for (final id in [obsId, nestId, photoId, videoId]) {
      expect(qa(TrashKeys.item(id)), findsOneWidget, reason: id);
      expect(qa(TrashKeys.restore(id)), findsOneWidget, reason: id);
      expect(qa(TrashKeys.menu(id)), findsOneWidget, reason: id);
    }
    expect(find.text('Busard cendré, 14/06/2026'), findsOneWidget);
    expect(find.text('Observation'), findsOneWidget);
    expect(find.text('Effacement définitif dans 87 jours'), findsOneWidget);
    expect(find.text('Effacement définitif dans 50 jours'), findsOneWidget);
    expect(find.text('Effacement définitif dans 10 jours'), findsOneWidget);
    expect(find.text('Effacement définitif dans 2 jours'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets(
    'restore calls the API, removes the row and asks the sync to refresh',
    (tester) async {
      await tallScreen(tester);
      final feature = app();
      await feature.open(tester, '/settings/trash');

      await tapQa(tester, TrashKeys.restore(obsId));

      expect(server.log, contains('POST /trash/observation/$obsId/restore'));
      expect(server.log, contains('GET /sync/pull'));
      expect(qa(TrashKeys.item(obsId)), findsNothing);
      expect(find.text('Élément restauré'), findsOneWidget);
      await disposeApp(tester);
    },
  );

  testWidgets('restoring a child of a trashed parent explains what to do', (
    tester,
  ) async {
    await tallScreen(tester);
    server.restoreRefusal = 'validation';
    final feature = app();
    await feature.open(tester, '/settings/trash');

    await tapQa(tester, TrashKeys.restore(photoId));

    expect(
      find.text("Restaurez d'abord l'élément qui le contient"),
      findsOneWidget,
    );
    expect(qa(TrashKeys.item(photoId)), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('purge asks for confirmation and erases only after it', (
    tester,
  ) async {
    await tallScreen(tester);
    final feature = app();
    await feature.open(tester, '/settings/trash');

    await tapQa(tester, TrashKeys.menu(photoId));
    await tapQa(tester, TrashKeys.purge(photoId));
    await tapQa(tester, TrashKeys.purgeCancel);

    expect(server.log.where((l) => l.startsWith('DELETE')), isEmpty);

    await tapQa(tester, TrashKeys.menu(photoId));
    await tapQa(tester, TrashKeys.purge(photoId));
    await tapQa(tester, TrashKeys.purgeConfirm);

    expect(server.log, contains('DELETE /trash/photo/$photoId'));
    expect(qa(TrashKeys.item(photoId)), findsNothing);
    expect(qa(TrashKeys.item(obsId)), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets(
    'emptying the trash needs a confirmation and shows the empty state',
    (tester) async {
      await tallScreen(tester);
      final feature = app();
      await feature.open(tester, '/settings/trash');

      await tapQa(tester, TrashKeys.empty);
      await tapQa(tester, TrashKeys.emptyCancel);
      expect(server.log, isNot(contains('DELETE /me/trash')));

      await tapQa(tester, TrashKeys.empty);
      await tapQa(tester, TrashKeys.emptyConfirm);

      expect(server.log, contains('DELETE /me/trash'));
      expect(qa(TrashKeys.emptyState), findsOneWidget);
      expect(find.text('La corbeille est vide'), findsOneWidget);
      expect(qa(TrashKeys.empty), findsNothing);
      await disposeApp(tester);
    },
  );

  testWidgets('an empty trash shows the empty state', (tester) async {
    await tallScreen(tester);
    server.items.clear();
    final feature = app();
    await feature.open(tester, '/settings/trash');

    expect(qa(TrashKeys.emptyState), findsOneWidget);
    expect(
      find.text('Les éléments supprimés y restent 90 jours.'),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('offline shows the online-only state', (tester) async {
    await tallScreen(tester);
    server.offline = true;
    final feature = app();
    await feature.open(tester, '/settings/trash');

    expect(qa(TrashKeys.offline), findsOneWidget);
    expect(find.text('Corbeille disponible en ligne'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a server error offers a retry that reloads the list', (
    tester,
  ) async {
    await tallScreen(tester);
    server.failList = true;
    final feature = app();
    await feature.open(tester, '/settings/trash');

    expect(qa(TrashKeys.error), findsOneWidget);

    server.failList = false;
    await tapQa(tester, TrashKeys.errorRetry);

    expect(qa(TrashKeys.error), findsNothing);
    expect(qa(TrashKeys.item(obsId)), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('more pages are loaded on demand', (tester) async {
    await tallScreen(tester, height: 2400);
    server.pageSize = 2;
    final feature = app();
    await feature.open(tester, '/settings/trash');

    expect(qa(TrashKeys.item(videoId)), findsNothing);

    await tapQa(tester, TrashKeys.more);

    expect(qa(TrashKeys.item(videoId)), findsOneWidget);
    expect(qa(TrashKeys.more), findsNothing);
    await disposeApp(tester);
  });
}
