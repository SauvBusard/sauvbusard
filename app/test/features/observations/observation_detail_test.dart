import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/observations/observations_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

const testUserId = '018f0000-0000-7000-8000-000000000001';
const _otherId = '018f2222-0000-7000-8000-000000000001';
const _ownId = '018f2222-0000-7000-8000-000000000002';
const _blurredId = '018f2222-0000-7000-8000-000000000003';

Map<String, Object?> _remote(
  String id, {
  String precision = 'exact',
  int breeding = 1,
  String notes = 'Posé sur un piquet',
  int votesUp = 2,
  int? myVote,
}) {
  return {
    'id': id,
    'author_id': '018f2222-0000-7000-8000-0000000000aa',
    'author_pseudonym': 'obs_bruno',
    'created_at': '2026-06-10T08:00:00Z',
    'updated_at': '2026-06-10T08:00:00Z',
    'deleted_at': null,
    'observed_at': '2026-06-10T08:00:00Z',
    'lat': 48.7,
    'lon': 5.9,
    'location_source': 'gps',
    'gps_accuracy_m': 5,
    'species': 'cyaneus',
    'sex': 'female',
    'breeding_index': breeding,
    'tag_status': 'undefined',
    'melanistic': false,
    'count': 1,
    'notes': precision == 'exact' ? notes : '',
    'location_precision': precision,
    'sensitive': breeding >= 3,
    'photos': <Object?>[],
    'votes_up': votesUp,
    'votes_down': 0,
    'score': 0.3,
    'my_vote': myVote,
    'possible_duplicate_ids': ['018f2222-0000-7000-8000-0000000000bb'],
  };
}

ObservationsCompanion _own() {
  final now = DateTime.utc(2026, 6, 15, 8);
  return ObservationsCompanion(
    id: const Value(_ownId),
    authorId: const Value(testUserId),
    authorPseudonym: const Value('obs_alice'),
    createdAt: Value(now),
    updatedAt: Value(now),
    observedAt: Value(now),
    lat: const Value(48.68),
    lon: const Value(5.89),
    locationSource: const Value('gps'),
    species: const Value('pygargus'),
    sex: const Value('male'),
    breedingIndex: const Value(1),
    tagStatus: const Value('read'),
    wingTagCode: const Value('R12'),
    melanistic: const Value(false),
    count: const Value(3),
    notes: const Value('Chasse au-dessus du colza'),
  );
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('own observation offers edit and delete, never votes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await db.observationsDao.saveLocal(_own(), now: DateTime.utc(2026, 6, 15, 8));
    final app = FeatureApp(db, (options) async {
      return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
    });
    await app.open(tester, '/observations/$_ownId');

    expect(qa(ObservationsKeys.detailScreen), findsOneWidget);
    expect(find.text('R12'), findsOneWidget);
    expect(qa(ObservationsKeys.detailEdit), findsOneWidget);
    expect(qa(ObservationsKeys.detailDelete), findsOneWidget);
    expect(qa(ObservationsKeys.detailVoteUp), findsNothing);
    expect(find.text('Position exacte (± 8 m)'), findsNothing);
    expect(find.text('Position exacte'), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.detailDelete));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.detailDeleteCancel));
    await settle(tester);
    expect((await db.observationsDao.byId(_ownId))!.deletedAt, isNull);

    await tester.tap(qa(ObservationsKeys.detailDelete));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.detailDeleteConfirm));
    await settle(tester);
    expect((await db.observationsDao.byId(_ownId))!.deletedAt, isNotNull);
    expect(await db.outboxDao.count(), 1);
    await disposeApp(tester);
  });

  testWidgets('another observer observation can be voted, switched and withdrawn',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var vote = <String, Object?>{
      'observation_id': _otherId,
      'votes_up': 3,
      'votes_down': 0,
      'score': 0.4,
      'my_vote': 1,
      'counted': false,
    };
    final app = FeatureApp(db, (options) async {
      final path = options.uri.path;
      if (path.endsWith('/vote')) {
        if (options.method == 'DELETE') {
          vote = {...vote, 'votes_up': 2, 'my_vote': null, 'counted': true};
        } else if ((options.data as Map)['value'] == -1) {
          vote = {...vote, 'votes_up': 2, 'votes_down': 1, 'my_vote': -1};
        }
        return (status: 200, body: vote);
      }
      return (status: 200, body: _remote(_otherId));
    });
    await app.open(tester, '/observations/$_otherId');

    expect(find.text('obs_bruno'), findsOneWidget);
    expect(find.text('Posé sur un piquet'), findsOneWidget);
    expect(qa(ObservationsKeys.detailDuplicateHint), findsOneWidget);
    expect(qa(ObservationsKeys.detailEdit), findsNothing);
    expect(qa(ObservationsKeys.detailDelete), findsNothing);
    expect(find.text('Fiable (2)'), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.detailVoteUp));
    await settle(tester);
    expect(find.text('Fiable (3)'), findsOneWidget);
    expect(qa(ObservationsKeys.voteNotCountedHint), findsOneWidget);
    expect(app.requestsTo('/vote', method: 'PUT').single.data, {'value': 1});

    await tester.tap(qa(ObservationsKeys.detailVoteDown));
    await settle(tester);
    expect(find.text('Douteuse (1)'), findsOneWidget);
    await tester.tap(qa(ObservationsKeys.detailVoteDown));
    await settle(tester);
    expect(app.requestsTo('/vote', method: 'DELETE'), hasLength(1));
    expect(find.text('Fiable (2)'), findsOneWidget);
    expect(qa(ObservationsKeys.voteNotCountedHint), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('blurred sensitive observation hides join and notes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: _remote(_blurredId, precision: 'blurred', breeding: 6),
      );
    });
    await app.open(tester, '/observations/$_blurredId');

    expect(find.text('Position floutée (~5 km)'), findsOneWidget);
    expect(qa(ObservationsKeys.detailJoin), findsNothing);
    expect(qa(ObservationsKeys.detailNotes), findsNothing);
    await disposeApp(tester);
  });
}
