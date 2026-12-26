import 'package:dio/dio.dart' show RequestOptions;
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

  FeatureApp app(Map<String, RouteFn> table) =>
      FeatureApp(db, routes(table), session: const SessionSignedOut());

  EditableText editable(WidgetTester tester, String key) =>
      tester.widget<EditableText>(field(key));

  void expectInGroup(String key) => expect(
    find.ancestor(of: qa(key), matching: find.byType(AutofillGroup)),
    findsWidgets,
    reason: key,
  );

  int finished(WidgetTester tester) => tester.testTextInput.log
      .where((c) => c.method == 'TextInput.finishAutofillContext' && c.arguments == true)
      .length;

  Reply mfaChallenge(RequestOptions _) =>
      ok({'mfa_required': true, 'mfa_token': 'mfa-token-xyz', 'expires_in': 300});

  testWidgets('login fields carry username and password hints in one group', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/login': (_) => problem(401, 'invalid_credentials')});
    await a.open(tester, '/login');
    expect(editable(tester, AuthKeys.loginEmail).autofillHints, [AutofillHints.username]);
    expect(editable(tester, AuthKeys.loginPassword).autofillHints, [AutofillHints.password]);
    expectInGroup(AuthKeys.loginEmail);
    expectInGroup(AuthKeys.loginPassword);
    tester.testTextInput.log.clear();
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'mauvais-mdp-123');
    await press(tester, AuthKeys.loginSubmit);
    expect(finished(tester), 0);
    await disposeApp(tester);
  });

  testWidgets('accepted credentials finish the autofill context so managers offer to save', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/login': (_) => ok(tokenJson())});
    await a.open(tester, '/login');
    tester.testTextInput.log.clear();
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    expect(finished(tester), greaterThanOrEqualTo(1));
    await disposeApp(tester);
  });

  testWidgets('the TOTP step is one numeric one-time-code field that accepts a pasted spaced code and submits itself', (tester) async {
    await bigSurface(tester);
    final sent = <String>[];
    final a = app({
      'POST /auth/login': mfaChallenge,
      'POST /auth/login/mfa': (o) {
        sent.add((o.data as Map<String, dynamic>)['code'] as String);
        return ok(tokenJson(user: userJson(totp: true)));
      },
    });
    await a.open(tester, '/login');
    tester.testTextInput.log.clear();
    await type(tester, AuthKeys.loginEmail, 'obs_alice');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(finished(tester), 1);
    expect(qa(AuthKeys.mfaScreen), findsOneWidget);
    final code = editable(tester, AuthKeys.mfaCode);
    expect(code.autofillHints, [AutofillHints.oneTimeCode]);
    expect(code.keyboardType, TextInputType.number);
    expectInGroup(AuthKeys.mfaCode);
    expect(find.byType(EditableText), findsOneWidget);
    await type(tester, AuthKeys.mfaCode, '123 456');
    await settle(tester);
    expect(sent, ['123456']);
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    await disposeApp(tester);
  });

  testWidgets('registration uses new username and new password hints and finishes the context', (tester) async {
    await bigSurface(tester);
    final a = app({
      'POST /auth/register': (_) =>
          ok(tokenJson(user: userJson(status: 'pending'), codes: codes10)),
      'GET /me': (_) => ok(userJson(status: 'pending')),
    });
    await a.open(tester, '/register');
    expect(editable(tester, AuthKeys.registerPseudonym).autofillHints, [AutofillHints.newUsername]);
    expect(editable(tester, AuthKeys.registerPassword).autofillHints, [AutofillHints.newPassword]);
    expectInGroup(AuthKeys.registerPseudonym);
    expectInGroup(AuthKeys.registerPassword);
    tester.testTextInput.log.clear();
    await type(tester, AuthKeys.registerFirstName, 'Alice');
    await type(tester, AuthKeys.registerLastName, 'Fictive');
    await type(tester, AuthKeys.registerEmail, 'alice@example.test');
    await type(tester, AuthKeys.registerPseudonym, 'qa_run1');
    await type(tester, AuthKeys.registerPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    await press(tester, AuthKeys.registerSubmit);
    expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
    expect(finished(tester), greaterThanOrEqualTo(1));
    await disposeApp(tester);
  });

  testWidgets('password recovery saves the new password with the pseudonym', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/recover': (_) => ok(tokenJson())});
    await a.open(tester, '/recover');
    expect(editable(tester, AuthKeys.recoverLogin).autofillHints, [AutofillHints.username]);
    expect(editable(tester, AuthKeys.recoverPassword).autofillHints, [AutofillHints.newPassword]);
    expect(editable(tester, AuthKeys.recoverConfirm).autofillHints, [AutofillHints.newPassword]);
    expectInGroup(AuthKeys.recoverPassword);
    tester.testTextInput.log.clear();
    await type(tester, AuthKeys.recoverLogin, 'obs_alice');
    await type(tester, AuthKeys.recoverCode, 'abcd-efgh-ijkm');
    await type(tester, AuthKeys.recoverPassword, 'Nouveau-mdp-2026');
    await type(tester, AuthKeys.recoverConfirm, 'Nouveau-mdp-2026');
    await press(tester, AuthKeys.recoverSubmit);
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    expect(finished(tester), greaterThanOrEqualTo(1));
    await disposeApp(tester);
  });
}
