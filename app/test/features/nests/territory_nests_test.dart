import 'dart:ui' show Size;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../map/map_test_support.dart';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

Future<void> _nest(AppDatabase db, String id, String departement) =>
    db.into(db.nests).insert(
          NestsCompanion.insert(
            id: id,
            createdAt: DateTime.parse('2026-06-01T08:00:00Z'),
            updatedAt: DateTime.parse('2026-06-15T08:00:00Z'),
            species: 'pygargus',
            seasonYear: 2026,
            sheetType: 'NID',
            nestType: 'birth',
            status: 'located',
            lat: 49.1,
            lon: 6.17,
            authorId: Value(testUser.id),
            authorPseudonym: const Value('obs_alice'),
            departementCode: Value(departement),
          ),
        );

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Me grade(String role) => Me(
        id: testUser.id,
        pseudonym: testUser.pseudonym,
        displayName: null,
        role: role,
        locale: 'fr',
        createdAt: null,
        coordinatorSectorIds: const [],
        acceptedPrivacyPolicyVersion: '2026-12-01',
        consentRequired: false,
      );

  testWidgets('a data manager gets a Hors territoire filter that finds the nests outside', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _nest(db, 'IN', '54');
    await _nest(db, 'OUT', '57');
    await tester.pumpWidget(
      appWith(db, _offline, session: SessionSignedIn(grade('data_manager'))),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.nests');
    expect(qa(NestsKeys.item('IN')), findsOneWidget);
    expect(qa(NestsKeys.item('OUT')), findsOneWidget);
    await tapKey(tester, NestsKeys.filter('outside'));
    expect(qa(NestsKeys.item('OUT')), findsOneWidget);
    expect(qa(NestsKeys.item('IN')), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('an observer never sees the Hors territoire filter and keeps every nest', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _nest(db, 'IN', '54');
    await _nest(db, 'OUT', '57');
    await tester.pumpWidget(appWith(db, _offline));
    await settle(tester);
    await tapKey(tester, 'shell.nav.nests');
    expect(qa(NestsKeys.filter('outside')), findsNothing);
    expect(qa(NestsKeys.item('OUT')), findsOneWidget);
    await disposeApp(tester);
  });
}
