import 'dart:ui' show Size;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/daos.dart' show OutboxEntity;
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../map/map_test_support.dart';

const _id = 'NEST_UNDO';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

Me _me(String role, List<String> sectors) => Me(
  id: testUser.id,
  pseudonym: testUser.pseudonym,
  displayName: null,
  role: role,
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: sectors,
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester, {
    required String author,
    Me? me,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await db.into(db.nests).insert(
          NestsCompanion.insert(
            id: _id,
            createdAt: DateTime.parse('2026-06-01T08:00:00Z'),
            updatedAt: DateTime.parse('2026-06-02T08:00:00Z'),
            species: 'pygargus',
            seasonYear: 2026,
            sheetType: 'NID',
            nestType: 'birth',
            status: 'located',
            lat: 48.69,
            lon: 6.18,
            authorId: Value(author),
            authorPseudonym: const Value('obs_alice'),
            sectorId: const Value('S1'),
          ),
        );
    await tester.pumpWidget(
      appWith(db, _offline, session: SessionSignedIn(me ?? testUser)),
    );
    await settle(tester);
    GoRouter.of(tester.element(qa('shell.nav.nests'))).push('/nests/$_id');
    await settle(tester);
  }

  Future<String> statusAfterTransition(WidgetTester tester) async {
    await tapKey(tester, NestsKeys.transition('marked'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    expect(find.text('Statut passé à « Nid jalonné »'), findsOneWidget);
    return (await db.nestsDao.nestById(_id))!.status;
  }

  testWidgets('undo restores the previous status while the change is still unsent', (tester) async {
    await open(tester, author: testUser.id);
    expect(await statusAfterTransition(tester), 'marked');
    await tapKey(tester, NestsKeys.undo);
    await settle(tester);
    expect((await db.nestsDao.nestById(_id))!.status, 'located');
    await disposeApp(tester);
  });

  testWidgets('undo of an author refuses once the change has been sent', (tester) async {
    await open(tester, author: testUser.id);
    expect(await statusAfterTransition(tester), 'marked');
    await db.outboxDao.remove(OutboxEntity.nest, _id);
    await tapKey(tester, NestsKeys.undo);
    await settle(tester);
    expect((await db.nestsDao.nestById(_id))!.status, 'marked');
    expect(
      find.text(
        'Déjà envoyé : demandez au responsable de secteur de corriger le statut.',
      ),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('a sector manager can still undo after the change was sent', (tester) async {
    await open(
      tester,
      author: 'someone_else',
      me: _me('coordinator', const ['S1']),
    );
    expect(await statusAfterTransition(tester), 'marked');
    await db.outboxDao.remove(OutboxEntity.nest, _id);
    await tapKey(tester, NestsKeys.undo);
    await settle(tester);
    expect((await db.nestsDao.nestById(_id))!.status, 'located');
    await disposeApp(tester);
  });
}
