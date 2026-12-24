import 'dart:convert';
import 'dart:io';

import 'package:busard_media/busard_media.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/image_intake.dart';
import 'package:sauvbusard/core/device/photo_source.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';

const _dir = 'test/fixtures/images';

Uint8List _fixture(String name) => File('$_dir/$name').readAsBytesSync();

Map<String, dynamic> _manifest() =>
    jsonDecode(File('$_dir/manifest.json').readAsStringSync()) as Map<String, dynamic>;

class _FakeNormalizer implements ImageNormalizer {
  _FakeNormalizer(this.result);

  final Object result;
  final paths = <String>[];

  @override
  Future<NormalizedImage> normalize(String path, {required int maxLongSide, int quality = 95}) async {
    paths.add(path);
    final r = result;
    if (r is ImageNormalizeException) throw r;
    return r as NormalizedImage;
  }
}

NormalizedImage _normalized() => NormalizedImage(
  bytes: _fixture('baseline.jpg'),
  width: 96,
  height: 64,
  sourceWidth: 4000,
  sourceHeight: 3000,
  decoder: 'imagedecoder',
);

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('sb_intake'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File copyOf(String name) => File('${tmp.path}/$name')..writeAsBytesSync(_fixture(name));

  group('sniffImageFormat', () {
    test('recognises every fixture', () {
      for (final entry in _manifest().entries) {
        final expected = (entry.value as Map<String, dynamic>)['format'];
        expect(sniffImageFormat(_fixture(entry.key)), expected, reason: entry.key);
      }
    });

    test('plain text and unknown binary', () {
      expect(sniffImageFormat(Uint8List.fromList(utf8.encode('<html>'))), 'text');
      expect(sniffImageFormat(Uint8List.fromList([1, 2, 3, 4])), 'unknown');
    });
  });

  group('decodePhoto on the corpus', () {
    for (final name in [
      'baseline.jpg',
      'progressive.jpg',
      'cmyk.jpg',
      'gray.jpg',
      'png_alpha.png',
      'webp.webp',
      'bmp.bmp',
      'ultrahdr.jpg',
      'exif_rotated.jpg',
    ]) {
      test('$name keeps the displayed size', () async {
        final meta = _manifest()[name] as Map<String, dynamic>;
        final decoded = await decodePhoto(_fixture(name));
        expect(decoded.width, meta['width'], reason: name);
        expect(decoded.height, meta['height'], reason: name);
        expect(decoded.rgba.length, decoded.width * decoded.height * 4);
      });
    }

    test('transparent pixels are flattened on white', () async {
      final decoded = await decodePhoto(_fixture('png_alpha.png'));
      for (var i = 3; i < decoded.rgba.length; i += 4) {
        expect(decoded.rgba[i], 255);
      }
      final at = (30 * decoded.width + 80) * 4;
      expect(decoded.rgba.sublist(at, at + 3), [255, 255, 255]);
    });

    test('a huge image is brought down to the working size', () async {
      final decoded = await decodePhoto(_fixture('huge_dimensions.png'));
      expect(decoded.width, lessThanOrEqualTo(2048));
      expect(decoded.height, lessThanOrEqualTo(2048));
    });

    test('a truncated file is decoded or refused with a typed reason', () async {
      try {
        final decoded = await decodePhoto(_fixture('truncated.jpg'));
        expect(decoded.width, 96);
      } on ImageIntakeException catch (e) {
        expect(e.reason, ImageIntakeReason.unreadable);
      }
    });

    test('an empty file, a document and unsupported containers are named', () async {
      Future<ImageIntakeException> failure(String name) async {
        try {
          await decodePhoto(_fixture(name));
        } on ImageIntakeException catch (e) {
          return e;
        }
        fail('$name was decoded');
      }

      expect((await failure('empty.bin')).reason, ImageIntakeReason.empty);
      expect((await failure('document.pdf')).reason, ImageIntakeReason.notAnImage);
      final heic = await failure('heic.heic');
      expect(heic.reason, ImageIntakeReason.unsupportedFormat);
      expect(heic.format, 'heic');
      expect((await failure('avif.avif')).reason, ImageIntakeReason.unsupportedFormat);
    });

    test('random bytes are unreadable and the detail holds no path', () async {
      try {
        await decodePhoto(Uint8List.fromList(List<int>.generate(64, (i) => i)));
        fail('decoded');
      } on ImageIntakeException catch (e) {
        expect(e.reason, ImageIntakeReason.unreadable);
        expect(e.summary, isNot(contains('/')));
      }
    });
  });

  group('pure Dart decoder', () {
    test('reads the formats the platform decoders may refuse', () {
      for (final name in ['baseline.jpg', 'progressive.jpg', 'cmyk.jpg', 'png_alpha.png', 'webp.webp']) {
        final r = decodePhotoWithDart((bytes: _fixture(name), maxLongSide: 2048));
        expect(r.error, isNull, reason: name);
        expect((r.width, r.height), (96, 64), reason: name);
      }
    });

    test('applies the EXIF orientation', () {
      final r = decodePhotoWithDart((bytes: _fixture('exif_rotated.jpg'), maxLongSide: 2048));
      expect((r.width, r.height), (64, 96));
    });

    test('refuses a sensor larger than the memory cap without decoding it', () {
      final r = decodePhotoWithDart((bytes: _fixture('huge_dimensions.png'), maxLongSide: 2048));
      expect(r.tooLarge, isTrue);
      expect(r.rgba, isNull);
    });

    test('downsizes to the working size', () {
      final r = decodePhotoWithDart((bytes: _fixture('baseline.jpg'), maxLongSide: 48));
      expect(r.width, 48);
    });
  });

  group('PhotoIntake', () {
    PhotoIntake intake(ImageNormalizer n, {List<String>? notes, int maxRaw = 1 << 20, Future<void> Function(Duration)? wait}) =>
        PhotoIntake(
          normalizer: n,
          retryDelays: wait == null ? const [] : const [Duration(seconds: 1)],
          wait: wait ?? (_) async {},
          maxRawBytes: maxRaw,
          onDiagnostic: notes?.add,
        );

    test('hands back what the platform decoder produced', () async {
      final normalizer = _FakeNormalizer(_normalized());
      final picked = await intake(normalizer).process(
        path: copyOf('heic.heic').path,
        name: 'IMG.heic',
        origin: PhotoOrigin.gallery,
      );
      expect(picked.decoder, 'imagedecoder');
      expect(picked.bytes, _fixture('baseline.jpg'));
      expect(normalizer.paths, hasLength(1));
    });

    test('an empty file is reported without calling the decoder', () async {
      final normalizer = _FakeNormalizer(_normalized());
      final file = copyOf('empty.bin');
      await expectLater(
        intake(normalizer).process(path: file.path, name: 'x', origin: PhotoOrigin.camera),
        throwsA(isA<ImageIntakeException>()
            .having((e) => e.reason, 'reason', ImageIntakeReason.empty)
            .having((e) => e.origin, 'origin', PhotoOrigin.camera)),
      );
      expect(normalizer.paths, isEmpty);
    });

    test('a file that is still being written is awaited, then read', () async {
      final file = File('${tmp.path}/late.jpg');
      final picked = await intake(
        _FakeNormalizer(_normalized()),
        wait: (_) async => file.writeAsBytesSync(_fixture('baseline.jpg')),
      ).process(path: file.path, name: 'late.jpg', origin: PhotoOrigin.gallery);
      expect(picked.bytes, isNotEmpty);
    });

    test('a document is refused as not an image', () async {
      final normalizer = _FakeNormalizer(_normalized());
      await expectLater(
        intake(normalizer).process(path: copyOf('document.pdf').path, name: 'x.pdf', origin: PhotoOrigin.gallery),
        throwsA(isA<ImageIntakeException>().having((e) => e.reason, 'reason', ImageIntakeReason.notAnImage)),
      );
      expect(normalizer.paths, isEmpty);
    });

    test('when the platform decoder fails on a raster format the raw file goes to the Dart decoders', () async {
      final notes = <String>[];
      final picked = await intake(
        _FakeNormalizer(const ImageNormalizeException(ImageNormalizeError.unreadable, 'BitmapFactory')),
        notes: notes,
      ).process(path: copyOf('cmyk.jpg').path, name: 'c.jpg', origin: PhotoOrigin.camera);
      expect(picked.decoder, 'raw');
      expect(picked.bytes, _fixture('cmyk.jpg'));
      expect(notes.single, contains('unreadable'));
      expect(notes.single, contains('fmt=jpeg'));
    });

    test('without a platform decoder the raw file is returned', () async {
      final picked = await intake(
        _FakeNormalizer(const ImageNormalizeException(ImageNormalizeError.unavailable)),
      ).process(path: copyOf('webp.webp').path, name: 'w.webp', origin: PhotoOrigin.gallery);
      expect(picked.decoder, 'raw');
    });

    test('HEIC refused by the platform is an unsupported format, not a generic failure', () async {
      await expectLater(
        intake(_FakeNormalizer(const ImageNormalizeException(ImageNormalizeError.unsupportedFormat, 'x')))
            .process(path: copyOf('heic.heic').path, name: 'h.heic', origin: PhotoOrigin.gallery),
        throwsA(isA<ImageIntakeException>()
            .having((e) => e.reason, 'reason', ImageIntakeReason.unsupportedFormat)
            .having((e) => e.format, 'format', 'heic')),
      );
    });

    test('a file over the raw cap is too large when the platform decoder cannot take it', () async {
      await expectLater(
        intake(_FakeNormalizer(const ImageNormalizeException(ImageNormalizeError.tooLarge)), maxRaw: 100)
            .process(path: copyOf('progressive.jpg').path, name: 'p.jpg', origin: PhotoOrigin.gallery),
        throwsA(isA<ImageIntakeException>().having((e) => e.reason, 'reason', ImageIntakeReason.tooLarge)),
      );
    });
  });

  group('picker errors', () {
    test('plugin codes map to reasons', () {
      ImageIntakeReason of(String code) =>
          intakeFromPickerError(PlatformException(code: code), PhotoOrigin.camera).reason;
      expect(of('camera_access_denied'), ImageIntakeReason.cameraDenied);
      expect(of('no_available_camera'), ImageIntakeReason.noCamera);
      expect(of('missing_valid_image_uri'), ImageIntakeReason.notDownloaded);
      expect(of('invalid_image'), ImageIntakeReason.notDownloaded);
      expect(of('already_active'), ImageIntakeReason.pickerFailed);
      expect(of('whatever'), ImageIntakeReason.pickerFailed);
    });

    test('pickAndNormalize reports a picker failure with its origin and a cancel as null', () async {
      final normalizer = _FakeNormalizer(_normalized());
      final intake = PhotoIntake(normalizer: normalizer, retryDelays: const []);
      await expectLater(
        pickAndNormalize(
          pickFile: (_) async => throw PlatformException(code: 'camera_access_denied'),
          intake: intake,
          origin: PhotoOrigin.camera,
        ),
        throwsA(isA<ImageIntakeException>()
            .having((e) => e.reason, 'reason', ImageIntakeReason.cameraDenied)
            .having((e) => e.origin, 'origin', PhotoOrigin.camera)),
      );
      expect(
        await pickAndNormalize(pickFile: (_) async => null, intake: intake, origin: PhotoOrigin.gallery),
        isNull,
      );
    });

    test('pickAndNormalize runs the discard hook even when the image is refused', () async {
      final file = copyOf('document.pdf');
      final discarded = <String>[];
      await expectLater(
        pickAndNormalize(
          pickFile: (_) async => XFile(file.path),
          intake: PhotoIntake(normalizer: _FakeNormalizer(_normalized()), retryDelays: const []),
          origin: PhotoOrigin.gallery,
          discard: (p) async => discarded.add(p),
        ),
        throwsA(isA<ImageIntakeException>()),
      );
      expect(discarded, [file.path]);
    });
  });

  group('ImageDiagnostics', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('keeps the last entries, newest last, without paths', () async {
      final diagnostics = ImageDiagnostics(db.kvDao, now: () => DateTime.utc(2026, 12, 24, 10, 30, 59));
      for (var i = 0; i < 10; i++) {
        await diagnostics.record('entrée $i /storage/emulated/0/DCIM/Camera/PRIVATE.jpg');
      }
      final recent = await diagnostics.recent();
      expect(recent, hasLength(ImageDiagnostics.maxEntries));
      expect(recent.first, startsWith('2026-12-24T10:30 entrée 2'));
      expect(recent.last, contains('entrée 9'));
      expect(recent.join(), isNot(contains('PRIVATE')));
      expect(recent.join(), contains('<chemin>'));
    });

    test('records the technical summary of a failure', () async {
      final diagnostics = ImageDiagnostics(db.kvDao);
      await diagnostics.recordFailure(
        const ImageIntakeException(ImageIntakeReason.unsupportedFormat, format: 'heic', detail: 'natif x', origin: PhotoOrigin.gallery),
      );
      expect((await diagnostics.recent()).single, endsWith('gallery unsupportedFormat fmt=heic natif x'));
    });
  });
}
