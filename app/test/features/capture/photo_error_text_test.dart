import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/image_intake.dart';
import 'package:sauvbusard/core/device/photo_failure.dart';
import 'package:sauvbusard/features/capture/media/image_intake_text.dart';

void main() {
  test('every stage gets its own specific message and a code line, never the bare generic sentence', () {
    final messages = <String>{};
    for (final stage in PhotoStage.values) {
      final text = photoFailureText(PhotoFailure(stage: stage, type: 'ArgumentError', origin: PhotoOrigin.gallery));
      expect(text, contains('\nCode : ${stage.short}-ArgumentError'));
      expect(text, isNot(contains("Cette photo n'a pas pu être lue")));
      messages.add(text.split('\n').first);
    }
    expect(messages, hasLength(PhotoStage.values.length));
  });

  test('typed intake reasons keep their dedicated advice and add the code line', () {
    final text = photoFailureText(
      const PhotoFailure(
        stage: PhotoStage.pick,
        type: 'unsupportedFormat',
        reason: ImageIntakeReason.unsupportedFormat,
        origin: PhotoOrigin.gallery,
      ),
    );
    expect(text, contains("son format n'est pas pris en charge"));
    expect(text, contains('« Prendre une photo »'));
    expect(text, endsWith('Code : pick-unsupportedFormat'));
  });

  test('the controller string round-trips into the same text, an unknown string gives no text', () {
    const failure = PhotoFailure(stage: PhotoStage.encode, type: 'ArgumentError', origin: PhotoOrigin.camera);
    expect(photoErrorText(failure.encoded), photoFailureText(failure));
    expect(photoErrorText('failed'), isNull);
  });

  test('the origin decides which other route is suggested', () {
    final fromCamera = photoFailureText(const PhotoFailure(stage: PhotoStage.decode, type: 'X', origin: PhotoOrigin.camera));
    final fromGallery = photoFailureText(const PhotoFailure(stage: PhotoStage.decode, type: 'X', origin: PhotoOrigin.gallery));
    expect(fromCamera, contains('Choisir dans la galerie'));
    expect(fromGallery, contains('Prendre une photo'));
  });
}
