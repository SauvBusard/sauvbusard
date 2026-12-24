import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/image_intake.dart';
import 'package:sauvbusard/core/device/photo_failure.dart';

void main() {
  group('classifyPhotoFailure', () {
    test('an arbitrary error is classified by stage and type, without a reason', () {
      final failure = classifyPhotoFailure(ArgumentError('Couldn\'t resolve native function /data/app/x'), PhotoStage.encode);
      expect(failure.code, 'enc-ArgumentError');
      expect(failure.reason, isNull);
      expect(failure.code, isNot(contains('/')));
    });

    test('every stage has a distinct short code', () {
      final codes = {for (final s in PhotoStage.values) classifyPhotoFailure(StateError('x'), s).code};
      expect(codes, {'pick-StateError', 'read-StateError', 'dec-StateError', 'edit-StateError', 'enc-StateError', 'save-StateError'});
    });

    test('typed intake errors keep their reason and origin', () {
      final failure = classifyPhotoFailure(
        const ImageIntakeException(ImageIntakeReason.unsupportedFormat, origin: PhotoOrigin.gallery),
        PhotoStage.pick,
      );
      expect(failure.code, 'pick-unsupportedFormat');
      expect(failure.reason, ImageIntakeReason.unsupportedFormat);
      expect(failure.origin, PhotoOrigin.gallery);
    });

    test('platform and file system errors never leak paths or messages into the code', () {
      final platform = classifyPhotoFailure(
        PlatformException(code: 'camera_access_denied', message: '/storage/emulated/0/secret'),
        PhotoStage.pick,
        origin: PhotoOrigin.camera,
      );
      expect(platform.code, 'pick-camera_access_denied');
      expect(platform.reason, ImageIntakeReason.cameraDenied);
      final fs = classifyPhotoFailure(
        FileSystemException('x', '/storage/private.jpg', const OSError('No such file', 2)),
        PhotoStage.read,
      );
      expect(fs.code, 'read-fs2');
    });

    test('hostile type names are sanitised and bounded', () {
      final platform = classifyPhotoFailure(
        PlatformException(code: 'a/b c:${'z' * 80}'),
        PhotoStage.pick,
      );
      expect(platform.type.length, lessThanOrEqualTo(32));
      expect(platform.type, matches(RegExp(r'^[A-Za-z0-9_.-]+$')));
    });

    test('stage wrapper carries the stage and the cause', () async {
      final wrapped = await photoStage<int>(PhotoStage.save, () async => throw StateError('db')).then<Object>((_) => 0, onError: (Object e) => e);
      expect(wrapped, isA<PhotoStageError>());
      expect(classifyPhotoFailure(wrapped as Object, PhotoStage.pick).code, 'save-StateError');
      final again = await photoStage<int>(PhotoStage.pick, () async => throw wrapped).then<Object>((_) => 0, onError: (Object e) => e);
      expect(identical(again, wrapped), isTrue);
    });
  });

  group('encoded form', () {
    test('round-trips through the controller string', () {
      const failure = PhotoFailure(
        stage: PhotoStage.encode,
        type: 'ArgumentError',
        origin: PhotoOrigin.camera,
      );
      final parsed = PhotoFailure.parse(failure.encoded)!;
      expect(parsed.code, failure.code);
      expect(parsed.origin, PhotoOrigin.camera);
      expect(parsed.reason, isNull);
      final intake = PhotoFailure.parse(
        const PhotoFailure(stage: PhotoStage.pick, type: 'tooLarge', reason: ImageIntakeReason.tooLarge).encoded,
      )!;
      expect(intake.reason, ImageIntakeReason.tooLarge);
    });

    test('rejects other strings', () {
      expect(PhotoFailure.parse('too_small'), isNull);
      expect(PhotoFailure.parse('fail:nope:x::'), isNull);
      expect(PhotoFailure.parse('fail:enc::'), isNull);
    });
  });

  test('journal entry names the stage, the error type and the top package frames only', () {
    final error = ArgumentError('lib failed at /data/app/~~x/base.apk');
    final failure = classifyPhotoFailure(error, PhotoStage.encode, origin: PhotoOrigin.gallery);
    final entry = photoFailureJournal(
      error,
      failure,
      StackTrace.fromString('#0 f (package:busard_media/src/jpeg/jpeg_encoder_native.dart:25:11)\n#1 g (dart:isolate)'),
    );
    expect(entry, startsWith('enc-ArgumentError gallery ArgumentError'));
    expect(entry, contains('@ package:busard_media.src.jpeg.jpeg_encoder_native.dart:25'));
    expect(entry, isNot(contains('/data/app')));
  });
}
