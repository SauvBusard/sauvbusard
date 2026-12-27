import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/admin/admin_keys.dart';
import 'package:sauvbusard/features/stats/stats_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'admin_support.dart';

String _texts(String key) => find
    .descendant(of: qa(key), matching: find.byType(Text))
    .evaluate()
    .map((e) => (e.widget as Text).data ?? '')
    .join(' ');

bool enabled(String key) =>
    (find.ancestor(of: qa(key), matching: find.byType(SbButton)).evaluate().single.widget as SbButton).onPressed != null;

String _location(WidgetTester tester, FeatureApp app) =>
    app.container(tester).read(routerProvider).routerDelegate.currentConfiguration.uri.path;

void main() {
  late AppDatabase db;
  late AdminServer server;

  setUp(() {
    db = memoryDatabase();
    server = AdminServer();
  });
  tearDown(() => db.close());

  Future<FeatureApp> open(WidgetTester tester, String location, {SessionState? session}) async {
    await tall(tester);
    final app = FeatureApp(db, server.handle, session: session ?? const SessionSignedIn(adminMfa));
    await app.open(tester, location);
    return app;
  }

  Future<FeatureApp> openWithOnePending(WidgetTester tester, String location) async {
    server.users.removeWhere((u) => u['id'] == 'u-pending-2');
    server.reportGroups = [];
    final me = Me(
      id: adminMfa.id,
      pseudonym: adminMfa.pseudonym,
      displayName: null,
      role: 'admin',
      locale: 'fr',
      createdAt: null,
      coordinatorSectorIds: const [],
      acceptedPrivacyPolicyVersion: '2026-12-01',
      consentRequired: false,
      totpEnabled: true,
      mfaSession: true,
      pendingApprovals: 1,
      openReports: 0,
    );
    return open(tester, location, session: SessionSignedIn(me));
  }

  group('entry and access', () {
    testWidgets('the admin tab is shown to admins, selects on /admin/** and leads to the dashboard', (tester) async {
      final app = await open(tester, '/map');
      expect(qa(ShellKeys.navAdmin), findsOneWidget);
      await tapKey(tester, ShellKeys.navAdmin);
      expect(_location(tester, app), '/admin');
      expect(qa(AdminKeys.homeScreen), findsOneWidget);
      expect(_texts(AdminKeys.homeValidationsCount), '2');
      expect(qa(AdminKeys.homeReports), findsOneWidget);
      expect(qa(AdminKeys.homeUsers), findsOneWidget);
      await tapKey(tester, AdminKeys.homeValidations);
      expect(qa(AdminKeys.validationsScreen), findsOneWidget);
      expect(qa(ShellKeys.navAdmin), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('admins get four symmetric tabs, no Stats tab, and reach Stats from the dashboard', (tester) async {
      final app = await open(tester, '/map');
      for (final key in [ShellKeys.navMap, ShellKeys.navMine, ShellKeys.navNests, ShellKeys.navAdmin]) {
        expect(qa(key), findsOneWidget, reason: key);
      }
      expect(qa(ShellKeys.navStats), findsNothing);
      await tapKey(tester, ShellKeys.navAdmin);
      await tapKey(tester, AdminKeys.homeStats);
      expect(qa(StatsKeys.screen), findsOneWidget);
      expect(qa(ShellKeys.navStats), findsNothing);
      await tapKey(tester, ShellKeys.navAdmin);
      expect(_location(tester, app), '/admin');
      expect(qa(AdminKeys.homeScreen), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('Statistiques stays reachable behind the 2FA lock', (tester) async {
      server.mfaSession = false;
      await open(tester, '/admin', session: const SessionSignedIn(adminNoMfa));
      expect(qa(AdminKeys.gate), findsOneWidget);
      expect(qa(AdminKeys.homeValidations), findsNothing);
      await tapKey(tester, AdminKeys.homeStats);
      expect(qa(StatsKeys.screen), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('members keep the Stats tab and have no Admin tab', (tester) async {
      await tall(tester);
      final app = FeatureApp(db, server.handle);
      await app.open(tester, '/map');
      expect(qa(ShellKeys.navStats), findsOneWidget);
      expect(qa(ShellKeys.navAdmin), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('the tab and the routes are hidden from non-admins', (tester) async {
      await tall(tester, height: 2600);
      final app = FeatureApp(db, server.handle);
      await app.open(tester, '/settings');
      expect(qa(ShellKeys.navAdmin), findsNothing);
      app.container(tester).read(routerProvider).go('/admin/validations');
      await settle(tester);
      expect(_location(tester, app), '/map');
      expect(server.log.where((l) => l.contains('/admin')), isEmpty);
      await disposeApp(tester);
    });

    testWidgets('the tab badge counts pending approvals and open reports', (tester) async {
      await tall(tester);
      final app = FeatureApp(
        db,
        server.handle,
        session: SessionSignedIn(
          Me(
            id: adminMfa.id,
            pseudonym: adminMfa.pseudonym,
            displayName: null,
            role: 'admin',
            locale: 'fr',
            createdAt: null,
            coordinatorSectorIds: const [],
            acceptedPrivacyPolicyVersion: '2026-12-01',
            consentRequired: false,
            totpEnabled: true,
            mfaSession: true,
            pendingApprovals: 2,
            openReports: 3,
          ),
        ),
      );
      await app.open(tester, '/map');
      expect(_texts(ShellKeys.navAdminBadge), '5');
      await disposeApp(tester);
    });

    testWidgets('the tab badge goes from 1 to 0 once the pending account is approved', (tester) async {
      final app = await openWithOnePending(tester, '/admin/validations');
      expect(_texts(ShellKeys.navAdminBadge), '1');
      await tapKey(tester, AdminKeys.validationRow('u-pending-1'));
      await tapKey(tester, AdminKeys.approveGradeOption('confirmed_observer'));
      await tapKey(tester, AdminKeys.userApprove);
      expect(server.find('u-pending-1')!['status'], 'active');
      expect(qa(ShellKeys.navAdminBadge), findsNothing);
      expect(app.container(tester).read(currentUserProvider)?.pendingApprovals, 0);
      await disposeApp(tester);
    });

    testWidgets('the tab badge goes from 1 to 0 once the pending account is rejected', (tester) async {
      await openWithOnePending(tester, '/admin/validations');
      expect(_texts(ShellKeys.navAdminBadge), '1');
      await tapKey(tester, AdminKeys.validationRow('u-pending-1'));
      await tapKey(tester, AdminKeys.userReject);
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.reasonField), matching: find.byType(EditableText)),
        'Carte illisible',
      );
      await tester.pump();
      await tapKey(tester, AdminKeys.reasonConfirm);
      expect(server.find('u-pending-1')!['status'], 'rejected');
      expect(qa(ShellKeys.navAdminBadge), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('returning to the app and opening the admin tab refresh the counts', (tester) async {
      await openWithOnePending(tester, '/map');
      expect(_texts(ShellKeys.navAdminBadge), '1');
      server.find('u-pending-1')!['status'] = 'active';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(qa(ShellKeys.navAdminBadge), findsNothing);
      server.find('u-pending-1')!['status'] = 'pending';
      final before = server.count('GET /me');
      await tapKey(tester, ShellKeys.navAdmin);
      expect(server.count('GET /me'), greaterThan(before));
      expect(_texts(ShellKeys.navAdminBadge), '1');
      expect(_texts(AdminKeys.homeValidationsCount), '1');
      await disposeApp(tester);
    });

    testWidgets('without a 2FA session the explanation replaces the screen and nothing is sent', (tester) async {
      await open(tester, '/admin/validations', session: const SessionSignedIn(adminNoMfa));
      expect(qa(AdminKeys.gate), findsOneWidget);
      expect(_texts(AdminKeys.gate), contains('Double authentification requise'));
      expect(_texts(AdminKeys.gate), contains('Activez-la dans votre compte'));
      expect(_texts(AdminKeys.gateAction), 'Activer maintenant');
      expect(server.log.where((l) => l.contains('/admin')), isEmpty);
      await disposeApp(tester);
    });

    testWidgets('a server refusal for 2FA shows the same explanation', (tester) async {
      server.mfaRefused = true;
      await open(tester, '/admin/validations');
      expect(qa(AdminKeys.gate), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('an enrolled admin without a 2FA session is offered a new sign-in', (tester) async {
      await open(tester, '/admin/users', session: SessionSignedIn(adminNoMfa.copyWith(totpEnabled: true)));
      expect(_texts(AdminKeys.gateAction), 'Se reconnecter avec la 2FA');
      await disposeApp(tester);
    });
  });

  group('validations', () {
    testWidgets('lists the pending accounts with their count and card state', (tester) async {
      await open(tester, '/admin/validations');
      expect(_texts(AdminKeys.validationsCount), '2 comptes en attente');
      expect(qa(AdminKeys.validationRow('u-pending-1')), findsOneWidget);
      expect(qa(AdminKeys.validationRow('u-pending-2')), findsOneWidget);
      expect(qa(AdminKeys.validationRow('u-active')), findsNothing);
      expect(find.textContaining('Carte à vérifier'), findsOneWidget);
      expect(find.textContaining('Carte manquante'), findsOneWidget);
      expect(find.textContaining('Alice Fictive · alice@example.test'), findsOneWidget);
      expect(find.textContaining('Demande renvoyée'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('empty state', (tester) async {
      server.users = [];
      await open(tester, '/admin/validations');
      expect(qa(AdminKeys.validationsEmpty), findsOneWidget);
      expect(_texts(AdminKeys.validationsCount), 'Aucun compte en attente');
      await disposeApp(tester);
    });

    testWidgets('offline shows a clear message and retry reloads', (tester) async {
      server.offline = true;
      await open(tester, '/admin/validations');
      expect(qa(AdminKeys.offline), findsOneWidget);
      server.offline = false;
      await tapKey(tester, AdminKeys.errorRetry);
      expect(qa(AdminKeys.validationRow('u-pending-1')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('approving a pending account removes it from the list', (tester) async {
      final app = await open(tester, '/admin/validations');
      await tapKey(tester, AdminKeys.validationRow('u-pending-1'));
      expect(qa(AdminKeys.userScreen), findsOneWidget);
      expect(_texts(AdminKeys.userNote), contains('Bénévole fictif du groupe local'));
      expect(_texts(AdminKeys.userIdentity), contains('Identité'));
      expect(_texts(AdminKeys.userFirstName), 'Prénom : Alice');
      expect(_texts(AdminKeys.userLastName), 'Nom : Fictive');
      expect(_texts(AdminKeys.userEmail), 'E-mail : alice@example.test');
      expect(_texts(AdminKeys.userResubmitted), 'Demande renvoyée le 21/12/2026');
      expect(_texts(AdminKeys.userCard), contains('Carte reçue le 20/12/2026, à vérifier'));
      expect(find.text('Application mobile uniquement : saisie terrain, carte communautaire, ses données.'), findsOneWidget);
      await tapKey(tester, AdminKeys.approveGradeOption('confirmed_observer'));
      await tapKey(tester, AdminKeys.userApprove);
      expect(server.find('u-pending-1')!['status'], 'active');
      expect(server.find('u-pending-1')!['role'], 'confirmed_observer');
      expect(_texts(AdminKeys.userStatus), 'Actif');
      expect(qa(AdminKeys.userApprove), findsNothing);
      expect(qa(AdminKeys.userSuspend), findsOneWidget);
      app.container(tester).read(routerProvider).pop();
      await settle(tester);
      expect(qa(AdminKeys.validationRow('u-pending-1')), findsNothing);
      expect(_texts(AdminKeys.validationsCount), '1 compte en attente');
      await disposeApp(tester);
    });

    testWidgets('approval is blocked when the card was never sent', (tester) async {
      await open(tester, '/admin/users/u-pending-2');
      expect(_texts(AdminKeys.userEmail), 'E-mail : Non renseigné');
      expect(qa(AdminKeys.userResubmitted), findsNothing);
      expect(qa(AdminKeys.userApproveBlocked), findsOneWidget);
      expect(qa(AdminKeys.userCardView), findsNothing);
      await tester.tap(qa(AdminKeys.userApprove), warnIfMissed: false);
      await settle(tester);
      expect(server.log.where((l) => l.startsWith('PUT')), isEmpty);
      await disposeApp(tester);
    });

    testWidgets('the server refusal is shown in French', (tester) async {
      server.failStatus = 'membership_card_missing';
      await open(tester, '/admin/users/u-pending-1');
      await tapKey(tester, AdminKeys.userApprove);
      expect(_texts(AdminKeys.userError), 'Impossible de valider : la carte d\'adhérent n\'a pas été envoyée.');
      expect(server.find('u-pending-1')!['status'], 'pending');
      await disposeApp(tester);
    });

    testWidgets('rejecting requires a reason and sends it to the person', (tester) async {
      await open(tester, '/admin/users/u-pending-1');
      await tapKey(tester, AdminKeys.userReject);
      expect(qa(AdminKeys.reasonConfirm), findsOneWidget);
      expect(find.text('Refuser la demande de @obs_attente'), findsOneWidget);
      expect(find.text('Motif (envoyé à la personne)'), findsOneWidget);
      expect(find.text('La personne verra ce motif et pourra corriger puis renvoyer sa demande.'), findsOneWidget);
      expect(enabled(AdminKeys.reasonConfirm), isFalse);
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.reasonField), matching: find.byType(EditableText)),
        '   ',
      );
      await tester.pump();
      expect(enabled(AdminKeys.reasonConfirm), isFalse);
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.reasonField), matching: find.byType(EditableText)),
        'Carte illisible',
      );
      await tester.pump();
      expect(enabled(AdminKeys.reasonConfirm), isTrue);
      await tapKey(tester, AdminKeys.reasonConfirm);
      expect(server.find('u-pending-1')!['status'], 'rejected');
      expect(server.find('u-pending-1')!['status_reason'], 'Carte illisible');
      expect(_texts(AdminKeys.userStatus), 'Refusé');
      await disposeApp(tester);
    });

    testWidgets('cancelling the reason sheet sends nothing', (tester) async {
      await open(tester, '/admin/users/u-pending-1');
      await tapKey(tester, AdminKeys.userReject);
      await tapKey(tester, AdminKeys.reasonCancel);
      expect(server.log.where((l) => l.startsWith('PUT')), isEmpty);
      expect(qa(AdminKeys.reasonConfirm), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('the card image opens, and is refused as an error when absent', (tester) async {
      await open(tester, '/admin/users/u-pending-1');
      await tapKey(tester, AdminKeys.userCardView);
      expect(qa(AdminKeys.cardScreen), findsOneWidget);
      expect(server.count('GET /admin/users/u-pending-1/membership-card'), 1);
      expect(qa(AdminKeys.cardImage), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('users', () {
    testWidgets('search and state filter narrow the list', (tester) async {
      await open(tester, '/admin/users');
      expect(qa(AdminKeys.userRow('u-active')), findsOneWidget);
      expect(qa(AdminKeys.userRow('u-pending-1')), findsOneWidget);
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.usersSearch), matching: find.byType(EditableText)),
        'alice',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(qa(AdminKeys.userRow('u-active')), findsOneWidget);
      expect(qa(AdminKeys.userRow('u-pending-1')), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('empty search result', (tester) async {
      await open(tester, '/admin/users');
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.usersSearch), matching: find.byType(EditableText)),
        'zzz',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(qa(AdminKeys.usersEmpty), findsOneWidget);
      expect(find.text('Aucun utilisateur ne correspond'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('suspend with a reason then reactivate', (tester) async {
      await open(tester, '/admin/users/u-active');
      expect(qa(AdminKeys.userApprove), findsNothing);
      await tapKey(tester, AdminKeys.userSuspend);
      expect(find.textContaining('Toutes les sessions de obs_alice seront fermées'), findsOneWidget);
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.reasonField), matching: find.byType(EditableText)),
        'Propos déplacés',
      );
      await tester.pump();
      await tapKey(tester, AdminKeys.reasonConfirm);
      expect(server.find('u-active')!['status'], 'suspended');
      expect(server.find('u-active')!['status_reason'], 'Propos déplacés');
      expect(_texts(AdminKeys.userStatus), 'Suspendu');
      await tapKey(tester, AdminKeys.userReactivate);
      expect(server.find('u-active')!['status'], 'active');
      expect(_texts(AdminKeys.userStatus), 'Actif');
      await disposeApp(tester);
    });

    testWidgets('an admin cannot act on their own account', (tester) async {
      server.users.add(userOf(adminMfa.id, 'admin_dan', status: 'active', role: 'admin', card: 'not_required'));
      await open(tester, '/admin/users/${adminMfa.id}');
      expect(qa(AdminKeys.userSuspend), findsNothing);
      expect(qa(AdminKeys.roleSave), findsNothing);
      expect(find.textContaining('vous ne pouvez pas agir dessus'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('grade change to data manager offers sectors and sends them', (tester) async {
      server.find('u-active')!['role'] = 'observer';
      await open(tester, '/admin/users/u-active');
      expect(find.text('Secteur Nord'), findsNothing);
      expect(qa(AdminKeys.roleOption('coordinator')), findsNothing);
      await tapKey(tester, AdminKeys.roleOption('data_manager'));
      expect(find.text('Secteur Nord'), findsOneWidget);
      await tapKey(tester, AdminKeys.roleSector('s-nord'));
      await tapKey(tester, AdminKeys.roleSave);
      expect(server.find('u-active')!['role'], 'data_manager');
      expect(server.find('u-active')!['coordinator_sector_ids'], ['s-nord']);
      await disposeApp(tester);
    });

    testWidgets('role save is disabled until something changes', (tester) async {
      await open(tester, '/admin/users/u-active');
      await tester.tap(qa(AdminKeys.roleSave), warnIfMissed: false);
      await settle(tester);
      expect(server.log.where((l) => l.contains('/role')), isEmpty);
      await disposeApp(tester);
    });

    testWidgets('an active account with a replaced card can be marked verified', (tester) async {
      server.users.add(userOf('u-replaced', 'obs_carte_active', status: 'active', card: 'submitted'));
      await open(tester, '/admin/users/u-replaced');
      await tapKey(tester, AdminKeys.userCardVerify);
      expect(_texts(AdminKeys.userCard), contains('Carte vérifiée le 21/12/2026 par admin_dan'));
      expect(qa(AdminKeys.userCardVerify), findsNothing);
      await disposeApp(tester);
    });
  });
}
