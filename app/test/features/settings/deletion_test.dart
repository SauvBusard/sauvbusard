import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'settings_support.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;

  setUp(() {
    db = memoryDatabase();
    server = FakeServer();
  });
  tearDown(() => db.close());

  Map<dynamic, dynamic> deleteBody(FeatureApp app) =>
      app.requestsTo('/me', method: 'DELETE').last.data as Map;

  testWidgets('the grace period flow confirms then schedules the deletion', (tester) async {
    await tallScreen(tester, height: 2200);
    final app = FeatureApp(db, handlerOf(server));
    await app.open(tester, '/settings/delete');

    expect(qa(SettingsKeys.deleteScreen), findsOneWidget);
    expect(qa(SettingsKeys.deleteCode), findsNothing);
    expect(find.textContaining('dans 28 jours'), findsOneWidget);

    await tapQa(tester, SettingsKeys.deleteConfirm);
    expect(qa(SettingsKeys.deleteConfirmDialog), findsNothing);

    await type(tester, SettingsKeys.deletePassword, 'faux');
    await tapQa(tester, SettingsKeys.deleteConfirm);
    expect(qa(SettingsKeys.deleteConfirmDialog), findsOneWidget);
    expect(find.textContaining('Votre compte sera effacé le'), findsOneWidget);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogOk);
    expect(qa(SettingsKeys.deleteError), findsOneWidget);
    expect(find.text('Mot de passe incorrect'), findsOneWidget);

    await tapQa(tester, SettingsKeys.deleteModeDelete);
    await type(tester, SettingsKeys.deletePassword, server.password);
    await tapQa(tester, SettingsKeys.deleteConfirm);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogOk);

    final body = deleteBody(app);
    expect(body['observations'], 'delete');
    expect(body['immediate'], false);
    expect(body.containsKey('code'), isFalse);
    expect(qa('auth.login.screen'), findsOneWidget);
    expect(app.container(tester).read(authNoticeProvider), AuthNotice.accountDeletionScheduled);
    await disposeApp(tester);
  });

  testWidgets('cancelling the confirmation keeps the account', (tester) async {
    await tallScreen(tester, height: 2200);
    final app = FeatureApp(db, handlerOf(server));
    await app.open(tester, '/settings/delete');
    await type(tester, SettingsKeys.deletePassword, server.password);
    await tapQa(tester, SettingsKeys.deleteConfirm);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogCancel);
    expect(app.requestsTo('/me', method: 'DELETE'), isEmpty);
    expect(qa(SettingsKeys.deleteScreen), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the immediate flow erases the account at once', (tester) async {
    await tallScreen(tester, height: 2200);
    final app = FeatureApp(db, handlerOf(server));
    await app.open(tester, '/settings/delete');
    await tapQa(tester, SettingsKeys.deleteImmediate);
    await type(tester, SettingsKeys.deletePassword, server.password);
    await tapQa(tester, SettingsKeys.deleteConfirm);
    expect(find.textContaining('tout de suite et sans retour'), findsOneWidget);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogOk);

    final body = deleteBody(app);
    expect(body['immediate'], true);
    expect(body['observations'], 'anonymise');
    expect(qa('auth.login.screen'), findsOneWidget);
    expect(app.container(tester).read(authNoticeProvider), AuthNotice.accountDeleted);
    await disposeApp(tester);
  });

  testWidgets('with 2FA the code is required and checked', (tester) async {
    await tallScreen(tester, height: 2400);
    server.totp = true;
    server.user = testUser.copyWith(totpEnabled: true);
    final app = FeatureApp(db, handlerOf(server), session: server.session());
    await app.open(tester, '/settings/delete');
    expect(qa(SettingsKeys.deleteCode), findsOneWidget);

    await type(tester, SettingsKeys.deletePassword, server.password);
    await tapQa(tester, SettingsKeys.deleteConfirm);
    expect(qa(SettingsKeys.deleteConfirmDialog), findsNothing);

    await type(tester, SettingsKeys.deleteCode, '000000');
    await tapQa(tester, SettingsKeys.deleteConfirm);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogOk);
    expect(find.text('Code incorrect'), findsOneWidget);

    await type(tester, SettingsKeys.deleteCode, server.goodCode);
    await tapQa(tester, SettingsKeys.deleteConfirm);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogOk);
    expect(deleteBody(app)['code'], server.goodCode);
    expect(qa('auth.login.screen'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the last active administrator is told to name a successor', (tester) async {
    await tallScreen(tester, height: 2200);
    server.lastAdmin = true;
    final app = FeatureApp(db, handlerOf(server));
    await app.open(tester, '/settings/delete');
    await type(tester, SettingsKeys.deletePassword, server.password);
    await tapQa(tester, SettingsKeys.deleteConfirm);
    await tapQa(tester, SettingsKeys.deleteConfirmDialogOk);
    expect(find.textContaining('dernier administrateur actif'), findsOneWidget);
    expect(qa(SettingsKeys.deleteScreen), findsOneWidget);
    await disposeApp(tester);
  });
}
