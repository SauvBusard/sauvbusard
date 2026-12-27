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

  FeatureApp app(
    Map<String, RouteFn> table, {
    Map<String, dynamic>? reference,
  }) => FeatureApp(
    db,
    (o) => routes(table, reference: reference)(o),
    session: const SessionSignedOut(),
  );

  Future<void> fill(WidgetTester tester) async {
    await type(tester, AuthKeys.registerFirstName, 'Alice');
    await type(tester, AuthKeys.registerLastName, 'Fictive');
    await type(tester, AuthKeys.registerEmail, 'alice@example.test');
    await type(tester, AuthKeys.registerPseudonym, 'qa_run1');
    await type(tester, AuthKeys.registerPassword, 'Busard-QA-2026!');
  }

  testWidgets('both checkboxes gate the submit and explain why', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/register': (_) => ok(tokenJson())});
    await a.open(tester, '/register');
    await fill(tester);
    expect(find.text('Cochez les deux engagements pour continuer'), findsOneWidget);
    expect(enabled(AuthKeys.registerSubmit), isFalse);
    await press(tester, AuthKeys.registerConsent);
    expect(enabled(AuthKeys.registerSubmit), isFalse);
    await press(tester, AuthKeys.registerRules);
    expect(enabled(AuthKeys.registerSubmit), isTrue);
    expect(find.text('Cochez les deux engagements pour continuer'), findsNothing);
    await press(tester, AuthKeys.registerRules);
    expect(enabled(AuthKeys.registerSubmit), isFalse);
    expect(a.requestsTo('/auth/register'), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('field validation and note counter', (tester) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/register');
    expect(
      find.text(
        '3 à 32 caractères, sans espace ni accent : lettres, chiffres, point, tiret, tiret bas. Public : affiché sur vos observations.',
      ),
      findsOneWidget,
    );
    expect(find.text('10 caractères minimum'), findsOneWidget);
    await type(tester, AuthKeys.registerPseudonym, 'ab');
    expect(find.textContaining('Encore 1 caractère'), findsNothing);
    await type(tester, AuthKeys.registerPassword, 'court');
    expect(find.text('Encore 1 caractère (3 minimum)'), findsOneWidget);
    expect(find.text('Encore 5 caractères'), findsOneWidget);
    expect(find.text('10 caractères minimum'), findsNothing);
    await type(tester, AuthKeys.registerNote, 'Bénévole fictif');
    expect(find.text('Encore 5 caractères'), findsOneWidget);
    expect(find.text('15/280'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is EditableText && w.controller.text.contains('@')), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('pseudonym errors name the problem', (tester) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/register');
    await type(tester, AuthKeys.registerPseudonym, 'café');
    expect(
      find.text('« é » n\'est pas autorisé : lettres sans accent, chiffres, point, tiret, tiret bas'),
      findsOneWidget,
    );
    await type(tester, AuthKeys.registerPseudonym, 'a b');
    expect(find.textContaining('« espace » n\'est pas autorisé'), findsOneWidget);
    await type(tester, AuthKeys.registerPseudonym, 'a' * 33);
    expect(find.text('32 caractères maximum (33 saisis)'), findsOneWidget);
    await type(tester, AuthKeys.registerPseudonym, 'abc');
    expect(find.textContaining('autorisé'), findsNothing);
    expect(find.textContaining('maximum'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('password gauge counts down, then confirms', (tester) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/register');
    await type(tester, AuthKeys.registerPassword, 'a');
    expect(find.text('Encore 9 caractères'), findsOneWidget);
    await type(tester, AuthKeys.registerPassword, 'a' * 9);
    expect(find.text('Encore 1 caractère'), findsOneWidget);
    await type(tester, AuthKeys.registerPassword, 'a' * 10);
    expect(find.text('Longueur suffisante'), findsOneWidget);
    await type(tester, AuthKeys.registerPassword, 'a' * 129);
    await type(tester, AuthKeys.registerNote, 'x');
    expect(find.text('128 caractères maximum (129 saisis)'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('invalid fields block the request even when both are checked', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/register': (_) => ok(tokenJson())});
    await a.open(tester, '/register');
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    await press(tester, AuthKeys.registerSubmit);
    expect(find.text('Indiquez votre prénom.'), findsOneWidget);
    expect(find.text('Indiquez votre nom.'), findsOneWidget);
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(find.text('Choisissez un pseudonyme'), findsOneWidget);
    expect(find.text('Choisissez un mot de passe'), findsOneWidget);
    expect(a.requestsTo('/auth/register'), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('pseudonym already taken', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/register': (_) => problem(409, 'pseudonym_taken')});
    await a.open(tester, '/register');
    await fill(tester);
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    await press(tester, AuthKeys.registerSubmit);
    expect(find.text('Ce pseudonyme est déjà pris'), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('identity: invalid email blocks the request, taken email is explained', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/register': (_) => problem(409, 'email_taken')});
    await a.open(tester, '/register');
    await fill(tester);
    await type(tester, AuthKeys.registerEmail, 'alice@exemple');
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    await press(tester, AuthKeys.registerSubmit);
    expect(a.requestsTo('/auth/register'), isEmpty);
    await type(tester, AuthKeys.registerEmail, 'alice@example.test');
    expect(find.text('Adresse e-mail invalide.'), findsNothing);
    expect(
      find.text('Visibles des seuls administrateurs, pour vous reconnaître comme adhérent. Aucun e-mail ne vous sera envoyé.'),
      findsOneWidget,
    );
    await press(tester, AuthKeys.registerSubmit);
    expect(find.text('Cette adresse e-mail est déjà utilisée par un autre compte.'), findsOneWidget);
    expect(qa(AuthKeys.error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('registration closed is announced and blocks the button', (tester) async {
    await bigSurface(tester);
    final a = app({}, reference: referenceJson(registrationOpen: false));
    await a.open(tester, '/register');
    await settle(tester);
    expect(find.text('Les inscriptions sont fermées pour le moment'), findsOneWidget);
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    expect(enabled(AuthKeys.registerSubmit), isFalse);
    await disposeApp(tester);
  });

  testWidgets('consent version mismatch reloads the reference and retries once', (tester) async {
    await bigSurface(tester);
    var calls = 0;
    final a = app({
      'POST /auth/register': (_) {
        calls++;
        return calls == 1
            ? problem(422, 'consent_version_mismatch')
            : ok(tokenJson(user: userJson(status: 'pending'), codes: codes10));
      },
    });
    await a.open(tester, '/register');
    await fill(tester);
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    await press(tester, AuthKeys.registerSubmit);
    expect(calls, 2);
    expect(a.requestsTo('/reference').length, greaterThanOrEqualTo(2));
    expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('success sends the identity, shows the codes, then the pending screen', (tester) async {
    await bigSurface(tester);
    Map<String, dynamic>? sent;
    var pending = true;
    final a = app({
      'POST /auth/register': (o) {
        sent = o.data as Map<String, dynamic>;
        return ok(tokenJson(user: userJson(status: 'pending'), codes: codes10));
      },
      'GET /me': (_) => ok(userJson(status: pending ? 'pending' : 'active')),
    });
    await a.open(tester, '/register');
    await fill(tester);
    await type(tester, AuthKeys.registerNote, 'Bénévole fictif');
    await type(tester, AuthKeys.registerDisplayName, 'Alice');
    await press(tester, AuthKeys.registerConsent);
    await press(tester, AuthKeys.registerRules);
    await press(tester, AuthKeys.registerSubmit);
    expect(sent!['first_name'], 'Alice');
    expect(sent!['last_name'], 'Fictive');
    expect(sent!['email'], 'alice@example.test');
    expect(sent!['pseudonym'], 'qa_run1');
    expect(sent!['registration_note'], 'Bénévole fictif');
    expect(sent!['display_name'], 'Alice');
    expect(sent!['accepted_terms_version'], '2026-12-21');
    expect(sent!['accepted_privacy_policy_version'], '2026-12-01');
    expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
    expect(find.text('abcd-efgh-ijkm'), findsOneWidget);
    expect(enabled(AuthKeys.recoveryCodesContinue), isFalse);
    await press(tester, AuthKeys.recoveryCodesConfirm);
    expect(enabled(AuthKeys.recoveryCodesContinue), isTrue);
    await press(tester, AuthKeys.recoveryCodesContinue);
    expect(a.container(tester).read(pendingRecoveryCodesProvider), isNull);
    expect(qa(AuthKeys.pendingStatus), findsOneWidget);
    pending = false;
    await disposeApp(tester);
  });

  testWidgets('policy and rules links open the read-only pages', (tester) async {
    await bigSurface(tester);
    final a = app({});
    await a.open(tester, '/register');
    await press(tester, AuthKeys.registerPolicyLink);
    expect(qa(AuthKeys.privacyScreen), findsOneWidget);
    expect(qa(AuthKeys.privacyPolicyVersion), findsOneWidget);
    await disposeApp(tester);
    await a.open(tester, '/register');
    await press(tester, AuthKeys.registerRulesLink);
    expect(qa(AuthKeys.rulesScreen), findsOneWidget);
    expect(qa(AuthKeys.rulesVersion), findsOneWidget);
    expect(find.textContaining('tolérance'), findsWidgets);
    expect(find.textContaining('SauvBusard sert au suivi'), findsOneWidget);
    await disposeApp(tester);
  });
}
