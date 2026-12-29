import 'dart:ui' show Size;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/daos.dart' show OutboxEntity;
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/nests/nests_providers.dart';

import '../map/map_test_support.dart';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

final _now = DateTime.utc(2026, 6, 15, 10);

Future<void> _nest(
  AppDatabase db,
  String id, {
  String status = 'protected',
  String? code,
  int season = 2026,
}) async {
  await db.into(db.nests).insert(
        NestsCompanion.insert(
          id: id,
          createdAt: DateTime.utc(2026, 5, 1),
          updatedAt: DateTime.utc(2026, 5, 1),
          species: 'pygargus',
          seasonYear: season,
          sheetType: 'NID',
          nestType: 'birth',
          status: status,
          lat: 48.69,
          lon: 6.18,
          authorId: const Value('me'),
          authorPseudonym: const Value('obs_alice'),
          localCode: Value(code),
          statusHistory: Value(
            '[{"id":"e1","from":null,"to":"$status","changed_at":"2026-05-01T08:00:00Z"}]',
          ),
        ),
      );
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, {List<Override> extra = const []}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      appWith(
        db,
        _offline,
        extra: [
          clockProvider.overrideWithValue(FixedClock(_now)),
          ...extra,
        ],
      ),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.nests');
  }

  testWidgets('a load error shows an error state with a retry, not the empty state', (tester) async {
    await _nest(db, 'N1');
    await open(
      tester,
      extra: [localNestsProvider.overrideWith((ref) => Stream.error(Exception('boom')))],
    );
    expect(qa(NestsKeys.listError), findsOneWidget);
    expect(qa(NestsKeys.empty), findsNothing);
    expect(qa(NestsKeys.listRetry), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the action expected pill says why and the card is one spoken label', (tester) async {
    final handle = tester.ensureSemantics();
    await _nest(db, 'N1', code: 'A-01');
    await db.outboxDao.enqueue(OutboxEntity.nest, 'N1', _now);
    await open(tester);
    expect(find.text('Aucune visite depuis 45 j'), findsOneWidget);
    final label = tester.getSemantics(qa(NestsKeys.item('N1'))).label;
    expect(label, contains('A-01'));
    expect(label, contains('en attente d\'envoi'));
    expect(label, contains('Aucune visite depuis 45 j'));
    expect(label, contains('aucune visite'));
    handle.dispose();
    await disposeApp(tester);
  });

  testWidgets('an empty filtered list offers to show every nest again', (tester) async {
    await _nest(db, 'N1');
    await open(tester);
    await tapKey(tester, NestsKeys.filter('done'));
    expect(qa(NestsKeys.filtered), findsOneWidget);
    await tapKey(tester, NestsKeys.listReset);
    expect(qa(NestsKeys.item('N1')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('search and season filter the list locally', (tester) async {
    await _nest(db, 'N1', code: 'AAA-01');
    await _nest(db, 'N2', code: 'BBB-02', season: 2025);
    await open(tester);
    await tapKey(tester, NestsKeys.filter('all'));
    expect(qa(NestsKeys.item('N1')), findsOneWidget);
    expect(qa(NestsKeys.item('N2')), findsOneWidget);
    await tester.enterText(qa(NestsKeys.listSearch), 'bbb');
    await tester.pump();
    expect(qa(NestsKeys.item('N1')), findsNothing);
    expect(qa(NestsKeys.item('N2')), findsOneWidget);
    await tester.enterText(qa(NestsKeys.listSearch), '');
    await tester.pump();
    await tapKey(tester, NestsKeys.listSeasonOption('2026'));
    expect(qa(NestsKeys.item('N1')), findsOneWidget);
    expect(qa(NestsKeys.item('N2')), findsNothing);
    await disposeApp(tester);
  });
}
