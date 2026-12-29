import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/community/moderation.dart';
import 'package:sauvbusard/features/community/community_keys.dart';
import 'package:sauvbusard/features/community/profile_screen.dart';
import 'package:sauvbusard/features/community/report_sheet.dart';
import 'package:sauvbusard/features/observations/media_viewer.dart';
import 'package:sauvbusard/features/observations/mine_screen.dart';
import 'package:sauvbusard/features/observations/observation_detail_screen.dart';
import 'package:sauvbusard/features/observations/observation_view.dart';
import 'package:sauvbusard/features/observations/observations_keys.dart';
import 'package:sauvbusard/features/observations/video_playback.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/feature_app.dart' show qa, settle;
import '../../support/test_app.dart';
import 'obs_test_support.dart';

typedef _Prepare = Future<void> Function(WidgetTester tester, AppDatabase db);

class _State {
  const _State(
    this.name,
    this.build, {
    this.seed,
    this.prepare,
    this.scales = const [1.0],
  });

  final String name;
  final Widget Function(SbMode mode, double scale, AppDatabase db) build;
  final _Prepare? seed;
  final _Prepare? prepare;
  final List<double> scales;
}

Future<void> _seedMine(WidgetTester tester, AppDatabase db) async {
  final now = DateTime.utc(2026, 6, 15, 8);
  await db.observationsDao.saveLocal(
    observationRow('A', count: 3, breeding: 5, at: DateTime.utc(2026, 6, 15, 8)),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow(
      'B',
      species: 'unknown',
      sex: 'unknown',
      at: DateTime.utc(2026, 6, 15, 7, 12),
      error: 'photo trop lourde',
    ),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow('C', species: 'cyaneus', sex: 'female', count: 2, breeding: 3, at: DateTime.utc(2026, 6, 14, 9)),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow('D', species: 'aeruginosus', at: DateTime.utc(2026, 6, 10, 9, 30)),
    now: now,
  );
  await db.observationsDao.saveLocal(
    observationRow('E', species: 'macrourus', sex: 'immature', at: DateTime.utc(2026, 6, 10, 6, 5)),
    now: now,
  );
  for (final id in ['C', 'D', 'E']) {
    await db.outboxDao.remove(OutboxEntity.observation, id);
  }
  await db.into(db.photosLocal).insert(
    PhotosLocalCompanion.insert(
      id: 'ph1',
      observationId: const Value('C'),
      createdAt: now,
    ),
  );
}

Widget _mine(SbMode mode, double scale, AppDatabase db, {List<Override> extra = const [], int refused = 0}) =>
    obsApp(
      mode,
      scale,
      const MineScreen(),
      '/mine',
      db: db,
      scenario: ObsScenario(pending: 1, refused: refused, extra: extra),
    );

Widget _detail(
  SbMode mode,
  double scale,
  AppDatabase db,
  String id,
  Map<String, Object?>? remote, {
  bool online = true,
  bool hang = false,
  int refused = 0,
}) => obsApp(
  mode,
  scale,
  ObservationDetailScreen(id: id),
  '/observations/$id',
  db: db,
  scenario: ObsScenario(
    online: online,
    refused: refused,
    handler: (options) async {
      if (hang) await Completer<void>().future;
      final path = options.uri.path;
      if (path.contains('/videos/')) {
        return (status: 200, body: remoteVideo('v1'));
      }
      if (remote == null || !path.endsWith(id)) {
        return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
      }
      return (status: 200, body: remote);
    },
  ),
);

Future<void> _seedOwn(WidgetTester tester, AppDatabase db) async {
  await db.observationsDao.saveLocal(
    observationRow(
      'OWN',
      count: 3,
      breeding: 5,
      wingTag: 'R12',
      tagStatus: 'read',
      accuracy: 8,
      notes: 'Chasse au-dessus du colza',
    ),
    now: DateTime.utc(2026, 6, 15, 8),
  );
  await db.into(db.photosLocal).insert(
    PhotosLocalCompanion.insert(
      id: 'ph1',
      observationId: const Value('OWN'),
      createdAt: DateTime.utc(2026, 6, 15, 8),
      data: Value(fieldPhoto(0)),
    ),
  );
  await db.into(db.photosLocal).insert(
    PhotosLocalCompanion.insert(
      id: 'ph2',
      observationId: const Value('OWN'),
      createdAt: DateTime.utc(2026, 6, 15, 8, 1),
      data: Value(fieldPhoto(1)),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(qa(key));
  await settle(tester);
}

Map<String, Object?> _public({
  int? myVote,
  List<String> duplicates = const [],
  String? ring,
}) => remoteObservation(
  'PUB',
  breeding: 5,
  wingTag: 'R12',
  ring: ring,
  myVote: myVote,
  duplicates: duplicates,
  photos: [remotePhoto('p1'), remotePhoto('p2'), remotePhoto('p3')],
  videos: [remoteVideo('v1')],
);

Future<void> _toBottom(WidgetTester tester, AppDatabase db) async {
  await tester.fling(find.byType(ListView).last, const Offset(0, -3000), 3000);
  await settle(tester);
}

final _states = <_State>[
  _State(
    'profile_silver',
    (m, s, db) => _profile(m, s, db, _profileJson()),
    scales: [1.0, 2.0],
  ),
  _State(
    'profile_new_endorsed',
    (m, s, db) => _profile(m, s, db, _profileJson(level: 'new', reputation: 12, endorsed: true)),
  ),
  _State(
    'profile_gold_own',
    (m, s, db) => _profile(m, s, db, _profileJson(level: 'gold', reputation: 93, id: meId), id: meId),
  ),
  _State(
    'profile_blocked',
    (m, s, db) => _profile(m, s, db, _profileJson(blocked: true)),
  ),
  _State(
    'profile_menu',
    (m, s, db) => _profile(m, s, db, _profileJson()),
    prepare: (t, db) => _tap(t, CommunityKeys.profileMore),
  ),
  _State('profile_offline', (m, s, db) => _profile(m, s, db, null, online: false)),
  _State('profile_loading', (m, s, db) => _profile(m, s, db, null, hang: true)),
  _State('profile_error', (m, s, db) => _profile(m, s, db, null)),
  _State('mine_filled', (m, s, db) => _mine(m, s, db, refused: 1), seed: _seedMine, scales: [1.0, 2.0]),
  _State(
    'mine_pending',
    (m, s, db) => _mine(m, s, db),
    seed: _seedMine,
    prepare: (t, db) => _tap(t, ObservationsKeys.mineFilter('pending')),
  ),
  _State(
    'mine_filter_empty',
    (m, s, db) => _mine(m, s, db),
    seed: _seedMine,
    prepare: (t, db) async {
      await db.outboxDao.remove(OutboxEntity.observation, 'A');
      await db.outboxDao.remove(OutboxEntity.observation, 'B');
      await settle(t);
      await _tap(t, ObservationsKeys.mineFilter('pending'));
    },
  ),
  _State('mine_empty', (m, s, db) => _mine(m, s, db)),
  _State(
    'mine_loading',
    (m, s, db) => _mine(
      m,
      s,
      db,
      extra: [
        liveObservationsProvider.overrideWith((ref) => const Stream.empty()),
      ],
    ),
  ),
  _State(
    'mine_error',
    (m, s, db) => _mine(
      m,
      s,
      db,
      extra: [
        liveObservationsProvider.overrideWith(
          (ref) => Stream<List<Observation>>.error(StateError('x')),
        ),
      ],
    ),
  ),
  _State(
    'detail_own',
    (m, s, db) => _detail(m, s, db, 'OWN', null),
    seed: _seedOwn,
    scales: [1.0, 2.0],
  ),
  _State(
    'detail_own_offline',
    (m, s, db) => _detail(m, s, db, 'OWN', null, online: false),
    seed: _seedOwn,
  ),
  _State(
    'detail_own_error',
    (m, s, db) => _detail(m, s, db, 'OWN', null, refused: 1),
    seed: (t, db) async {
      await db.observationsDao.saveLocal(
        observationRow('OWN', count: 2, breeding: 1, error: 'Photo trop lourde (2 Mio)'),
        now: DateTime.utc(2026, 6, 15, 8),
      );
    },
  ),
  _State(
    'detail_public',
    (m, s, db) => _detail(m, s, db, 'PUB', _public(duplicates: ['x'])),
    scales: [1.0, 2.0],
  ),
  _State(
    'detail_public_menu',
    (m, s, db) => _detail(m, s, db, 'PUB', _public()),
    prepare: (t, db) => _tap(t, ObservationsKeys.detailMore),
  ),
  _State(
    'detail_voted',
    (m, s, db) => _detail(m, s, db, 'PUB', _public(myVote: 1)),
    prepare: _toBottom,
  ),
  _State(
    'detail_public_bottom',
    (m, s, db) => _detail(m, s, db, 'PUB', _public(duplicates: ['x'])),
    prepare: _toBottom,
    scales: [1.0, 2.0],
  ),
  _State(
    'detail_own_bottom',
    (m, s, db) => _detail(m, s, db, 'OWN', null),
    seed: _seedOwn,
    prepare: _toBottom,
  ),
  _State(
    'detail_sensitive',
    (m, s, db) => _detail(
      m,
      s,
      db,
      'BLU',
      remoteObservation('BLU', breeding: 6),
    ),
  ),
  _State(
    'detail_hidden',
    (m, s, db) => _detail(
      m,
      s,
      db,
      'HID',
      remoteObservation('HID', authorHidden: true),
    ),
  ),
  _State(
    'detail_review',
    (m, s, db) => _detail(
      m,
      s,
      db,
      'OWN',
      remoteObservation(
        'OWN',
        authorId: meId,
        pseudonym: 'obs_alice',
        underReview: true,
        photos: [remotePhoto('ph1', underReview: true)],
        videos: [remoteVideo('v1', underReview: true)],
      ),
    ),
    seed: _seedOwn,
  ),
  _State('detail_loading', (m, s, db) => _detail(m, s, db, 'X', null, hang: true)),
  _State('detail_not_found', (m, s, db) => _detail(m, s, db, 'X', null)),
  _State(
    'viewer_photo',
    (m, s, db) => obsApp(
      m,
      s,
      PhotoViewerScreen(
        photos: const [
          PhotoRef(id: 'p1', urlFull: '/a'),
          PhotoRef(id: 'p2', urlFull: '/b'),
        ],
        initialIndex: 0,
        authorId: brunoId,
      ),
      null,
      db: db,
    ),
  ),
  _State(
    'player_idle',
    (m, s, db) => obsApp(
      m,
      s,
      const VideoPlayerScreen(
        video: VideoRef(id: 'v1', durationMs: 12000, urlPoster: '/poster'),
        authorId: brunoId,
      ),
      null,
      db: db,
    ),
  ),
  _State(
    'player_playing',
    (m, s, db) => obsApp(
      m,
      s,
      const VideoPlayerScreen(
        video: VideoRef(
          id: 'v1',
          durationMs: 12000,
          urlPoster: '/poster',
          contentUrl: '/c',
        ),
        authorId: brunoId,
      ),
      null,
      db: db,
    ),
    prepare: (t, db) async {
      await _tap(t, ObservationsKeys.videoPlayerToggle);
      await t.pump(const Duration(seconds: 4));
    },
  ),
  _State(
    'player_unavailable',
    (m, s, db) => obsApp(
      m,
      s,
      const VideoPlayerScreen(
        video: VideoRef(
          id: 'v1',
          durationMs: 12000,
          urlPoster: '/poster',
          contentUrl: '/c',
        ),
        authorId: brunoId,
      ),
      null,
      db: db,
      scenario: ObsScenario(
        extra: [
          videoPlaybackFactoryProvider.overrideWithValue(
            UnavailableVideoPlayback.new,
          ),
        ],
      ),
    ),
    prepare: (t, db) => _tap(t, ObservationsKeys.videoPlayerToggle),
  ),
  _State(
    'report_form',
    (m, s, db) => _reportApp(m, s, db),
    prepare: (t, db) async {
      await _openReport(t);
      await _tap(t, 'report.reason.other');
      await _tap(t, 'report.submit');
      await t.ensureVisible(qa('report.submit'));
    },
    scales: [1.0, 2.0],
  ),
  _State(
    'report_done',
    (m, s, db) => _reportApp(m, s, db),
    prepare: (t, db) async {
      await _openReport(t);
      await _tap(t, 'report.reason.harassment');
      await _tap(t, 'report.submit');
    },
  ),
];

Map<String, Object?> _profileJson({
  String level = 'silver',
  int reputation = 72,
  bool endorsed = false,
  bool blocked = false,
  String id = brunoId,
}) => {
  'id': id,
  'pseudonym': 'obs_bruno',
  'display_name': null,
  'role': 'observer',
  'member_since': '2026-03',
  'observation_count': 42,
  'nest_count': 3,
  'votes_up_received': 36,
  'votes_down_received': 1,
  'endorsement_count': 12,
  'reputation': reputation,
  'reputation_level': level,
  'endorsed_by_me': endorsed,
  'blocked_by_me': blocked,
};

Widget _profile(
  SbMode mode,
  double scale,
  AppDatabase db,
  Map<String, Object?>? json, {
  bool online = true,
  bool hang = false,
  String id = brunoId,
}) => obsApp(
  mode,
  scale,
  ProfileScreen(userId: id),
  '/users/$id',
  db: db,
  scenario: ObsScenario(
    online: online,
    handler: (options) async {
      if (hang) await Completer<void>().future;
      if (json == null) {
        return (status: 500, body: {'status': 500, 'code': 'x', 'title': 'x'});
      }
      return (status: 200, body: json);
    },
  ),
);

class _Launcher extends StatefulWidget {
  const _Launcher();

  @override
  State<_Launcher> createState() => _LauncherState();
}

class _LauncherState extends State<_Launcher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showReportSheet(
        context,
        target: ReportTarget.observation,
        targetId: 'PUB',
        authorId: brunoId,
        authorPseudonym: 'obs_bruno',
      );
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

Widget _reportApp(SbMode mode, double scale, AppDatabase db) => obsApp(
  mode,
  scale,
  const _Launcher(),
  null,
  db: db,
  scenario: ObsScenario(
    handler: (options) async {
      if (options.uri.path.endsWith('/reports')) {
        return (status: 201, body: {'id': 'r1'});
      }
      return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
    },
  ),
);

Future<void> _openReport(WidgetTester tester) => settle(tester);

void main() {
  setUpAll(loadBundledFonts);

  for (final state in _states) {
    for (final mode in SbMode.values) {
      for (final scale in state.scales) {
        final name = 'obs_${state.name}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          final db = memoryDatabase();
          addTearDown(db.close);
          tester.view.physicalSize = const Size(412, 892);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await state.seed?.call(tester, db);
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('boundary'),
              child: state.build(mode, scale, db),
            ),
          );
          await settle(tester);
          await state.prepare?.call(tester, db);
          await settle(tester);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(const ValueKey('boundary')),
            matchesGoldenFile('goldens/$name.png'),
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 10));
        }, skip: !Platform.isLinux);
      }
    }
  }
}
