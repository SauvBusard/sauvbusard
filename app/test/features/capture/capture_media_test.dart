import 'dart:io';
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/capture/capture_controller.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/capture/media/fake_video_platform.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/test_app.dart';
import 'ancillary_support.dart' show samplePhoto;

Future<void> _waitFor(
  ProviderContainer container,
  bool Function(CaptureFormState s) done,
) async {
  final provider = captureFormProvider(null);
  container.listen(provider, (_, _) {});
  for (var i = 0; i < 300; i++) {
    if (done(container.read(provider))) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  throw StateError('condition not reached');
}

void main() {
  late AppDatabase db;
  late FakeVideoPlatform platform;
  late Directory sandbox;

  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));
  setUp(() async {
    db = memoryDatabase();
    platform = FakeVideoPlatform();
    sandbox = await Directory.systemTemp.createTemp('sb_media_test');
  });
  tearDown(() async {
    await db.close();
    await sandbox.delete(recursive: true);
  });

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        ...testOverrides(db),
        captureVideoPipelineProvider.overrideWithValue(
          VideoPipeline(platform: platform),
        ),
        captureVideoDirectoryProvider.overrideWithValue(
          Future.value(sandbox),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<String> sourceFile({String name = 'clip.mp4'}) async {
    final file = File('${sandbox.path}/src_$name');
    await file.writeAsBytes(Uint8List.fromList(List<int>.filled(5000, 3)));
    return file.path;
  }

  group('photos', () {
    testWidgets('encoding caps the long side, adds a thumbnail and stays in the limits',
        (tester) async {
      await tester.runAsync(() async {
        final encoded = await encodePhoto(samplePhoto(width: 3000, height: 2000));
        expect((encoded.width, encoded.height), (2048, 1365));
        expect(encoded.bytes.length, lessThanOrEqualTo(mediaSpec.photoMaxBytes));
        expect(encoded.thumb.length, lessThanOrEqualTo(mediaSpec.thumbMaxBytes));
        expect(encoded.bytes.sublist(0, 2), [0xFF, 0xD8]);
        final thumb = img.decodeJpg(encoded.thumb)!;
        expect((thumb.width, thumb.height), (400, 267));
        final full = img.decodeJpg(encoded.bytes)!;
        expect((full.width, full.height), (2048, 1365));
        expect(full.exif.isEmpty, isTrue);
      });
    });

    testWidgets('a photo under 64 px on its short side is refused', (tester) async {
      await tester.runAsync(() async {
        await expectLater(
          encodePhoto(samplePhoto(width: 400, height: 40)),
          throwsA(isA<PhotoTooSmallException>()),
        );
      });
    });

    testWidgets('decoding applies the cap and returns straight RGBA', (tester) async {
      await tester.runAsync(() async {
        final source = img.Image(width: 3000, height: 1500);
        for (final p in source) {
          p
            ..r = 200
            ..g = 100
            ..b = 50;
        }
        final decoded = await decodePhoto(Uint8List.fromList(img.encodeJpg(source)));
        expect((decoded.width, decoded.height), (2048, 1024));
        expect(decoded.rgba.length, 2048 * 1024 * 4);
      });
    });

    test('only six photos can be added', () async {
      final c = container();
      await _waitFor(c, (s) => !s.loading);
      final controller = c.read(captureFormProvider(null).notifier);
      final photo = EncodedPhoto(
        bytes: Uint8List.fromList(img.encodeJpg(img.Image(width: 80, height: 80))),
        thumb: Uint8List.fromList(img.encodeJpg(img.Image(width: 40, height: 40))),
        width: 80,
        height: 80,
      );
      for (var i = 0; i < 8; i++) {
        await controller.addPhoto(photo);
      }
      expect(c.read(captureFormProvider(null)).photos, hasLength(maxPhotosPerObservation));
    });

    test('saving stores the full image and its thumbnail', () async {
      final c = container();
      await _waitFor(c, (s) => s.gps == GpsStatus.ready);
      final controller = c.read(captureFormProvider(null).notifier);
      final full = Uint8List.fromList(img.encodeJpg(img.Image(width: 80, height: 80)));
      final thumb = Uint8List.fromList(img.encodeJpg(img.Image(width: 40, height: 40)));
      await controller.addPhoto(EncodedPhoto(bytes: full, thumb: thumb, width: 80, height: 80));
      final id = await controller.save();

      final rows = await db.observationsDao.photos(id!);
      expect(rows.single.data, full);
      expect(rows.single.thumb, thumb);
      expect((rows.single.width, rows.single.bytes), (80, full.length));
    });
  });

  group('videos', () {
    test('preparing a video fills the draft and saving stores it for the sync engine',
        () async {
      final c = container();
      await _waitFor(c, (s) => s.gps == GpsStatus.ready);
      final controller = c.read(captureFormProvider(null).notifier);
      final progress = <double?>[];
      c.listen(captureFormProvider(null), (_, next) => progress.add(next.videoProgress));

      final source = await sourceFile();
      await controller.prepareVideo(source);

      final state = c.read(captureFormProvider(null));
      final video = state.video!;
      expect(state.preparingVideo, isFalse);
      expect(progress.whereType<double>(), isNotEmpty);
      expect(video.durationMs, 12000);
      expect(video.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(video.poster!.sublist(0, 2), [0xFF, 0xD8]);
      expect(video.posterThumb!.length, lessThanOrEqualTo(mediaSpec.thumbMaxBytes));
      expect(await File(video.path!).exists(), isTrue);

      final id = await controller.save();
      final rows = await db.observationsDao.videos(id!);
      final row = rows.single;
      expect(row.id, video.id);
      expect((row.path, row.bytes, row.sha256), (video.path, 5000, video.sha256));
      expect((row.durationMs, row.width, row.height), (12000, 1920, 1080));
      expect(row.poster, video.poster);
      expect(row.posterThumb, video.posterThumb);
      expect((row.receivedBytes, row.readyAt, row.syncError), (0, null, null));
      expect(await File(video.path!).exists(), isTrue);
    });

    test('a window of a long source is passed to the transcoder', () async {
      final c = container();
      await _waitFor(c, (s) => !s.loading);
      final controller = c.read(captureFormProvider(null).notifier);

      final source = await sourceFile(name: 'long_45s.mp4');
      final probe = await controller.probeVideo(source);
      expect(probe.durationMs, 45000);
      await controller.prepareVideo(source, startMs: 9000, probe: probe);

      expect(c.read(captureFormProvider(null)).video!.durationMs, 30000);
    });

    test('only one video per observation', () async {
      final c = container();
      await _waitFor(c, (s) => !s.loading);
      final controller = c.read(captureFormProvider(null).notifier);
      await controller.prepareVideo(await sourceFile());
      final first = c.read(captureFormProvider(null)).video!.id;
      await controller.prepareVideo(await sourceFile());

      expect(c.read(captureFormProvider(null)).video!.id, first);
    });

    test('a refused video leaves no file and shows its error code', () async {
      final c = container();
      await _waitFor(c, (s) => !s.loading);
      final controller = c.read(captureFormProvider(null).notifier);
      platform.failNext = VideoErrorCode.hdrUnsupported;
      await controller.prepareVideo(await sourceFile());

      final state = c.read(captureFormProvider(null));
      expect(state.video, isNull);
      expect(state.videoError, 'hdrUnsupported');
      expect(
        sandbox.listSync().where((e) => !e.path.contains('src_')),
        isEmpty,
      );
    });

    test('removing an unsaved video deletes its file', () async {
      final c = container();
      await _waitFor(c, (s) => !s.loading);
      final controller = c.read(captureFormProvider(null).notifier);
      await controller.prepareVideo(await sourceFile());
      final path = c.read(captureFormProvider(null)).video!.path!;
      await controller.removeVideo();

      expect(c.read(captureFormProvider(null)).video, isNull);
      expect(await File(path).exists(), isFalse);
    });

    test('closing the form without saving deletes the prepared file', () async {
      final c = container();
      await _waitFor(c, (s) => !s.loading);
      await c.read(captureFormProvider(null).notifier).prepareVideo(await sourceFile());
      final path = c.read(captureFormProvider(null)).video!.path!;
      expect(await File(path).exists(), isTrue);

      c.invalidate(captureFormProvider(null));
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(await File(path).exists(), isFalse);
    });

    test('a saved video is loaded back when editing and can be removed', () async {
      final c = container();
      await _waitFor(c, (s) => s.gps == GpsStatus.ready);
      final controller = c.read(captureFormProvider(null).notifier);
      await controller.prepareVideo(await sourceFile());
      final id = await controller.save();

      final edit = container();
      edit.listen(captureFormProvider(id), (_, _) {});
      for (var i = 0; i < 100 && edit.read(captureFormProvider(id)).loading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final loaded = edit.read(captureFormProvider(id)).video!;
      expect(loaded.existing, isTrue);
      await edit.read(captureFormProvider(id).notifier).removeVideo();
      await edit.read(captureFormProvider(id).notifier).save();

      expect(await db.observationsDao.videos(id!), isEmpty);
    });
  });
}
