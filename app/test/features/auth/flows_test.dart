import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('pending screen: refresh keeps waiting, then welcome, then the map', (tester) async {
    await bigSurface(tester);
    var status = 'pending';
    final a = FeatureApp(
      db,
      routes({'GET /me': (_) => ok(userJson(status: status))}),
      session: SessionSignedIn(userFrom(status: 'pending')),
    );
    await a.open(tester, '/pending');
    expect(qa(AuthKeys.pendingStatus), findsOneWidget);
    expect(find.textContaining('attend la validation'), findsOneWidget);
    expect(find.textContaining('saisir une observation'), findsNothing);
    final atOpen = a.requestsTo('/me', method: 'GET').length;
    expect(atOpen, greaterThanOrEqualTo(1));
    await press(tester, AuthKeys.pendingRefresh);
    expect(a.requestsTo('/me', method: 'GET').length, atOpen + 1);
    expect(find.text('Votre compte n\'est pas encore validé'), findsOneWidget);
    status = 'active';
    await press(tester, AuthKeys.pendingRefresh);
    expect(qa(AuthKeys.pendingWelcome), findsOneWidget);
    expect(find.text('Bienvenue ! Votre compte est validé'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
    await settle(tester);
    expect(qa(AuthKeys.pendingWelcome), findsNothing);
    expect(qa(AuthKeys.pendingStatus), findsNothing);
    final session = a.container(tester).read(sessionProvider) as SessionSignedIn;
    expect(session.user.status, AccountStatus.active);
    await disposeApp(tester);
  });

  testWidgets('settings opened during the welcome stays open', (tester) async {
    await bigSurface(tester);
    var status = 'pending';
    final a = FeatureApp(
      db,
      routes({'GET /me': (_) => ok(userJson(status: status))}),
      session: SessionSignedIn(userFrom(status: 'pending')),
    );
    await a.open(tester, '/pending');
    status = 'active';
    await tester.tap(qa(AuthKeys.pendingRefresh));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(qa(AuthKeys.pendingWelcome), findsOneWidget);
    await tester.tap(qa(ShellKeys.navSettings));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(qa(SettingsKeys.about), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    await settle(tester);
    expect(qa(SettingsKeys.about), findsOneWidget);
    a.container(tester).read(routerProvider).pop();
    await settle(tester);
    await settle(tester);
    expect(qa(AuthKeys.pendingWelcome), findsNothing);
    expect(qa(ShellKeys.navMap), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('pending screen never polls on its own', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({'GET /me': (_) => ok(userJson(status: 'pending'))}),
      session: SessionSignedIn(userFrom(status: 'pending')),
    );
    await a.open(tester, '/pending');
    final before = a.requestsTo('/me', method: 'GET').length;
    await tester.pump(const Duration(minutes: 5));
    expect(a.requestsTo('/me', method: 'GET').length, before);
    await disposeApp(tester);
  });

  testWidgets('pending account has no bottom bar and no capture entry', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({'GET /me': (_) => ok(userJson(status: 'pending'))}),
      session: SessionSignedIn(userFrom(status: 'pending')),
    );
    await a.open(tester, '/pending');
    expect(qa(AuthKeys.pendingStatus), findsOneWidget);
    expect(qa(CaptureKeys.fab), findsNothing);
    expect(qa('shell.nav.mine'), findsNothing);
    expect(qa('shell.nav.map'), findsNothing);
    expect(qa('shell.nav.settings'), findsOneWidget);
    for (final path in ['/capture', '/mine', '/map', '/nests', '/stats']) {
      GoRouter.of(tester.element(qa(AuthKeys.pendingStatus))).go(path);
      await tester.pumpAndSettle();
      expect(qa(AuthKeys.pendingStatus), findsOneWidget, reason: path);
    }
    await disposeApp(tester);
  });

  testWidgets('rejected account: login shows the reason and the blocked screen', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({
        'POST /auth/login': (_) =>
            problem(403, 'account_rejected', detail: 'Compte de test refusé'),
      }),
      session: const SessionSignedOut(),
    );
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_refuse');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(qa(AuthKeys.blockedScreen), findsOneWidget);
    expect(find.text('Demande refusée : Compte de test refusé'), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await press(tester, AuthKeys.blockedLogout);
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('rejected account: the login screen leaving shows no second error', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({
        'POST /auth/login': (_) =>
            problem(403, 'account_rejected', detail: 'Compte de test refusé'),
      }),
      session: const SessionSignedOut(),
    );
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_refuse');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await tester.ensureVisible(qa(AuthKeys.loginSubmit));
    await tester.pump();
    await tester.tap(qa(AuthKeys.loginSubmit));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 25));
      expect(qa(AuthKeys.error).evaluate().length, lessThanOrEqualTo(1), reason: 'image $i');
    }
    expect(qa(AuthKeys.blockedScreen), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('suspended account has its own wording', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({
        'POST /auth/login': (_) => problem(403, 'account_suspended'),
      }),
      session: const SessionSignedOut(),
    );
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_suspendu');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(find.text('Compte suspendu'), findsWidgets);
    expect(find.textContaining('est suspendu'), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('blocked screen from a session state', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({}),
      session: const SessionBlocked(AccountStatus.rejected, reason: 'Doublon'),
    );
    await a.open(tester, '/account-blocked');
    expect(find.text('Demande refusée : Doublon'), findsOneWidget);
    expect(find.textContaining('contactez les administrateurs'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('new community rules must be accepted before anything else', (tester) async {
    await bigSurface(tester);
    var required = true;
    Map<String, dynamic>? sent;
    final a = FeatureApp(
      db,
      routes({
        'POST /me/terms': (o) {
          sent = o.data as Map<String, dynamic>;
          required = false;
          return ok({});
        },
        'GET /me': (_) => ok(userJson(termsRequired: required)),
      }),
      session: SessionSignedIn(userFrom(termsRequired: true)),
    );
    await a.open(tester, '/terms');
    expect(qa(AuthKeys.termsScreen), findsOneWidget);
    expect(qa(AuthKeys.rulesScreen), findsOneWidget);
    expect(find.textContaining('Pas de fausses données'), findsOneWidget);
    await press(tester, AuthKeys.termsAccept);
    expect(sent!['accepted_terms_version'], '2026-12-21');
    expect(qa(AuthKeys.termsScreen), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('terms screen can log out', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({'POST /auth/logout': (_) => ok({})}),
      session: SessionSignedIn(userFrom(termsRequired: true)),
    );
    await a.open(tester, '/terms');
    await press(tester, AuthKeys.termsLogout);
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('privacy consent screen still accepts and reads the policy', (tester) async {
    await bigSurface(tester);
    var required = true;
    final a = FeatureApp(
      db,
      routes({
        'POST /me/consents': (_) {
          required = false;
          return ok({});
        },
        'GET /me': (_) => ok(userJson()..['consent_required'] = required),
      }),
      session: SessionSignedIn(userFrom(consentRequired: true)),
    );
    await a.open(tester, '/consent');
    expect(qa(AuthKeys.consentScreen), findsOneWidget);
    await press(tester, AuthKeys.consentReadPolicy);
    expect(qa(AuthKeys.privacyScreen), findsOneWidget);
    expect(find.text('Association fictive'), findsOneWidget);
    expect(find.text('privacy@example.test'), findsOneWidget);
    await tester.tap(qa(AuthKeys.back));
    await settle(tester);
    await press(tester, AuthKeys.consentAccept);
    expect(qa(AuthKeys.consentScreen), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('scheduled deletion shows the date and can be cancelled', (tester) async {
    await bigSurface(tester);
    final due = DateTime.utc(2026, 7, 13, 8);
    final a = FeatureApp(
      db,
      routes({
        'POST /me/deletion/cancel': (_) => ok(userJson()),
        'GET /me': (_) => ok(userJson()),
      }),
      session: SessionSignedIn(userFrom(deletionDueAt: due)),
    );
    await a.open(tester, '/deletion');
    expect(qa(AuthKeys.deletionScreen), findsOneWidget);
    expect(find.text('Votre compte sera supprimé le 13 juillet 2026'), findsOneWidget);
    expect(find.text('28 jours restants'), findsOneWidget);
    await press(tester, AuthKeys.deletionCancel);
    expect(qa(AuthKeys.deletionScreen), findsNothing);
    final session = a.container(tester).read(sessionProvider) as SessionSignedIn;
    expect(session.user.deletionPending, isFalse);
    await disposeApp(tester);
  });

  testWidgets('erase now asks for confirmation then the password', (tester) async {
    await bigSurface(tester);
    Map<String, dynamic>? sent;
    final a = FeatureApp(
      db,
      routes({
        'POST /me/deletion/confirm': (o) {
          sent = o.data as Map<String, dynamic>;
          return ok({});
        },
      }),
      session: SessionSignedIn(
        userFrom(deletionDueAt: DateTime(2026, 7, 13), totp: true),
      ),
    );
    await a.open(tester, '/deletion');
    await press(tester, AuthKeys.deletionNow);
    await tester.tap(find.text('Effacer'));
    await settle(tester);
    expect(qa(AuthKeys.deletionPassword), findsOneWidget);
    expect(qa(AuthKeys.deletionCode), findsOneWidget);
    await press(tester, AuthKeys.deletionNowConfirm);
    expect(find.text('Saisissez votre mot de passe'), findsOneWidget);
    expect(a.requestsTo('/me/deletion/confirm'), isEmpty);
    await type(tester, AuthKeys.deletionPassword, 'Busard-QA-2026!');
    await type(tester, AuthKeys.deletionCode, '123456');
    await press(tester, AuthKeys.deletionNowConfirm);
    expect(sent, {'password': 'Busard-QA-2026!', 'code': '123456'});
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    expect(qa(AuthKeys.accountDeleted), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('erase now: wrong password keeps the sheet open', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({'POST /me/deletion/confirm': (_) => problem(401, 'invalid_credentials')}),
      session: SessionSignedIn(userFrom(deletionDueAt: DateTime(2026, 7, 13))),
    );
    await a.open(tester, '/deletion');
    await press(tester, AuthKeys.deletionNow);
    await tester.tap(find.text('Effacer'));
    await settle(tester);
    expect(qa(AuthKeys.deletionCode), findsNothing);
    await type(tester, AuthKeys.deletionPassword, 'mauvais');
    await press(tester, AuthKeys.deletionNowConfirm);
    expect(find.text('Pseudonyme ou mot de passe incorrect'), findsOneWidget);
    expect(qa(AuthKeys.deletionPassword), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('deletion screen can log out', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({'POST /auth/logout': (_) => ok({})}),
      session: SessionSignedIn(userFrom(deletionDueAt: DateTime(2026, 7, 13))),
    );
    await a.open(tester, '/deletion');
    await press(tester, AuthKeys.deletionLogout);
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    await disposeApp(tester);
  });
}
