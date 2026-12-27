import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/admin/admin_keys.dart';
import 'package:sauvbusard/features/admin/admin_repository.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'admin_support.dart';

String _texts(String key) => find
    .descendant(of: qa(key), matching: find.byType(Text))
    .evaluate()
    .map((e) => (e.widget as Text).data ?? '')
    .join(' ');

bool _enabled(String key) =>
    (find.ancestor(of: qa(key), matching: find.byType(SbButton)).evaluate().single.widget
            as SbButton)
        .onPressed !=
    null;

String _group(String type, String id) => AdminKeys.reportGroup(type, id);

void main() {
  late AppDatabase db;
  late AdminServer server;

  setUp(() {
    db = memoryDatabase();
    server = AdminServer();
  });
  tearDown(() => db.close());

  Future<FeatureApp> open(WidgetTester tester, String location, {SessionState? session}) async {
    await tall(tester, height: 2400);
    final app = FeatureApp(
      db,
      server.handle,
      session: session ?? SessionSignedIn(adminMfa.copyWith()),
      extra: [clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 23, 10)))],
    );
    await app.open(tester, location);
    return app;
  }

  Future<FeatureApp> openDetail(WidgetTester tester, String type, String id) async {
    final app = await open(tester, '/admin/reports');
    await tapKey(tester, _group(type, id));
    expect(qa(AdminKeys.reportDetail), findsOneWidget);
    return app;
  }

  Map<String, Object?> lastResolveBody() =>
      server.bodies.whereType<Map>().lastWhere((b) => b.containsKey('decision')).cast();

  group('list', () {
    testWidgets('the home row opens the screen and lists open groups, oldest first', (
      tester,
    ) async {
      await open(tester, '/admin');
      expect(_texts(AdminKeys.homeReports), contains('4 signalements ouverts'));
      await tapKey(tester, AdminKeys.homeReports);
      expect(qa(AdminKeys.reportsScreen), findsOneWidget);
      expect(server.count('GET /admin/reports'), 1);
      for (final key in [
        _group('photo', 'ph-1'),
        _group('observation', 'ob-1'),
        _group('user', 'u-bruno'),
        _group('nest', 'ne-1'),
      ]) {
        expect(qa(key), findsOneWidget, reason: key);
      }
      expect(qa(_group('observation', 'ob-2')), findsNothing);
      expect(qa(_group('video', 'vi-1')), findsNothing);
      final photo = _texts(_group('photo', 'ph-1'));
      expect(photo, contains('Photo de busard'));
      expect(photo, contains('Photo · Auteur : obs_bruno'));
      expect(photo, contains('3 signalements · depuis 3 j, en retard'));
      expect(photo, contains('En cours d\'examen'));
      expect(_texts(_group('observation', 'ob-1')), isNot(contains('En cours d\'examen')));
      final observation = _texts(_group('observation', 'ob-1'));
      expect(observation, contains('1 signalement · depuis 2 h'));
      expect(observation, isNot(contains('en retard')));
      expect(_texts(_group('user', 'u-bruno')), contains('Profil · Profil signalé'));
      expect(_texts(_group('user', 'u-bruno')), contains('depuis 26 h, en retard'));
      expect(_texts(_group('nest', 'ne-1')), contains('Auteur : compte supprimé'));
      await disposeApp(tester);
    });

    testWidgets('handled groups sit behind the state filter with their decision', (tester) async {
      await open(tester, '/admin/reports');
      await tapKey(tester, '${AdminKeys.reportsFilter}.option.dismissed');
      expect(server.log.where((l) => l == 'GET /admin/reports').length, 2);
      expect(qa(_group('observation', 'ob-2')), findsOneWidget);
      expect(qa(_group('photo', 'ph-1')), findsNothing);
      expect(_texts(AdminKeys.reportState('observation', 'ob-2')), 'Sans suite');
      expect(_texts(_group('observation', 'ob-2')), contains('Classé sans suite, le 22/12/2026'));
      await tapKey(tester, '${AdminKeys.reportsFilter}.option.actioned');
      expect(qa(_group('video', 'vi-1')), findsOneWidget);
      expect(_texts(AdminKeys.reportState('video', 'vi-1')), 'Mesure prise');
      expect(
        _texts(_group('video', 'vi-1')),
        contains('Mis en corbeille et auteur suspendu, le 22/12/2026'),
      );
      await tapKey(tester, '${AdminKeys.reportsFilter}.option.open');
      expect(qa(_group('photo', 'ph-1')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('empty states differ between open and handled', (tester) async {
      server.reportGroups = [];
      await open(tester, '/admin/reports');
      expect(qa(AdminKeys.reportsEmpty), findsOneWidget);
      expect(find.text('Aucun signalement ouvert'), findsOneWidget);
      await tapKey(tester, '${AdminKeys.reportsFilter}.option.actioned');
      expect(find.text('Aucun signalement dans cet état'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a next page is requested on demand', (tester) async {
      server.nextCursor = 'c2';
      final app = await open(tester, '/admin/reports');
      expect(qa(AdminKeys.reportsMore), findsOneWidget);
      await tapKey(tester, AdminKeys.reportsMore);
      expect(app.requestsTo('/admin/reports').last.uri.queryParameters['cursor'], 'c2');
      expect(qa(AdminKeys.reportsMore), findsNothing);
      expect(qa(_group('photo', 'ph-1')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('offline shows the connection message and retry reloads', (tester) async {
      server.offline = true;
      await open(tester, '/admin/reports');
      expect(qa(AdminKeys.offline), findsOneWidget);
      server.offline = false;
      await tapKey(tester, AdminKeys.errorRetry);
      expect(qa(_group('photo', 'ph-1')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('without a 2FA session nothing is requested', (tester) async {
      await open(tester, '/admin/reports', session: const SessionSignedIn(adminNoMfa));
      expect(qa(AdminKeys.gate), findsOneWidget);
      expect(server.log.where((l) => l.contains('/admin')), isEmpty);
      await disposeApp(tester);
    });

    testWidgets('a detail address without its group falls back to the list', (tester) async {
      await open(tester, '/admin/reports/photo/ph-1');
      expect(qa(AdminKeys.reportsScreen), findsOneWidget);
      expect(qa(AdminKeys.reportDetail), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('the map has no admin banner; the Admin tab badge leads to the reports', (tester) async {
      await tall(tester, height: 2400);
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
            openReports: 4,
          ),
        ),
      );
      await app.open(tester, '/map');
      expect(find.textContaining('signalement'), findsNothing);
      expect(qa(ShellKeys.navAdminBadge), findsOneWidget);
      await tapKey(tester, ShellKeys.navAdmin);
      await tapKey(tester, AdminKeys.homeReports);
      expect(qa(AdminKeys.reportsScreen), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('detail', () {
    testWidgets('lists every report with reporter, reason, comment and date', (tester) async {
      await openDetail(tester, 'photo', 'ph-1');
      final reporters = _texts(AdminKeys.reportReporters('photo', 'ph-1'));
      expect(reporters, contains('obs_temoin1 · Contenu choquant ou inapproprié'));
      expect(reporters, contains('obs_temoin2 · Contenu choquant ou inapproprié'));
      expect(reporters, contains('obs_alice · Publicité, hors sujet'));
      expect(reporters, contains('Hors sujet'));
      expect(reporters, contains('22/12/2026 09:00'));
      expect(find.text('Signalements (3)'), findsOneWidget);
      expect(_texts(AdminKeys.reportAge('photo', 'ph-1')), 'depuis 3 j, en retard');
      expect(qa(AdminKeys.reportUnderReview('photo', 'ph-1')), findsOneWidget);
      expect(
        find.textContaining('mis en retrait automatiquement à 3 signalements'),
        findsOneWidget,
      );
      expect(qa(AdminKeys.reportPreview), findsOneWidget);
      expect(_texts(AdminKeys.reportReason), contains('Contenu choquant ou inapproprié'));
      await disposeApp(tester);
    });

    testWidgets('a deleted reporter and a deleted author are named as such', (tester) async {
      await openDetail(tester, 'nest', 'ne-1');
      expect(_texts(AdminKeys.reportReporters('nest', 'ne-1')), contains('compte supprimé'));
      expect(find.text('Auteur : compte supprimé'), findsOneWidget);
      expect(_enabled(AdminKeys.reportDismiss('nest', 'ne-1')), isTrue);
      expect(_enabled(AdminKeys.reportTrash('nest', 'ne-1')), isTrue);
      expect(_enabled(AdminKeys.reportSuspend('nest', 'ne-1')), isFalse);
      expect(_enabled(AdminKeys.reportTrashSuspend('nest', 'ne-1')), isFalse);
      expect(find.text('Auteur inconnu : aucune suspension possible.'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a profile cannot be trashed', (tester) async {
      await openDetail(tester, 'user', 'u-bruno');
      expect(find.text('Profil signalé'), findsOneWidget);
      expect(_texts(AdminKeys.reportReason), contains('Autre'));
      expect(_texts(AdminKeys.reportReporters('user', 'u-bruno')), contains('Messages répétés'));
      expect(_enabled(AdminKeys.reportDismiss('user', 'u-bruno')), isTrue);
      expect(_enabled(AdminKeys.reportTrash('user', 'u-bruno')), isFalse);
      expect(_enabled(AdminKeys.reportSuspend('user', 'u-bruno')), isTrue);
      expect(_enabled(AdminKeys.reportTrashSuspend('user', 'u-bruno')), isFalse);
      expect(find.text('Un profil ne se met pas en corbeille.'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a handled group shows its resolution and no decision', (tester) async {
      await open(tester, '/admin/reports');
      await tapKey(tester, '${AdminKeys.reportsFilter}.option.actioned');
      await tapKey(tester, _group('video', 'vi-1'));
      expect(qa(AdminKeys.reportDetail), findsOneWidget);
      expect(
        _texts(AdminKeys.reportResolution('video', 'vi-1')),
        'Mis en corbeille et auteur suspendu, le 22/12/2026',
      );
      expect(_texts(AdminKeys.reportState('video', 'vi-1')), 'Mesure prise');
      expect(qa(AdminKeys.reportDismiss('video', 'vi-1')), findsNothing);
      expect(qa(AdminKeys.reportNote), findsNothing);
      await disposeApp(tester);
    });
  });

  group('decision', () {
    testWidgets('dismissing sends the note, closes the group and refreshes the count', (
      tester,
    ) async {
      final app = await openDetail(tester, 'observation', 'ob-1');
      await tester.enterText(
        find.descendant(of: qa(AdminKeys.reportNote), matching: find.byType(EditableText)),
        'Doublon vérifié',
      );
      await tester.pump();
      await tapKey(tester, AdminKeys.reportDismiss('observation', 'ob-1'));
      expect(find.text('Classer sans suite'), findsOneWidget);
      expect(
        find.textContaining(
          'Les signalements seront clos sans suite. L\'observation redevient visible',
        ),
        findsOneWidget,
      );
      await tapKey(tester, AdminKeys.reportConfirm);
      expect(lastResolveBody(), {
        'target_type': 'observation',
        'target_id': 'ob-1',
        'decision': 'dismiss',
        'reason': 'false_data',
        'note': 'Doublon vérifié',
      });
      expect(qa(AdminKeys.reportsScreen), findsOneWidget);
      expect(qa(AdminKeys.reportDetail), findsNothing);
      expect(qa(_group('observation', 'ob-1')), findsNothing);
      expect(qa(AdminKeys.reportsToast), findsOneWidget);
      expect(find.text('Signalements classés sans suite.'), findsOneWidget);
      expect(server.count('GET /me'), 1);
      expect(app.container(tester).read(currentUserProvider)?.openReports, 3);
      await disposeApp(tester);
    });

    testWidgets('cancelling the confirmation sends nothing', (tester) async {
      await openDetail(tester, 'photo', 'ph-1');
      await tapKey(tester, AdminKeys.reportTrash('photo', 'ph-1'));
      expect(
        find.textContaining(
          'La photo passera en corbeille, restaurable par un administrateur seulement',
        ),
        findsOneWidget,
      );
      await tapKey(tester, AdminKeys.reportCancel);
      expect(server.log.where((l) => l.startsWith('POST')), isEmpty);
      expect(qa(AdminKeys.reportDetail), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('trash and suspend with another reason', (tester) async {
      await openDetail(tester, 'photo', 'ph-1');
      await tapKey(tester, AdminKeys.reportReason);
      await tapKey(tester, '${AdminKeys.reportReason}.option.harassment');
      expect(_texts(AdminKeys.reportReason), contains('Harcèlement, insulte, menace'));
      await tapKey(tester, AdminKeys.reportTrashSuspend('photo', 'ph-1'));
      expect(
        find.textContaining('La photo passera en corbeille et obs_bruno sera suspendu.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('obs_bruno verra le motif « harcèlement, insulte, menace »'),
        findsOneWidget,
      );
      await tapKey(tester, AdminKeys.reportConfirm);
      final body = lastResolveBody();
      expect(body['decision'], 'trash_and_suspend');
      expect(body['reason'], 'harassment');
      expect(body['note'], isNull);
      expect(find.text('La photo est en corbeille et obs_bruno est suspendu.'), findsOneWidget);
      expect(server.reportGroups.first['status'], 'actioned');
      await disposeApp(tester);
    });

    testWidgets('suspending a profile', (tester) async {
      await openDetail(tester, 'user', 'u-bruno');
      await tapKey(tester, AdminKeys.reportSuspend('user', 'u-bruno'));
      expect(
        find.textContaining('obs_bruno sera suspendu et ne pourra plus se connecter.'),
        findsOneWidget,
      );
      expect(find.textContaining('le contenu reste en place'), findsNothing);
      await tapKey(tester, AdminKeys.reportConfirm);
      expect(lastResolveBody()['decision'], 'suspend');
      expect(find.text('obs_bruno est suspendu.'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a refusal stays on the detail with its message', (tester) async {
      server.resolveFails = true;
      await openDetail(tester, 'observation', 'ob-1');
      await tapKey(tester, AdminKeys.reportDismiss('observation', 'ob-1'));
      await tapKey(tester, AdminKeys.reportConfirm);
      expect(qa(AdminKeys.reportDetail), findsOneWidget);
      expect(qa(AdminKeys.reportError), findsOneWidget);
      expect(_texts(AdminKeys.reportError), contains('déjà été traité'));
      expect(_enabled(AdminKeys.reportDismiss('observation', 'ob-1')), isTrue);
      await disposeApp(tester);
    });
  });

  group('repository', () {
    testWidgets('parses groups and posts a decision', (tester) async {
      final app = await open(tester, '/admin');
      final repo = app.container(tester).read(adminRepositoryProvider);
      final page = await tester.runAsync(() => repo.reports(status: 'open'));
      expect(page!.items.length, 4);
      final photo = page.items.first;
      expect(photo.targetType, 'photo');
      expect(photo.reports.length, 3);
      expect(photo.reports.first.reporterPseudonym, 'obs_temoin1');
      expect(photo.underReview, isTrue);
      expect(photo.dominantReason, 'inappropriate');
      expect(photo.canTrash && photo.canSuspend, isTrue);
      expect(page.items.last.targetAuthorId, isNull);
      expect(page.items.last.reports.single.reporterPseudonym, isNull);
      expect(page.nextCursor, isNull);
      expect(app.requestsTo('/admin/reports').first.uri.queryParameters['status'], 'open');
      final closed = await tester.runAsync(() => repo.reports(status: 'actioned'));
      expect(closed!.items.single.decision, 'trash_and_suspend');
      expect(closed.items.single.isOpen, isFalse);
      expect(closed.items.single.canTrash, isFalse);
      final resolved = await tester.runAsync(
        () => repo.resolveReports(photo, decision: 'dismiss', reason: 'spam', note: ''),
      );
      expect(resolved!.status, 'dismissed');
      expect(lastResolveBody()['note'], isNull);
      await disposeApp(tester);
    });
  });
}
