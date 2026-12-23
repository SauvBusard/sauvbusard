import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/settings/qr_view.dart';
import 'package:sauvbusard/features/settings/security_screen.dart';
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

  FeatureApp appFor({SessionState? session}) =>
      FeatureApp(db, handlerOf(server), session: session ?? server.session());

  String statusText(WidgetTester tester) => tester
      .widget<Text>(find.descendant(of: qa(SettingsKeys.mfaStatus), matching: find.byType(Text)))
      .data!;

  testWidgets('groups the secret by four characters', (tester) async {
    expect(groupSecret('JBSWY3DPEHPK3PXP'), 'JBSW Y3DP EHPK 3PXP');
    expect(groupSecret('ABCDEF'), 'ABCD EF');
  });

  testWidgets('security screen shows the inactive state and the remaining codes', (tester) async {
    await tallScreen(tester);
    server.remaining = 7;
    final app = appFor();
    await app.open(tester, '/settings/security');
    expect(qa(SettingsKeys.securityScreen), findsOneWidget);
    expect(statusText(tester), 'Double authentification inactive');
    expect(find.text('7 codes de secours restants'), findsOneWidget);
    expect(qa(SettingsKeys.mfaEnable), findsOneWidget);
    expect(find.textContaining("perdez l'accès à l'administration"), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('administrators without 2FA are warned about losing administration', (tester) async {
    await tallScreen(tester);
    final admin = FakeServer(user: adminUser);
    final app = FeatureApp(
      db,
      handlerOf(admin),
      session: const SessionSignedIn(adminUser),
    );
    await app.open(tester, '/settings/security');
    expect(find.textContaining("perdez l'accès à l'administration"), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('2FA enrolment runs in three steps then shows the recovery codes', (tester) async {
    await tallScreen(tester, height: 2400);
    final app = appFor();
    await app.open(tester, '/settings/security');

    await tapQa(tester, SettingsKeys.mfaEnable);
    expect(qa(SettingsKeys.mfaPassword), findsOneWidget);
    expect(qa(SettingsKeys.mfaQr), findsNothing);

    await type(tester, SettingsKeys.mfaPassword, 'mauvais-mdp-123');
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);
    expect(find.text('Mot de passe incorrect'), findsOneWidget);
    expect(qa(SettingsKeys.mfaQr), findsNothing);

    await type(tester, SettingsKeys.mfaPassword, server.password);
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);
    expect(qa(SettingsKeys.mfaQr), findsOneWidget);
    expect(find.byType(QrView), findsOneWidget);
    expect(tester.getSize(find.byType(QrView)), const Size(200, 200));
    expect(find.text('JBSW Y3DP EHPK 3PXP'), findsOneWidget);
    expect(find.text(totpSecret), findsNothing);
    expect(qa(SettingsKeys.mfaCode), findsOneWidget);

    await type(tester, SettingsKeys.mfaCode, '000000');
    await settle(tester);
    expect(find.text('Code incorrect'), findsOneWidget);
    expect(qa('auth.recovery_codes.screen'), findsNothing);

    await type(tester, SettingsKeys.mfaCode, server.goodCode);
    await settle(tester);
    expect(qa('auth.recovery_codes.screen'), findsOneWidget);
    expect(find.textContaining(recoveryCodes.first), findsWidgets);
    expect(app.container(tester).read(currentUserProvider)!.totpEnabled, isTrue);

    await tapQa(tester, 'auth.recovery_codes.confirm');
    await tapQa(tester, 'auth.recovery_codes.continue');
    expect(statusText(tester), 'Double authentification active');
    expect(qa(SettingsKeys.mfaQr), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('the secret is copied then cleared from the clipboard after 60 seconds', (tester) async {
    await tallScreen(tester, height: 2400);
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
        return null;
      }
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final app = appFor();
    await app.open(tester, '/settings/security');
    await tapQa(tester, SettingsKeys.mfaEnable);
    await type(tester, SettingsKeys.mfaPassword, server.password);
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);

    await tapQa(tester, SettingsKeys.mfaCopy);
    expect(clipboard, totpSecret);
    await tester.pump(const Duration(seconds: 61));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(clipboard, '');
    await disposeApp(tester);
  });

  testWidgets('open app launches the otpauth link and falls back to a hint', (tester) async {
    await tallScreen(tester, height: 2400);
    final app = appFor();
    await app.open(tester, '/settings/security');
    await tapQa(tester, SettingsKeys.mfaEnable);
    await type(tester, SettingsKeys.mfaPassword, server.password);
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);

    final navigator = app.container(tester).read(externalNavigatorProvider) as RecordingExternalNavigator;
    await tapQa(tester, SettingsKeys.mfaOpenApp);
    expect(navigator.last.toString(), otpauthUri);
    await disposeApp(tester);
  });

  testWidgets('the setup code takes a pasted spaced code, submits itself and lives in an autofill group', (tester) async {
    await tallScreen(tester, height: 2400);
    final app = appFor();
    await app.open(tester, '/settings/security');
    await tapQa(tester, SettingsKeys.mfaEnable);
    final password = tester.widget<EditableText>(find.descendant(of: qa(SettingsKeys.mfaPassword), matching: find.byType(EditableText)));
    expect(password.autofillHints, [AutofillHints.password]);
    await type(tester, SettingsKeys.mfaPassword, server.password);
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);
    expect(find.text('Ajouter à mon gestionnaire de mots de passe'), findsOneWidget);
    final code = find.descendant(of: qa(SettingsKeys.mfaCode), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(code).autofillHints, [AutofillHints.oneTimeCode]);
    expect(tester.widget<EditableText>(code).keyboardType, TextInputType.number);
    expect(find.ancestor(of: qa(SettingsKeys.mfaCode), matching: find.byType(AutofillGroup)), findsOneWidget);
    await type(tester, SettingsKeys.mfaCode, '${server.goodCode.substring(0, 3)} ${server.goodCode.substring(3)}');
    await settle(tester);
    expect(qa('auth.recovery_codes.screen'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('cancelling the enrolment discards the secret', (tester) async {
    await tallScreen(tester, height: 2400);
    final app = appFor();
    await app.open(tester, '/settings/security');
    await tapQa(tester, SettingsKeys.mfaEnable);
    await type(tester, SettingsKeys.mfaPassword, server.password);
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);
    expect(find.text('JBSW Y3DP EHPK 3PXP'), findsOneWidget);

    await tapQa(tester, SettingsKeys.mfaCancel);
    expect(find.text('JBSW Y3DP EHPK 3PXP'), findsNothing);
    expect(qa(SettingsKeys.mfaQr), findsNothing);
    expect(qa(SettingsKeys.mfaEnable), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('2FA can be disabled with the password and a code', (tester) async {
    await tallScreen(tester);
    server.totp = true;
    server.user = testUser.copyWith(totpEnabled: true);
    final app = FeatureApp(db, handlerOf(server), session: server.session());
    await app.open(tester, '/settings/security');
    expect(statusText(tester), 'Double authentification active');

    await tapQa(tester, SettingsKeys.mfaDisable);
    await type(tester, SettingsKeys.mfaDisablePassword, server.password);
    await type(tester, SettingsKeys.mfaDisableCode, '999999');
    await tapQa(tester, SettingsKeys.mfaDisableConfirm);
    expect(qa(SettingsKeys.mfaDisableError), findsOneWidget);
    expect(find.text('Code incorrect'), findsOneWidget);

    await type(tester, SettingsKeys.mfaDisableCode, server.goodCode);
    await tapQa(tester, SettingsKeys.mfaDisableConfirm);
    expect(statusText(tester), 'Double authentification inactive');
    expect(app.container(tester).read(currentUserProvider)!.totpEnabled, isFalse);
    await disposeApp(tester);
  });

  testWidgets('regenerating recovery codes asks for the password and shows the new list', (tester) async {
    await tallScreen(tester);
    server.remaining = 2;
    final app = appFor();
    await app.open(tester, '/settings/security');
    expect(find.text('2 codes de secours restants'), findsOneWidget);

    await tapQa(tester, SettingsKeys.recoveryRegenerate);
    expect(qa(SettingsKeys.recoveryCode), findsNothing);
    await type(tester, SettingsKeys.recoveryPassword, 'faux');
    await tapQa(tester, SettingsKeys.recoverySubmit);
    expect(qa(SettingsKeys.recoveryError), findsOneWidget);

    await type(tester, SettingsKeys.recoveryPassword, server.password);
    await tapQa(tester, SettingsKeys.recoverySubmit);
    expect(qa('auth.recovery_codes.list'), findsOneWidget);
    expect(find.textContaining(recoveryCodes.last), findsWidgets);

    await tapQa(tester, 'auth.recovery_codes.confirm');
    await tapQa(tester, 'auth.recovery_codes.continue');
    expect(find.text('10 codes de secours restants'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('regenerating with 2FA also asks for a code', (tester) async {
    await tallScreen(tester);
    server.totp = true;
    server.user = testUser.copyWith(totpEnabled: true);
    final app = FeatureApp(db, handlerOf(server), session: server.session());
    await app.open(tester, '/settings/security');
    await tapQa(tester, SettingsKeys.recoveryRegenerate);
    expect(qa(SettingsKeys.recoveryCode), findsOneWidget);
    await type(tester, SettingsKeys.recoveryPassword, server.password);
    await type(tester, SettingsKeys.recoveryCode, server.goodCode);
    await tapQa(tester, SettingsKeys.recoverySubmit);
    expect(qa('auth.recovery_codes.list'), findsOneWidget);
    final body = app.requestsTo('/me/recovery-codes', method: 'POST').single.data as Map;
    expect(body['code'], server.goodCode);
    await disposeApp(tester);
  });

  testWidgets('the security journal labels every event kind', (tester) async {
    await tallScreen(tester, height: 3200);
    const kinds = {
      'registered': 'Compte créé',
      'approved': 'Compte validé',
      'rejected': 'Inscription refusée',
      'suspended': 'Compte suspendu',
      'reactivated': 'Compte réactivé',
      'password_changed': 'Mot de passe modifié',
      'password_recovered': 'Mot de passe réinitialisé avec un code de secours',
      'password_reset_by_admin': 'Mot de passe réinitialisé par un administrateur',
      'reset_code_issued': "Code de réinitialisation émis par un administrateur",
      'recovery_codes_regenerated': 'Codes de secours régénérés',
      'mfa_enabled': 'Double authentification activée',
      'mfa_disabled': 'Double authentification désactivée',
      'mfa_reset_by_admin': 'Double authentification réinitialisée par un administrateur',
      'role_changed': 'Votre rôle a changé',
      'deletion_requested': 'Suppression du compte demandée',
      'deletion_cancelled': 'Suppression du compte annulée',
      'content_moderated': 'Un de vos contenus a été retiré par la modération',
    };
    var minute = 0;
    server.events = [
      for (final kind in kinds.keys)
        {
          'kind': kind,
          'at': DateTime.utc(2026, 12, 1, 8, minute++).toIso8601String(),
          'by_admin': kind == 'suspended' || kind == 'content_moderated',
          'reason': kind == 'content_moderated' ? 'harassment' : null,
        },
    ];
    final app = appFor();
    await app.open(tester, '/settings/security/journal');

    expect(qa(SettingsKeys.eventsScreen), findsOneWidget);
    for (final label in kinds.values) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.textContaining('Par un administrateur'), findsNWidgets(2));
    expect(find.textContaining('Motif : harcèlement'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a role change in the journal names the new grade', (tester) async {
    await tallScreen(tester);
    server.events = [
      {
        'kind': 'role_changed',
        'at': DateTime.utc(2026, 12, 1, 8).toIso8601String(),
        'by_admin': true,
        'role': 'data_manager',
      },
      {
        'kind': 'role_changed',
        'at': DateTime.utc(2026, 11, 1, 8).toIso8601String(),
        'by_admin': true,
        'role': null,
      },
    ];
    final app = appFor();
    await app.open(tester, '/settings/security/journal');
    expect(find.text('Grade modifié : Manageur de données'), findsOneWidget);
    expect(find.text('Votre rôle a changé'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the security journal is empty or offline friendly', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings/security/journal');
    expect(qa(SettingsKeys.eventsEmpty), findsOneWidget);
    await disposeApp(tester);
  });
}
