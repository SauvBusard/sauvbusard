import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/push/push_controller.dart';
import 'package:sauvbusard/core/push/push_platform.dart';
import 'package:sauvbusard/features/admin/admin_keys.dart';
import 'package:sauvbusard/features/notifications/notifications_keys.dart';

import '../../core/push/push_support.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../admin/admin_support.dart' show adminMfa, adminNoMfa, tall;
import '../settings/settings_support.dart' show tapQa;

String _texts(String key) => find
    .descendant(of: qa(key), matching: find.byType(Text))
    .evaluate()
    .map((e) => (e.widget as Text).data ?? '')
    .join(' ');

void main() {
  late AppDatabase db;
  late PushServer server;
  late FakePushPlatform push;

  setUp(() {
    db = memoryDatabase();
    server = PushServer()..me = adminMfa;
    push = FakePushPlatform();
  });
  tearDown(() => db.close());

  Future<FeatureApp> open(
    WidgetTester tester,
    String location, {
    SessionState session = const SessionSignedIn(adminMfa),
  }) async {
    await tall(tester, height: 2400);
    final app = FeatureApp(
      db,
      server.handle,
      session: session,
      extra: [pushPlatformProvider.overrideWithValue(push)],
    );
    await app.open(tester, location);
    return app;
  }

  Future<void> enterText(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.descendant(of: qa(key), matching: find.byType(EditableText)), text);
    await tester.pump();
  }

  group('invitation', () {
    testWidgets('is shown on the map and enabling registers the phone', (tester) async {
      final app = await open(tester, '/map');
      expect(qa(NotificationsKeys.invite), findsOneWidget);

      await tapQa(tester, NotificationsKeys.inviteEnable);
      await settle(tester);

      expect(qa(NotificationsKeys.invite), findsNothing);
      expect(push.permissionRequests, 1);
      expect(server.devices, hasLength(1));
      expect(app.container(tester).read(pushControllerProvider).status, PushStatus.active);
      await disposeApp(tester);
    });

    testWidgets('dismissing hides it for good', (tester) async {
      await open(tester, '/map');
      await tapQa(tester, NotificationsKeys.inviteDismiss);
      await settle(tester);

      expect(qa(NotificationsKeys.invite), findsNothing);
      expect(push.permissionRequests, 0);
      expect(await tester.runAsync(() => db.kvDao.pref('push.invite.${adminMfa.id}')), 'dismissed');
      await disposeApp(tester);
    });

    testWidgets('is not shown outside the map', (tester) async {
      await open(tester, '/mine');
      expect(qa(NotificationsKeys.invite), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('is not shown when the phone cannot receive notifications', (tester) async {
      push.isAvailable = false;
      await open(tester, '/map');
      expect(qa(NotificationsKeys.invite), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('is shown to an observer too', (tester) async {
      await open(tester, '/map', session: const SessionSignedIn(testUser));
      expect(qa(NotificationsKeys.invite), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('member messages', () {
    const id = '018f0000-0000-7000-8000-00000000aa01';

    testWidgets('a deep link opens the message', (tester) async {
      server.inbox.add({
        'id': id,
        'title': 'Réunion de printemps',
        'body': 'Rendez-vous samedi.',
        'created_at': '2026-12-24T09:00:00Z',
      });
      await open(tester, '/settings/messages/$id');
      expect(_texts(NotificationsKeys.messageTitle), 'Réunion de printemps');
      expect(_texts(NotificationsKeys.messageBody), 'Rendez-vous samedi.');
      await disposeApp(tester);
    });

    testWidgets('an unknown or expired message says so', (tester) async {
      await open(tester, '/settings/messages/$id');
      expect(qa(NotificationsKeys.messageScreen), findsOneWidget);
      expect(qa(NotificationsKeys.messageTitle), findsNothing);
      expect(find.textContaining('n\'existe plus'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('admin messages', () {
    String locationOf(WidgetTester tester, FeatureApp app) =>
        app.container(tester).read(routerProvider).routerDelegate.currentConfiguration.uri.path;

    testWidgets('the admin home leads to the history', (tester) async {
      server.sent.add({
        'id': '018f0000-0000-7000-8000-00000000bb01',
        'title': 'Rappel',
        'body': 'Pensez à saisir vos observations.',
        'audience': 'grades',
        'grades': ['admin', 'data_manager'],
        'author_id': null,
        'author_pseudonym': null,
        'created_at': '2026-12-24T09:00:00Z',
        'status': 'interrupted',
        'targeted_accounts': 5,
        'devices_targeted': 4,
        'devices_delivered': 3,
        'devices_failed': 1,
        'completed_at': null,
      });
      await open(tester, '/admin');
      await tapQa(tester, NotificationsKeys.adminEntry);
      await settle(tester);

      expect(qa(NotificationsKeys.adminScreen), findsOneWidget);
      final row = NotificationsKeys.adminRow('018f0000-0000-7000-8000-00000000bb01');
      expect(_texts(row), allOf(contains('Rappel'), contains('Compte supprimé'), contains('Administrateur')));
      expect(_texts(NotificationsKeys.adminRowCounts('018f0000-0000-7000-8000-00000000bb01')),
          '5 comptes, 4 appareils visés, 3 remis, 1 en échec');
      expect(find.text('Interrompu'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('an empty history shows the empty state', (tester) async {
      await open(tester, '/admin/messages');
      expect(qa(NotificationsKeys.adminEmpty), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('compose, preview, confirm and send', (tester) async {
      final app = await open(tester, '/admin/messages');
      await tapQa(tester, NotificationsKeys.adminNew);
      await settle(tester);

      await enterText(tester, NotificationsKeys.formTitle, ' Rappel ');
      await enterText(tester, NotificationsKeys.formBody, 'Pensez à saisir vos observations.');
      await tapQa(tester, NotificationsKeys.formAudience('admin'));
      await tapQa(tester, NotificationsKeys.formPreview);
      await settle(tester);

      expect(qa(NotificationsKeys.previewSheet), findsOneWidget);
      expect(_texts(NotificationsKeys.previewCounts), contains('12 comptes (7 appareils)'));
      expect(server.posted.single, {'audience': 'grades', 'grades': ['admin']});

      await tapQa(tester, NotificationsKeys.previewSend);
      await settle(tester);

      expect(server.sent, hasLength(1));
      expect(server.sent.single['title'], 'Rappel');
      expect(server.sent.single['grades'], ['admin']);
      expect(locationOf(tester, app), '/admin/messages');
      expect(qa(NotificationsKeys.adminRow(server.sent.single['id'] as String)), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('cancelling the preview sends nothing', (tester) async {
      await open(tester, '/admin/messages/new');
      await enterText(tester, NotificationsKeys.formTitle, 'Rappel');
      await enterText(tester, NotificationsKeys.formBody, 'Texte');
      await tapQa(tester, NotificationsKeys.formPreview);
      await settle(tester);
      await tapQa(tester, NotificationsKeys.previewCancel);
      await settle(tester);

      expect(server.sent, isEmpty);
      expect(qa(NotificationsKeys.previewSheet), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('the preview needs a title and a text', (tester) async {
      await open(tester, '/admin/messages/new');
      await tapQa(tester, NotificationsKeys.formPreview);
      await settle(tester);
      expect(server.posted, isEmpty);
      await disposeApp(tester);
    });

    for (final (status, code, text) in [
      (409, 'notification_duplicate', 'déjà été envoyé'),
      (429, 'rate_limited', 'Patientez une minute'),
      (422, 'validation', '60 caractères'),
    ]) {
      testWidgets('server $code is explained and a retry keeps the same id', (tester) async {
        server.failSend = (status: status, code: code);
        await open(tester, '/admin/messages/new');
        await enterText(tester, NotificationsKeys.formTitle, 'Rappel');
        await enterText(tester, NotificationsKeys.formBody, 'Texte');
        await tapQa(tester, NotificationsKeys.formPreview);
        await settle(tester);
        await tapQa(tester, NotificationsKeys.previewSend);
        await settle(tester);
        expect(_texts(NotificationsKeys.adminError), contains(text));

        await tapQa(tester, NotificationsKeys.formPreview);
        await settle(tester);
        await tapQa(tester, NotificationsKeys.previewSend);
        await settle(tester);
        final ids = [
          for (final p in server.posted)
            if (p.containsKey('id')) p['id'],
        ];
        expect(ids, hasLength(2));
        expect(ids.first, ids.last);

        await enterText(tester, NotificationsKeys.formBody, 'Autre texte');
        await tapQa(tester, NotificationsKeys.formPreview);
        await settle(tester);
        await tapQa(tester, NotificationsKeys.previewSend);
        await settle(tester);
        final third = server.posted.last['id'];
        expect(third, isNot(ids.first));
        await disposeApp(tester);
      });
    }

    testWidgets('without a 2FA session the history shows the gate', (tester) async {
      server.me = adminNoMfa;
      await open(tester, '/admin/messages', session: const SessionSignedIn(adminNoMfa));
      expect(qa(AdminKeys.gate), findsOneWidget);
      await disposeApp(tester);
    });
  });
}
