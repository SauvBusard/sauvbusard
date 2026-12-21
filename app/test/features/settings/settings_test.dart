import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/file_sharer.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

const _admin = Me(
  id: '018f0000-0000-7000-8000-0000000000ad',
  email: 'dan@example.test',
  pseudonym: 'admin_dan',
  displayName: null,
  role: 'admin',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('admin entry only shows for administrators', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(db, (options) async => (status: 200, body: {}));
    await app.open(tester, '/settings');
    expect(qa(SettingsKeys.audit), findsNothing);
    expect(qa(SettingsKeys.exportData), findsOneWidget);
    expect(qa(SettingsKeys.deleteAccount), findsOneWidget);
    expect(qa(SettingsKeys.publicProfile), findsOneWidget);
    await disposeApp(tester);

    final adminApp = FeatureApp(
      db,
      (options) async => (status: 200, body: {}),
      session: const SessionSignedIn(_admin),
    );
    await adminApp.open(tester, '/settings');
    expect(qa(SettingsKeys.audit), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('personal data export is shared as a JSON file', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: {
          'user': {'email': 'alice@example.test'},
          'observations': <Object?>[],
        },
      );
    });
    await app.open(tester, '/settings');

    await tester.tap(qa(SettingsKeys.exportData));
    await settle(tester);

    final sharer = app.container(tester).read(fileSharerProvider) as FakeFileSharer;
    expect(sharer.shared, ['sauvbusard-export.json']);
    expect(qa('share.done'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('account deletion reports a wrong password then signs out', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(db, (options) async {
      if (options.method == 'DELETE' && options.uri.path.endsWith('/me')) {
        final data = options.data as Map;
        expect(data['observations'], 'delete');
        if (data['password'] != 'Busard-QA-2026!') {
          return (
            status: 401,
            body: {
              'type': 'about:blank',
              'title': 'x',
              'status': 401,
              'code': 'invalid_credentials',
            },
          );
        }
        return (status: 204, body: null);
      }
      return (status: 200, body: {});
    });
    await app.open(tester, '/settings/delete');

    expect(qa(SettingsKeys.deleteScreen), findsOneWidget);
    await tester.tap(qa(SettingsKeys.deleteModeDelete));
    await tester.pump();
    await tester.enterText(qa(SettingsKeys.deletePassword), 'wrong');
    await tester.pump();
    await tester.tap(qa(SettingsKeys.deleteConfirm));
    await settle(tester);
    expect(find.text('Mot de passe incorrect'), findsOneWidget);

    await tester.enterText(qa(SettingsKeys.deletePassword), 'Busard-QA-2026!');
    await tester.pump();
    await tester.tap(qa(SettingsKeys.deleteConfirm));
    await settle(tester);
    expect(qa('auth.login.screen'), findsOneWidget);
    expect(qa('auth.account_deleted'), findsOneWidget);
    await disposeApp(tester);
  });
}
