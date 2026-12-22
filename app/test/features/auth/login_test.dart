import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  FeatureApp app(Map<String, RouteFn> table, {SessionState? session}) =>
      FeatureApp(
        db,
        routes(table),
        session: session ?? const SessionSignedOut(),
      );

  testWidgets('empty submit shows field errors without calling the server', (
    tester,
  ) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/login');
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    await press(tester, AuthKeys.loginSubmit);
    expect(find.text('Saisissez votre pseudonyme'), findsOneWidget);
    expect(find.text('Saisissez votre mot de passe'), findsOneWidget);
    expect(a.requestsTo('/auth/login'), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('bad credentials show the message', (tester) async {
    await bigSurface(tester);
    final a = app({
      'POST /auth/login': (_) => problem(401, 'invalid_credentials'),
    });
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'mauvais-mdp-123');
    await press(tester, AuthKeys.loginSubmit);
    expect(find.text('Pseudonyme ou mot de passe incorrect'), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('good credentials sign in', (tester) async {
    await bigSurface(tester);
    Map<String, dynamic>? sentLogin;
    final a = app({
      'POST /auth/login': (o) {
        sentLogin = o.data as Map<String, dynamic>;
        return ok(tokenJson());
      },
    });
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(sentLogin?['login'], 'obs_alice');
    expect(sentLogin?['session'], 'app');
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    await disposeApp(tester);
  });

  testWidgets('mfa challenge then success', (tester) async {
    await bigSurface(tester);
    final a = app({
      'POST /auth/login': (_) =>
          ok({'mfa_required': true, 'mfa_token': 'mfa-token-xyz', 'expires_in': 300}),
      'POST /auth/login/mfa': (o) {
        final body = o.data as Map<String, dynamic>;
        if (body['code'] != '123456') return problem(401, 'mfa_invalid');
        return ok(tokenJson(user: userJson(totp: true)));
      },
    });
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(qa(AuthKeys.mfaScreen), findsOneWidget);
    await type(tester, AuthKeys.mfaCode, '111111');
    await settle(tester);
    expect(find.text('Code incorrect'), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await type(tester, AuthKeys.mfaCode, '123456');
    await settle(tester);
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    await disposeApp(tester);
  });

  testWidgets('mfa with a recovery code formats dashes', (tester) async {
    await bigSurface(tester);
    String? sent;
    final a = app({
      'POST /auth/login': (_) =>
          ok({'mfa_required': true, 'mfa_token': 'mfa-token-xyz', 'expires_in': 300}),
      'POST /auth/login/mfa': (o) {
        sent = (o.data as Map<String, dynamic>)['code'] as String;
        return ok(tokenJson(user: userJson(totp: true)));
      },
    });
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    await press(tester, AuthKeys.mfaUseRecovery);
    await type(tester, AuthKeys.mfaCode, 'ABCDEFGHIJKM');
    expect(
      tester.widget<EditableText>(field(AuthKeys.mfaCode)).controller.text,
      'abcd-efgh-ijkm',
    );
    await press(tester, AuthKeys.mfaSubmit);
    expect(sent, 'abcd-efgh-ijkm');
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    await disposeApp(tester);
  });

  testWidgets('mfa locked and expired token', (tester) async {
    await bigSurface(tester);
    var code = 'mfa_locked';
    final a = app({
      'POST /auth/login': (_) =>
          ok({'mfa_required': true, 'mfa_token': 'mfa-token-xyz', 'expires_in': 300}),
      'POST /auth/login/mfa': (_) =>
          problem(code == 'mfa_locked' ? 429 : 401, code),
    });
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    await type(tester, AuthKeys.mfaCode, '123456');
    await settle(tester);
    expect(find.text('Trop d\'essais : réessayez dans une heure'), findsOneWidget);
    code = 'token_expired';
    await type(tester, AuthKeys.mfaCode, '123457');
    await settle(tester);
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('account notices are closable', (tester) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/login');
    a
        .container(tester)
        .read(authNoticeProvider.notifier)
        .set(AuthNotice.sessionExpired);
    await settle(tester);
    expect(qa(AuthKeys.sessionExpired), findsOneWidget);
    await tester.tap(qa(AuthKeys.noticeDismiss));
    await settle(tester);
    expect(qa(AuthKeys.sessionExpired), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('forgot password and register links navigate', (tester) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/login');
    await press(tester, AuthKeys.loginForgot);
    expect(qa(AuthKeys.recoverScreen), findsOneWidget);
    await disposeApp(tester);
    await a.open(tester, '/login');
    await press(tester, AuthKeys.loginToRegister);
    expect(qa(AuthKeys.registerScreen), findsOneWidget);
    await disposeApp(tester);
  });
}
