import 'dart:io';
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/capture/media/fake_video_platform.dart';
import 'package:sauvbusard/features/nests/nest_detail_sections.dart';
import 'package:sauvbusard/features/nests/nest_video_add.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/nests/nests_providers.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/feature_app.dart' show qa;
import '../../support/test_app.dart';

void main() {
  late AppDatabase db;
  late Directory sandbox;

  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));
  setUp(() async {
    db = memoryDatabase();
    sandbox = await Directory.systemTemp.createTemp('sb_nest_video');
  });
  tearDown(() async {
    await db.close();
    await sandbox.delete(recursive: true);
  });

  test('a prepared nest video is stored for the sync engine with its poster and digest', () async {
    final c = ProviderContainer(
      overrides: [
        ...testOverrides(db),
        captureVideoPipelineProvider.overrideWithValue(VideoPipeline(platform: FakeVideoPlatform())),
        captureVideoDirectoryProvider.overrideWithValue(Future.value(sandbox)),
      ],
    );
    addTearDown(c.dispose);
    final source = File('${sandbox.path}/src.mp4')
      ..writeAsBytesSync(Uint8List.fromList(List<int>.filled(5000, 3)));

    await c.read(nestVideoAdderProvider).add('nest-1', source.path);

    final rows = await db.select(db.videosLocal).get();
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.nestId, 'nest-1');
    expect(row.observationId, isNull);
    expect(row.readyAt, isNull);
    expect(row.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(row.poster!.sublist(0, 2), [0xFF, 0xD8]);
    expect(File(row.path!).existsSync(), isTrue);
    expect(c.read(nestVideoPreparingProvider), isEmpty);
  });

  testWidgets('the media group offers add video until the contract limit of two', (tester) async {
    NestMedia media(int videos) => NestMedia(
      videos: [
        for (var i = 0; i < videos; i++) NestVideoView(id: 'v$i', durationMs: 5000, sent: i != 0),
      ],
    );
    Widget group(NestMedia m, {double? preparing}) => ProviderScope(
      child: SingleChildScrollView(
        child: MediaGroup(
          media: m,
          editable: true,
          canDelete: (_) => true,
          onAddPhoto: () {},
          onDeletePhoto: (_, _) {},
          onAddVideo: () {},
          onDeleteVideo: (_, _) {},
          preparingVideo: preparing,
        ),
      ),
    );
    await pumpHarness(tester, group(media(1)));
    expect(qa(NestsKeys.videoAdd), findsOneWidget);
    expect(qa(NestsKeys.videoSync(0)), findsOneWidget);
    expect(find.text("Vidéo en attente d'envoi"), findsOneWidget);

    await pumpHarness(tester, group(media(1), preparing: 0.4));
    expect(qa(NestsKeys.videoPreparing), findsOneWidget);
    expect(qa(NestsKeys.videoAdd), findsNothing);
    expect(qa(NestsKeys.videoLimit), findsOneWidget);

    await pumpHarness(tester, group(media(2)));
    expect(qa(NestsKeys.videoAdd), findsNothing);
    expect(qa(NestsKeys.videoLimit), findsOneWidget);
  });
}
