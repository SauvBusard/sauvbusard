import 'dart:ui' show Size;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sauvbusard/core/db/daos.dart' show OutboxEntity;
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../map/map_test_support.dart';

const _id = 'NEST_STATES';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(
    WidgetTester tester, {
    String status = 'protected',
    String? syncError,
    List<Override> extra = const [],
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 3000));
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
            status: status,
            lat: 48.69,
            lon: 6.18,
            authorId: const Value('me'),
            authorPseudonym: const Value('obs_alice'),
            syncError: Value(syncError),
          ),
        );
    await tester.pumpWidget(appWith(db, _offline, extra: extra));
    await settle(tester);
    GoRouter.of(tester.element(qa('shell.nav.nests'))).push('/nests/$_id');
    await settle(tester);
  }

  testWidgets('a failed nest reads as closed, not as complete', (tester) async {
    await open(tester, status: 'failed');
    expect(
      find.text('Fiche close après l\'échec : rien d\'autre à faire.'),
      findsOneWidget,
    );
    expect(find.textContaining('complète'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('a pending nest shows the calm pill and a sync error is plain French', (tester) async {
    await db.outboxDao.enqueue(OutboxEntity.nest, _id, DateTime.now().toUtc());
    await open(tester, syncError: 'Invalid status transition');
    await reveal(tester, NestsKeys.detailPending);
    expect(qa(NestsKeys.detailPending), findsOneWidget);
    expect(find.textContaining('Ce changement de statut n\'est pas permis.'), findsOneWidget);
    expect(find.text('Code : Invalid status transition'), findsOneWidget);
    expect(find.textContaining('Non envoyée : Invalid'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('the next step comes before the timeline and the map, with a directions button', (tester) async {
    final recorder = RecordingExternalNavigator();
    await open(
      tester,
      extra: [externalNavigatorProvider.overrideWithValue(recorder)],
    );
    final next = tester.getTopLeft(qa(NestsKeys.detailNextStep)).dy;
    final timeline = tester.getTopLeft(qa(NestsKeys.detailLifecycle)).dy;
    final map = tester.getTopLeft(qa(NestsKeys.detailMap)).dy;
    expect(next, lessThan(timeline));
    expect(timeline, lessThan(map));
    expect(recorder.opened, isEmpty);
    await tapKey(tester, NestsKeys.detailDirections);
    expect(recorder.opened, hasLength(1));
    expect(recorder.last.toString(), contains('48.69000,6.18000'));
    await disposeApp(tester);
  });

  testWidgets('a visit without counts is spoken as not counted', (tester) async {
    final handle = tester.ensureSemantics();
    await db.into(db.nestVisits).insert(
          NestVisitsCompanion.insert(
            id: 'V1',
            nestId: _id,
            visitedAt: DateTime.parse('2026-06-10T08:00:00Z'),
            createdAt: DateTime.parse('2026-06-10T08:00:00Z'),
            updatedAt: DateTime.parse('2026-06-10T08:00:00Z'),
          ),
        );
    await open(tester);
    await reveal(tester, NestsKeys.visit(0));
    final label = tester.getSemantics(qa(NestsKeys.visit(0))).label;
    expect(label, contains('œufs non comptés'));
    expect(label, contains('poussins non comptés'));
    expect(label, isNot(contains('0 œufs')));
    handle.dispose();
    await disposeApp(tester);
  });
}
