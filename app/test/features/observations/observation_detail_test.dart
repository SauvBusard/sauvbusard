import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' show Value;
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/sync/video_progress.dart';
import 'package:sauvbusard/core/sync/video_upload.dart';
import 'package:sauvbusard/features/community/community_keys.dart';
import 'package:sauvbusard/features/observations/observations_keys.dart';
import 'package:sauvbusard/features/settings/trash/trash_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'obs_test_support.dart';

const _otherId = '018f2222-0000-7000-8000-000000000001';
const _ownId = '018f2222-0000-7000-8000-000000000002';
const _sensitiveId = '018f2222-0000-7000-8000-000000000003';

Future<void> _tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('own observation offers edit and delete with an undo toast', (
    tester,
  ) async {
    await _tall(tester);
    await db.observationsDao.saveLocal(
      observationRow(
        _ownId,
        count: 3,
        wingTag: 'R12',
        tagStatus: 'read',
        notes: 'Chasse au-dessus du colza',
      ),
      now: DateTime.utc(2026, 6, 15, 8),
    );
    final app = FeatureApp(db, (options) async {
      return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
    });
    await app.open(tester, '/observations/$_ownId');

    expect(qa(ObservationsKeys.detailScreen), findsOneWidget);
    expect(find.text('R12'), findsOneWidget);
    expect(find.text('Busard cendré'), findsOneWidget);
    expect(find.text('Mâle · 3 individus'), findsOneWidget);
    expect(qa(ObservationsKeys.detailEdit), findsOneWidget);
    expect(qa(ObservationsKeys.detailDelete), findsOneWidget);
    expect(qa(ObservationsKeys.detailVoteUp), findsNothing);
    expect(qa(ObservationsKeys.detailReport), findsNothing);
    expect(find.text('Position exacte'), findsOneWidget);
    expect(
      find.descendant(
        of: qa(ObservationsKeys.detailLocationSource),
        matching: find.text('48,68000 · 5,89000 (GPS)'),
      ),
      findsOneWidget,
    );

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
    expect(find.text('Observation mise à la corbeille'), findsOneWidget);

    await tester.tap(qa(TrashKeys.undo));
    await settle(tester);
    expect((await db.observationsDao.byId(_ownId))!.deletedAt, isNull);
    expect(await db.outboxDao.pending(), isNotEmpty);
    await disposeApp(tester);
  });

  testWidgets('another observer observation can be voted, switched and withdrawn', (
    tester,
  ) async {
    await _tall(tester);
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
      return (
        status: 200,
        body: remoteObservation(
          _otherId,
          votesDown: 0,
          score: 0.3,
          duplicates: ['018f2222-0000-7000-8000-0000000000bb'],
        ),
      );
    });
    await app.open(tester, '/observations/$_otherId');

    expect(find.text('obs_bruno'), findsOneWidget);
    expect(find.text('Chasse au-dessus du colza'), findsOneWidget);
    expect(qa(ObservationsKeys.detailDuplicateHint), findsOneWidget);
    expect(qa(ObservationsKeys.detailEdit), findsNothing);
    expect(qa(ObservationsKeys.detailDelete), findsNothing);
    expect(find.text('Fiable · 2'), findsOneWidget);
    expect(find.textContaining('Fiabilité 0,30 (sur 2 votes)'), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.detailVoteUp));
    await settle(tester);
    expect(find.text('Fiable · 3'), findsOneWidget);
    expect(qa(ObservationsKeys.voteNotCountedHint), findsOneWidget);
    expect(app.requestsTo('/vote', method: 'PUT').single.data, {'value': 1});

    await tester.tap(qa(ObservationsKeys.detailVoteDown));
    await settle(tester);
    expect(find.text('Douteuse · 1'), findsOneWidget);
    await tester.tap(qa(ObservationsKeys.detailVoteDown));
    await settle(tester);
    expect(app.requestsTo('/vote', method: 'DELETE'), hasLength(1));
    expect(find.text('Fiable · 2'), findsOneWidget);
    expect(qa(ObservationsKeys.voteNotCountedHint), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('sensitive observation shows its exact position, join and notes', (
    tester,
  ) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: remoteObservation(_sensitiveId, breeding: 6),
      );
    });
    await app.open(tester, '/observations/$_sensitiveId');

    expect(find.text('Position exacte (± 8 m)'), findsOneWidget);
    expect(qa(ObservationsKeys.detailJoin), findsOneWidget);
    expect(qa(ObservationsKeys.detailNotes), findsOneWidget);
    expect(find.textContaining('48,68'), findsOneWidget);
    expect(find.byIcon(Icons.egg_alt_rounded), findsOneWidget);
    expect(find.textContaining('membres vérifiés'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('a hidden author shows no media, no notes and no profile link', (
    tester,
  ) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: remoteObservation(
          _otherId,
          authorHidden: true,
          photos: [remotePhoto('p1')],
        ),
      );
    });
    await app.open(tester, '/observations/$_otherId');

    expect(find.text('Utilisateur masqué'), findsOneWidget);
    expect(qa(ObservationsKeys.detailAuthorHidden), findsOneWidget);
    expect(qa(ObservationsKeys.detailAuthor), findsNothing);
    expect(qa(ObservationsKeys.detailNotes), findsNothing);
    expect(qa(ObservationsKeys.detailPhotos), findsNothing);
    await tester.tap(qa(ObservationsKeys.detailMore));
    await settle(tester);
    expect(qa(ObservationsKeys.detailReport), findsOneWidget);
    expect(qa(ObservationsKeys.detailBlock), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('blocking the author from the menu hides them immediately', (
    tester,
  ) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.contains('/me/blocks')) {
        return (
          status: 200,
          body: options.method == 'PUT'
              ? {'user_id': brunoId, 'pseudonym': 'obs_bruno', 'created_at': '2026-06-15T08:00:00Z'}
              : <Object?>[],
        );
      }
      return (
        status: 200,
        body: remoteObservation(_otherId, photos: [remotePhoto('p1')]),
      );
    });
    await app.open(tester, '/observations/$_otherId');
    expect(qa(ObservationsKeys.detailPhotos), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.detailMore));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.detailBlock));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.blockConfirm));
    await settle(tester);

    expect(app.requestsTo('/me/blocks/$brunoId', method: 'PUT'), hasLength(1));
    expect(qa(ObservationsKeys.detailAuthorHidden), findsOneWidget);
    expect(qa(ObservationsKeys.detailPhotos), findsNothing);
    expect(qa(ObservationsKeys.detailNotes), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('report sheet requires a reason, a comment for other, then confirms', (
    tester,
  ) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.endsWith('/reports')) {
        return (status: 201, body: {'id': 'r1'});
      }
      return (status: 200, body: remoteObservation(_otherId));
    });
    await app.open(tester, '/observations/$_otherId');

    await tester.tap(qa(ObservationsKeys.detailMore));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.detailReport));
    await settle(tester);
    expect(qa(CommunityKeys.reportSheet), findsOneWidget);
    expect(find.text('Signaler cette observation'), findsOneWidget);
    for (final code in [
      'inappropriate',
      'harassment',
      'personal_data',
      'false_data',
      'spam',
      'other',
    ]) {
      expect(qa(CommunityKeys.reportReason(code)), findsOneWidget);
    }
    await tester.tap(qa(CommunityKeys.reportSubmit), warnIfMissed: false);
    await settle(tester);
    expect(app.requestsTo('/reports'), isEmpty);

    await tester.tap(qa(CommunityKeys.reportReason('other')));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.reportSubmit));
    await settle(tester);
    expect(qa(CommunityKeys.reportCommentError), findsOneWidget);
    expect(app.requestsTo('/reports'), isEmpty);

    await tester.enterText(
      find.descendant(
        of: qa(CommunityKeys.reportComment),
        matching: find.byType(EditableText),
      ),
      'Texte fictif de test',
    );
    await settle(tester);
    expect(find.text('20/500'), findsOneWidget);
    await tester.tap(qa(CommunityKeys.reportSubmit));
    await settle(tester);

    final body = app.requestsTo('/reports').single.data as Map;
    expect(body['target_type'], 'observation');
    expect(body['target_id'], _otherId);
    expect(body['reason'], 'other');
    expect(body['comment'], 'Texte fictif de test');
    expect(
      find.text("Signalement envoyé. Un administrateur l'examinera sous 24 h."),
      findsOneWidget,
    );
    expect(qa(CommunityKeys.reportBlockToo), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('offline report is kept for the next sync', (tester) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.endsWith('/reports')) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      }
      return (status: 200, body: remoteObservation(_otherId));
    });
    await app.open(tester, '/observations/$_otherId');
    await tester.tap(qa(ObservationsKeys.detailMore));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.detailReport));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.reportReason('inappropriate')));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.reportSubmit));
    await settle(tester);
    expect(
      find.text('Signalement enregistré, envoi à la prochaine synchro'),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('own observation under review shows the review pill on media', (
    tester,
  ) async {
    await _tall(tester);
    await db.observationsDao.saveLocal(
      observationRow(_ownId, notes: 'Posé sur un piquet'),
      now: DateTime.utc(2026, 6, 15, 8),
    );
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: {
          ...remoteObservation(
            _ownId,
            authorId: meId,
            pseudonym: 'obs_alice',
            underReview: true,
            videos: [remoteVideo('v1', underReview: true)],
          ),
        },
      );
    });
    await app.open(tester, '/observations/$_ownId');
    expect(qa(ObservationsKeys.photoUnderReview), findsWidgets);
    expect(find.text("En cours d'examen"), findsWidgets);
    expect(qa(ObservationsKeys.detailVideoDelete(0)), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('local media show what is not sent, the progress and the refusal', (
    tester,
  ) async {
    await _tall(tester);
    await db.observationsDao.saveLocal(
      observationRow(_ownId),
      now: DateTime.utc(2026, 6, 15, 8),
    );
    await db.into(db.photosLocal).insert(
      PhotosLocalCompanion.insert(
        id: 'p-wait',
        observationId: const Value(_ownId),
        data: Value(fieldPhoto(0)),
        createdAt: DateTime.utc(2026, 6, 15, 8),
      ),
    );
    await db.into(db.videosLocal).insert(
      VideosLocalCompanion.insert(
        id: 'v-refused',
        observationId: const Value(_ownId),
        durationMs: const Value(12000),
        syncError: const Value('video_too_long'),
        createdAt: DateTime.utc(2026, 6, 15, 8),
      ),
    );
    await db.into(db.videosLocal).insert(
      VideosLocalCompanion.insert(
        id: 'v-wait',
        observationId: const Value(_ownId),
        durationMs: const Value(5000),
        createdAt: DateTime.utc(2026, 6, 15, 9),
      ),
    );
    final app = FeatureApp(db, (options) async {
      return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
    });
    await app.open(tester, '/observations/$_ownId');

    expect(qa(ObservationsKeys.detailPhotoWaiting(0)), findsOneWidget);
    expect(find.text('Photo en attente d\'envoi'), findsWidgets);
    expect(
      find.descendant(
        of: qa(ObservationsKeys.detailVideoSync(0)),
        matching: find.textContaining('Vidéo refusée'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: qa(ObservationsKeys.detailVideoSync(1)),
        matching: find.text('Vidéo en attente d\'envoi'),
      ),
      findsOneWidget,
    );
    app.container(tester).read(videoUploadProgressProvider.notifier).update(
      'v-wait',
      const VideoUploadProgress(sent: 1, total: 4),
    );
    await settle(tester);
    expect(find.text('Envoi de la vidéo : 25 %'), findsWidgets);

    await tester.tap(qa(ObservationsKeys.detailVideoDelete(0)));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.detailVideoDeleteConfirm(0)));
    await settle(tester);
    expect(
      (await db.select(db.videosLocal).get()).map((v) => v.id),
      ['v-wait'],
    );
    await disposeApp(tester);
  });

  testWidgets('photos open in the viewer and can be reported', (tester) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      return (
        status: 200,
        body: remoteObservation(
          _otherId,
          photos: [remotePhoto('p1'), remotePhoto('p2')],
        ),
      );
    });
    await app.open(tester, '/observations/$_otherId');
    expect(qa(ObservationsKeys.detailPhoto(0)), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.detailPhoto(0)));
    await settle(tester);
    expect(qa(ObservationsKeys.photoViewerScreen), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    await tester.drag(find.byType(PageView).last, const Offset(-400, 0));
    await settle(tester);
    expect(find.text('2 / 2'), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.photoViewerMore));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.photoViewerReport));
    await settle(tester);
    expect(find.text('Signaler cette photo'), findsOneWidget);
    await tester.tap(qa(CommunityKeys.reportReason('spam')));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.reportSubmit));
    await settle(tester);
    final body = app.requestsTo('/reports').single.data as Map;
    expect(body['target_type'], 'photo');
    expect(body['target_id'], 'p2');

    await tester.tap(qa(CommunityKeys.reportClose));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.photoViewerClose));
    await settle(tester);
    expect(qa(ObservationsKeys.photoViewerScreen), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('the video plays in the player, which can report it', (tester) async {
    await _tall(tester);
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.endsWith('/videos/v1')) {
        return (status: 200, body: remoteVideo('v1'));
      }
      return (
        status: 200,
        body: remoteObservation(_otherId, videos: [remoteVideo('v1')]),
      );
    });
    await app.open(tester, '/observations/$_otherId');
    expect(qa(ObservationsKeys.detailVideo(0)), findsOneWidget);
    expect(find.text('0:12'), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.detailVideoPlay(0)));
    await settle(tester);
    expect(qa(ObservationsKeys.videoPlayerScreen), findsOneWidget);
    expect(find.text('Sans son'), findsOneWidget);
    expect(find.text('0:00 / 0:12'), findsOneWidget);

    await tester.tap(qa(ObservationsKeys.videoPlayerToggle));
    await settle(tester);
    expect(app.requestsTo('/videos/v1', method: 'GET'), hasLength(1));
    expect(find.text('0:00 / 0:12'), findsNothing);

    await tester.tap(qa(ObservationsKeys.videoPlayerMore));
    await settle(tester);
    await tester.tap(qa(ObservationsKeys.videoPlayerReport));
    await settle(tester);
    expect(find.text('Signaler cette vidéo'), findsOneWidget);
    await tester.tap(qa(CommunityKeys.reportReason('spam')));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.reportSubmit));
    await settle(tester);
    expect((app.requestsTo('/reports').single.data as Map)['target_type'], 'video');
    await tester.tap(qa(CommunityKeys.reportClose));
    await settle(tester);

    await tester.tap(qa(ObservationsKeys.videoPlayerClose));
    await settle(tester);
    expect(qa(ObservationsKeys.videoPlayerScreen), findsNothing);
    await disposeApp(tester);
  });
}
