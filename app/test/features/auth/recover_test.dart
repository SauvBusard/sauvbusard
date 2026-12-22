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

  Future<void> fill(WidgetTester tester, String code, {String confirm = 'Nouveau-mdp-2026'}) async {
    await type(tester, AuthKeys.recoverLogin, 'obs_alice');
    await type(tester, AuthKeys.recoverCode, code);
    await type(tester, AuthKeys.recoverPassword, 'Nouveau-mdp-2026');
    await type(tester, AuthKeys.recoverConfirm, confirm);
  }

  testWidgets('recovery code is normalised and signs in', (tester) async {
    await bigSurface(tester);
    Map<String, dynamic>? sent;
    final a = app({
      'POST /auth/recover': (o) {
        sent = o.data as Map<String, dynamic>;
        return ok(tokenJson());
      },
    });
    await a.open(tester, '/recover');
    expect(find.textContaining('ne retire jamais la double authentification'), findsOneWidget);
    await fill(tester, 'ABCD EFGH IJKM');
    await press(tester, AuthKeys.recoverSubmit);
    expect(sent!['code'], 'abcd-efgh-ijkm');
    expect(sent!['login'], 'obs_alice');
    expect(sent!['new_password'], 'Nouveau-mdp-2026');
    expect(a.container(tester).read(sessionProvider), isA<SessionSignedIn>());
    await disposeApp(tester);
  });

  testWidgets('administrator reset code keeps its format', (tester) async {
    await bigSurface(tester);
    Map<String, dynamic>? sent;
    final a = app({
      'POST /auth/recover': (o) {
        sent = o.data as Map<String, dynamic>;
        return ok(tokenJson());
      },
    });
    await a.open(tester, '/recover');
    await fill(tester, 'k7m2q-9xw4p');
    await press(tester, AuthKeys.recoverSubmit);
    expect(sent!['code'], 'K7M2Q-9XW4P');
    await disposeApp(tester);
  });

  testWidgets('password mismatch blocks the request', (tester) async {
    await bigSurface(tester);
    final a = app({'POST /auth/recover': (_) => ok(tokenJson())});
    await a.open(tester, '/recover');
    await fill(tester, 'abcd-efgh-ijkm', confirm: 'autre-chose-2026');
    await press(tester, AuthKeys.recoverSubmit);
    expect(find.text('Les deux mots de passe ne correspondent pas'), findsOneWidget);
    expect(a.requestsTo('/auth/recover'), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('invalid and locked codes show readable messages', (tester) async {
    await bigSurface(tester);
    var locked = false;
    final a = app({
      'POST /auth/recover': (_) => locked
          ? problem(429, 'recovery_locked')
          : problem(401, 'recovery_invalid'),
    });
    await a.open(tester, '/recover');
    await fill(tester, 'abcd-efgh-ijkm');
    await press(tester, AuthKeys.recoverSubmit);
    expect(find.text('Code incorrect ou déjà utilisé'), findsOneWidget);
    expect(qa(AuthKeys.recoverError), findsOneWidget);
    locked = true;
    await press(tester, AuthKeys.recoverSubmit);
    expect(find.text('Trop d\'essais : réessayez dans une heure'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('account with 2FA continues to the code step', (tester) async {
    await bigSurface(tester);
    final a = app({
      'POST /auth/recover': (_) =>
          ok({'mfa_required': true, 'mfa_token': 'mfa-token-xyz', 'expires_in': 300}),
    });
    await a.open(tester, '/recover');
    await fill(tester, 'abcd-efgh-ijkm');
    await press(tester, AuthKeys.recoverSubmit);
    expect(qa(AuthKeys.mfaScreen), findsOneWidget);
    await disposeApp(tester);
  });
}
