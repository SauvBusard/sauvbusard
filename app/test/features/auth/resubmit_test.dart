import 'package:material_ui/material_ui.dart' show RefreshIndicator;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';

const _reason = 'Carte d\'adhérent illisible';

Map<String, dynamic> _rejected() => {
  ...userJson(status: 'rejected', statusReason: _reason),
  'first_name': 'Alice',
  'last_name': 'Fictive',
  'email': 'alice@example.test',
};

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('rejected login opens the pending screen with the reason', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({
        'POST /auth/login': (_) => ok(tokenJson(user: _rejected())),
        'GET /me': (_) => ok(_rejected()),
      }),
      session: const SessionSignedOut(),
    );
    await a.open(tester, '/login');
    await type(tester, AuthKeys.loginEmail, 'obs_refuse');
    await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
    await press(tester, AuthKeys.loginSubmit);
    expect(qa(AuthKeys.blockedScreen), findsNothing);
    expect(qa(AuthKeys.pendingStatus), findsOneWidget);
    expect(find.text('Demande refusée'), findsOneWidget);
    expect(find.text('Un administrateur a refusé votre demande d\'inscription.'), findsOneWidget);
    expect(qa(AuthKeys.pendingRejectedReason), findsOneWidget);
    expect(qa(AuthKeys.pendingResubmit), findsOneWidget);
    expect(find.text('Saisir une observation'), findsNothing);
    expect(qa(AuthKeys.pendingRefresh), findsNothing);
    expect(find.text('Tirez vers le bas pour actualiser'), findsNothing);
    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.text(_reason), findsOneWidget);
    expect(qa(AuthKeys.pendingResubmit), findsOneWidget);
    expect(qa(AuthKeys.pendingCardSend), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('resubmit: prefilled form, validation, email taken, then pending again', (tester) async {
    await bigSurface(tester);
    Map<String, dynamic>? sent;
    var taken = true;
    final a = FeatureApp(
      db,
      routes({
        'GET /me': (_) => ok(sent == null || taken ? _rejected() : userJson(status: 'pending')),
        'POST /me/registration': (o) {
          sent = o.data as Map<String, dynamic>;
          if (taken) return problem(409, 'email_taken');
          return ok({
            ...userJson(status: 'pending'),
            'first_name': sent!['first_name'],
            'last_name': sent!['last_name'],
            'email': sent!['email'],
          });
        },
      }),
      session: SessionSignedIn(meFrom(_rejected())),
    );
    await a.open(tester, '/pending');
    await press(tester, AuthKeys.pendingResubmit);
    expect(qa(AuthKeys.resubmitScreen), findsOneWidget);
    expect(find.text('Modifier ma demande'), findsOneWidget);
    String text(String key) =>
        tester.widget<EditableText>(find.descendant(of: qa(key), matching: find.byType(EditableText))).controller.text;
    expect(text(AuthKeys.resubmitFirstName), 'Alice');
    expect(text(AuthKeys.resubmitLastName), 'Fictive');
    expect(text(AuthKeys.resubmitEmail), 'alice@example.test');
    expect(text(AuthKeys.resubmitPseudonym), testUser.pseudonym);
    await type(tester, AuthKeys.resubmitEmail, 'pas-une-adresse');
    await press(tester, AuthKeys.resubmitSubmit);
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(a.requestsTo('/me/registration'), isEmpty);
    await type(tester, AuthKeys.resubmitEmail, 'alice.lpo@example.test');
    await type(tester, AuthKeys.resubmitNote, 'Nouvelle carte jointe ensuite');
    await press(tester, AuthKeys.resubmitSubmit);
    expect(qa(AuthKeys.resubmitError), findsOneWidget);
    expect(find.text('Cette adresse e-mail est déjà utilisée par un autre compte.'), findsOneWidget);
    taken = false;
    await press(tester, AuthKeys.resubmitSubmit);
    expect(sent!['email'], 'alice.lpo@example.test');
    expect(sent!['first_name'], 'Alice');
    expect(sent!['registration_note'], 'Nouvelle carte jointe ensuite');
    expect(sent!.containsKey('pseudonym'), isFalse);
    expect(find.text('Demande renvoyée. Un administrateur va l\'examiner.'), findsOneWidget);
    expect(qa(AuthKeys.pendingStatus), findsOneWidget);
    expect(find.text('Demande refusée'), findsNothing);
    final session = a.container(tester).read(sessionProvider) as SessionSignedIn;
    expect(session.user.status, AccountStatus.pending);
    await disposeApp(tester);
  });

  testWidgets('rejected screen: log out returns to the login screen', (tester) async {
    await bigSurface(tester);
    final a = FeatureApp(
      db,
      routes({
        'GET /me': (_) => ok(_rejected()),
        'POST /auth/logout': (_) => ok({}),
      }),
      session: SessionSignedIn(meFrom(_rejected())),
    );
    await a.open(tester, '/pending');
    await press(tester, AuthKeys.pendingLogout);
    expect(qa(AuthKeys.loginScreen), findsOneWidget);
    await disposeApp(tester);
  });
}
