import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/device/connectivity_service.dart';
import 'package:sauvbusard/core/device/file_saver.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/community/moderation.dart';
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

  FeatureApp appFor({FakeServer? s, SessionState? session}) {
    final srv = s ?? server;
    return FeatureApp(db, handlerOf(srv), session: session ?? srv.session());
  }

  testWidgets('Moi shows the header and the grouped rows for an observer', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings');

    expect(find.text('obs_alice'), findsOneWidget);
    expect(find.text('Observateur'), findsOneWidget);
    expect(find.textContaining('Connecté en tant que'), findsNothing);
    for (final key in [
      SettingsKeys.publicProfile,
      SettingsKeys.editProfile,
      SettingsKeys.identity,
      SettingsKeys.rememberLast,
      SettingsKeys.themeSystem,
      SettingsKeys.themeLight,
      SettingsKeys.themeDark,
      SettingsKeys.sunMode,
      SettingsKeys.security,
      SettingsKeys.blockedUsers,
      SettingsKeys.myReports,
      SettingsKeys.trash,
      SettingsKeys.exportData,
      SettingsKeys.privacyPolicy,
      SettingsKeys.rules,
      SettingsKeys.about,
      SettingsKeys.logout,
      SettingsKeys.deleteAccount,
    ]) {
      expect(qa(key), findsOneWidget, reason: key);
    }
    expect(find.text('COMPTE'), findsOneWidget);
    expect(qa(SettingsKeys.editProfile), findsOneWidget);
    expect(find.text('ADMINISTRATION'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('Moi shows the role for administrators and no access journal entry', (tester) async {
    await tallScreen(tester);
    final app = appFor(session: const SessionSignedIn(adminUser));
    await app.open(tester, '/settings');
    expect(find.text('Administrateur'), findsOneWidget);
    expect(qa('settings.audit'), findsNothing);
    expect(find.text("Journal d'accès"), findsNothing);
    await disposeApp(tester);
  });

  for (final grade in const {
    'observer': ('Observateur', 'Application mobile uniquement'),
    'confirmed_observer': ('Observateur confirmé', 'Application + site web de base'),
    'data_manager': ('Manageur de données', 'Application + site complet'),
    'admin': ('Administrateur', 'Tout, y compris comptes'),
  }.entries) {
    testWidgets('Moi shows the grade ${grade.key} with what it gives', (tester) async {
      await tallScreen(tester);
      final user = Me(
        id: testUser.id,
        pseudonym: testUser.pseudonym,
        displayName: null,
        role: grade.key,
        locale: 'fr',
        createdAt: null,
        coordinatorSectorIds: const [],
        acceptedPrivacyPolicyVersion: '2026-12-01',
        consentRequired: false,
      );
      final app = appFor(session: SessionSignedIn(user));
      await app.open(tester, '/settings');
      expect(qa(SettingsKeys.profileGrade), findsOneWidget);
      expect(find.text('Votre grade : ${grade.value.$1}'), findsOneWidget);
      expect(find.textContaining(grade.value.$2), findsOneWidget);
      await disposeApp(tester);
    });
  }

  testWidgets('theme choice persists and sun mode always forces the light theme', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings');
    final container = app.container(tester);

    await tapQa(tester, SettingsKeys.themeDark);
    expect(container.read(appPrefsProvider).themeMode, 'dark');
    expect(await container.read(kvDaoProvider).pref(prefThemeMode), 'dark');
    var theme = Theme.of(tester.element(qa(SettingsKeys.themeDark)));
    expect(theme.brightness, Brightness.dark);

    await tapQa(tester, SettingsKeys.sunMode);
    expect(container.read(appPrefsProvider).sunMode, isTrue);
    expect(await container.read(kvDaoProvider).pref(prefSunMode), 'true');
    theme = Theme.of(tester.element(qa(SettingsKeys.themeDark)));
    expect(theme.brightness, Brightness.light);
    expect(find.text('Le mode plein soleil utilise toujours le thème clair'), findsOneWidget);

    await tapQa(tester, SettingsKeys.themeSystem);
    expect(container.read(appPrefsProvider).themeMode, 'dark');

    await tapQa(tester, SettingsKeys.sunMode);
    theme = Theme.of(tester.element(qa(SettingsKeys.themeDark)));
    expect(theme.brightness, Brightness.dark);
    await disposeApp(tester);
  });

  testWidgets('remember last choices switch persists', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings');
    await tapQa(tester, SettingsKeys.rememberLast);
    expect(app.container(tester).read(appPrefsProvider).rememberLast, isFalse);
    await disposeApp(tester);
  });

  testWidgets('personal data export is shared as a JSON file', (tester) async {
    await tallScreen(tester);
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: {
          'user': {'pseudonym': 'obs_alice'},
          'observations': <Object?>[],
        },
      );
    });
    await app.open(tester, '/settings');

    await tapQa(tester, SettingsKeys.exportData);

    final sharer = app.container(tester).read(fileSaverProvider) as FakeFileSaver;
    expect(sharer.saved, ['sauvbusard-export.json']);
    expect(qa('file.saved'), findsOneWidget);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).behavior, SnackBarBehavior.floating);
    await disposeApp(tester);
  });

  testWidgets('personal data export cancelled or failed', (tester) async {
    await tallScreen(tester);
    final app = FeatureApp(db, (options) async {
      return (status: 200, body: {'user': <String, Object?>{}});
    });
    await app.open(tester, '/settings');
    final saver = app.container(tester).read(fileSaverProvider) as FakeFileSaver;

    saver.cancel = true;
    await tapQa(tester, SettingsKeys.exportData);
    expect(saver.saved, isEmpty);
    expect(qa('file.saved'), findsNothing);
    expect(qa('file.save_failed'), findsNothing);

    saver
      ..cancel = false
      ..failure = StateError('disk');
    await tapQa(tester, SettingsKeys.exportData);
    expect(qa('file.save_failed'), findsOneWidget);

    saver.failure = null;
    await tapQa(tester, 'file.save_failed.retry');
    expect(saver.saved, ['sauvbusard-export.json']);
    await disposeApp(tester);
  });

  testWidgets('edit profile saves the pseudonym and updates the session', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings/profile');

    await type(tester, SettingsKeys.editProfilePseudonym, 'ab');
    await tapQa(tester, SettingsKeys.editProfileSave);
    expect(qa(SettingsKeys.editProfileError), findsOneWidget);
    expect(find.textContaining('3 à 32 caractères'), findsWidgets);
    expect(app.requestsTo('/me', method: 'PATCH'), isEmpty);

    await type(tester, SettingsKeys.editProfilePseudonym, 'alice_2');
    await type(tester, SettingsKeys.editProfileDisplayName, 'Alice F.');
    await tapQa(tester, SettingsKeys.editProfileSave);
    final patch = app.requestsTo('/me', method: 'PATCH').single.data as Map;
    expect(patch, {'pseudonym': 'alice_2', 'display_name': 'Alice F.', 'national_volunteer_id': null});
    final user = app.container(tester).read(currentUserProvider)!;
    expect(user.pseudonym, 'alice_2');
    expect(find.text('Profil mis à jour'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('edit profile saves the national volunteer number, digits only', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings/profile');

    await type(tester, SettingsKeys.editProfileNationalVolunteerId, 'A12-34');
    final field = tester.widget<EditableText>(
      find.descendant(of: qa(SettingsKeys.editProfileNationalVolunteerId), matching: find.byType(EditableText)),
    );
    expect(field.controller.text, '1234');
    await tapQa(tester, SettingsKeys.editProfileSave);
    final patch = app.requestsTo('/me', method: 'PATCH').single.data as Map;
    expect(patch['national_volunteer_id'], '1234');
    expect(app.container(tester).read(currentUserProvider)!.nationalVolunteerId, '1234');
    await disposeApp(tester);
  });

  testWidgets('edit profile reports a taken pseudonym', (tester) async {
    await tallScreen(tester);
    server.pseudonymTaken = true;
    final app = appFor();
    await app.open(tester, '/settings/profile');
    await type(tester, SettingsKeys.editProfilePseudonym, 'obs_bruno');
    await tapQa(tester, SettingsKeys.editProfileSave);
    expect(qa(SettingsKeys.editProfileError), findsOneWidget);
    expect(find.text('Ce pseudonyme est déjà pris'), findsOneWidget);
    expect(app.container(tester).read(currentUserProvider)!.pseudonym, 'obs_alice');
    await disposeApp(tester);
  });

  testWidgets('identity: the user corrects first name, last name and email', (tester) async {
    await tallScreen(tester);
    server.user = Me.fromJson({
      ...server.user.toJson(),
      'first_name': 'Alice',
      'last_name': 'Fictive',
      'email': 'alice@example.test',
    });
    final app = appFor();
    await app.open(tester, '/settings');
    await tapQa(tester, SettingsKeys.identity);
    expect(qa(SettingsKeys.identityScreen), findsOneWidget);
    expect(find.text('Identité (visible des administrateurs)'), findsWidgets);
    final email = tester.widget<EditableText>(
      find.descendant(of: qa(SettingsKeys.identityEmail), matching: find.byType(EditableText)),
    );
    expect(email.controller.text, 'alice@example.test');

    await type(tester, SettingsKeys.identityEmail, 'alice@exemple');
    await tapQa(tester, SettingsKeys.identitySave);
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(app.requestsTo('/me', method: 'PATCH'), isEmpty);

    server.emailTaken = true;
    await type(tester, SettingsKeys.identityEmail, 'bruno@example.test');
    await tapQa(tester, SettingsKeys.identitySave);
    expect(qa(SettingsKeys.identityError), findsOneWidget);
    expect(find.text('Cette adresse e-mail est déjà utilisée par un autre compte.'), findsOneWidget);

    server.emailTaken = false;
    await type(tester, SettingsKeys.identityLastName, 'Fictive-Martin');
    await type(tester, SettingsKeys.identityEmail, 'alice.fm@example.test');
    await tapQa(tester, SettingsKeys.identitySave);
    final patch = app.requestsTo('/me', method: 'PATCH').last.data as Map;
    expect(patch, {'first_name': 'Alice', 'last_name': 'Fictive-Martin', 'email': 'alice.fm@example.test'});
    final user = app.container(tester).read(currentUserProvider)!;
    expect(user.email, 'alice.fm@example.test');
    expect(user.lastName, 'Fictive-Martin');
    expect(find.text('Identité enregistrée.'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('blocked users list unblocks a user', (tester) async {
    await tallScreen(tester);
    server.blocks = [
      {'user_id': 'u-bruno', 'pseudonym': 'obs_bruno'},
      {'user_id': 'u-gone', 'pseudonym': null},
    ];
    final app = appFor();
    await app.open(tester, '/settings/blocked');

    expect(qa(SettingsKeys.blockedScreen), findsOneWidget);
    expect(qa(SettingsKeys.blockedItem('u-bruno')), findsOneWidget);
    expect(find.text('obs_bruno'), findsOneWidget);
    expect(find.text('Utilisateur supprimé'), findsOneWidget);

    final container = app.container(tester);
    container.read(blocksProvider);
    await settle(tester);
    expect(container.read(blocksProvider).isBlocked('u-bruno'), isTrue);

    await tapQa(tester, SettingsKeys.blockedUnblock('u-bruno'));
    expect(container.read(blocksProvider).isBlocked('u-bruno'), isFalse);
    expect(server.log, contains('DELETE /me/blocks/u-bruno'));
    expect(qa(SettingsKeys.blockedItem('u-bruno')), findsNothing);
    expect(qa(SettingsKeys.blockedItem('u-gone')), findsOneWidget);

    await tapQa(tester, SettingsKeys.blockedUnblock('u-gone'));
    expect(qa(SettingsKeys.blockedEmpty), findsOneWidget);
    expect(find.text("Personne n'est masqué"), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('my reports lists the state of each report and pages on demand', (tester) async {
    await tallScreen(tester);
    server.reports = [
      {
        'id': 'r1',
        'target_type': 'photo',
        'target_id': 't1',
        'reason': 'spam',
        'comment': null,
        'status': 'open',
        'created_at': '2026-12-20T09:00:00Z',
        'resolved_at': null,
      },
      {
        'id': 'r2',
        'target_type': 'user',
        'target_id': 't2',
        'reason': 'harassment',
        'comment': 'x',
        'status': 'actioned',
        'created_at': '2026-12-01T09:00:00Z',
        'resolved_at': '2026-12-02T09:00:00Z',
      },
    ];
    server.reportsCursor = 'next';
    final app = appFor();
    await app.open(tester, '/settings/reports');

    expect(qa(SettingsKeys.reportsScreen), findsOneWidget);
    expect(
      find.descendant(of: qa(SettingsKeys.reportStatus('r1')), matching: find.text("En cours d'examen")),
      findsOneWidget,
    );
    expect(
      find.descendant(of: qa(SettingsKeys.reportStatus('r2')), matching: find.text('Traité')),
      findsOneWidget,
    );
    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Harcèlement, insulte, menace'), findsOneWidget);
    await tapQa(tester, SettingsKeys.reportsMore);
    expect(qa(SettingsKeys.reportsMore), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('my reports has empty, offline and error states', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings/reports');
    expect(qa(SettingsKeys.reportsEmpty), findsOneWidget);
    await disposeApp(tester);

    server.offline = true;
    await appFor().open(tester, '/settings/reports');
    expect(qa(SettingsKeys.reportsOffline), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('about opens the licence page and keeps the contact row', (tester) async {
    await tallScreen(tester);
    await appFor().open(tester, '/about');
    await tapQa(tester, SettingsKeys.aboutLicenses);
    expect(find.byType(LicensePage), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('about shows the support contact, not the privacy contact', (tester) async {
    await tallScreen(tester);
    server.reference = {
      'privacy_contact_email': 'privacy@example.test',
      'support_contact': 'support@example.test',
    };
    await appFor().open(tester, '/about');
    final row = find.descendant(
      of: qa(SettingsKeys.aboutSupportContact),
      matching: find.text('support@example.test'),
    );
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: qa(SettingsKeys.aboutVersion), matching: find.textContaining(RegExp(r'^Version \S+ \(\d+\)$'))),
      findsOneWidget,
    );
    expect(find.text('privacy@example.test'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('about exports the diagnostic journal as a text file without personal data', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/about');
    final journal = app.container(tester).read(diagnosticJournalProvider);
    await tester.runAsync(() async {
      await journal.record('image', 'enc-ArgumentError gallery ArgumentError /storage/emulated/0/DCIM/PRIVATE.jpg');
      await journal.record('sync', 'sync fail kind=network status=- code=-');
    });
    await tapQa(tester, SettingsKeys.diagnosticExport);
    final saver = app.container(tester).read(fileSaverProvider) as FakeFileSaver;
    expect(saver.saved.single, matches(RegExp(r'^sauvbusard-diagnostic-\d{8}-\d{4}\.txt$')));
    final text = utf8.decode(saver.lastBytes!);
    expect(text, contains('Version :'));
    expect(text, contains('Appareil : Appareil QA'));
    expect(text, contains('Langue : fr'));
    expect(text, contains('enc-ArgumentError gallery ArgumentError <chemin>'));
    expect(text, contains('sync fail kind=network'));
    expect(text, isNot(contains('PRIVATE')));
    expect(text, isNot(contains('obs_alice')));
    expect(qa('file.saved'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('about copies the diagnostic journal to the clipboard', (tester) async {
    await tallScreen(tester);
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final app = appFor();
    await app.open(tester, '/about');
    await tapQa(tester, SettingsKeys.diagnosticCopy);
    expect(copied, contains('journal de diagnostic'));
    expect(copied, contains('(aucune entrée)'));
    expect(qa(SettingsKeys.diagnosticCopied), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('about falls back to the privacy contact without a support contact', (tester) async {
    await tallScreen(tester);
    server.reference = {'privacy_contact_email': 'privacy@example.test'};
    await appFor().open(tester, '/about');
    expect(
      find.descendant(
        of: qa(SettingsKeys.aboutSupportContact),
        matching: find.text('privacy@example.test'),
      ),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('blocked users shows the offline state without a connection', (tester) async {
    await tallScreen(tester);
    server.offline = true;
    final app = appFor();
    await app.open(tester, '/settings/blocked');
    expect(qa(SettingsKeys.blockedOffline), findsOneWidget);
    expect(find.text('Disponible en ligne'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('security screen asks for a connection when offline', (tester) async {
    await tallScreen(tester);
    final app = appFor();
    await app.open(tester, '/settings');
    (app.container(tester).read(connectivityProvider) as FakeConnectivity).setOnline(false);
    app.container(tester).read(routerProvider).go('/settings/security');
    await settle(tester);
    expect(qa(SettingsKeys.securityOffline), findsOneWidget);
    expect(qa(SettingsKeys.mfaEnable), findsNothing);
    await disposeApp(tester);
  });
}
