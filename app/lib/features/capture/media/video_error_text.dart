import '../../../i18n/strings.g.dart';

String videoErrorMessage(String code) => switch (code) {
  'unsupportedPlatform' => t.capture.video_error.unsupportedPlatform,
  'unsupportedInput' => t.capture.video_error.unsupportedInput,
  'tooShort' => t.capture.video_error.tooShort,
  'tooLong' => t.capture.video_error.tooLong,
  'hdrUnsupported' => t.capture.video_error.hdrUnsupported,
  'busy' => t.capture.video_error.busy,
  'outputInvalid' => t.capture.video_error.outputInvalid,
  _ => t.capture.video_error.encoderFailed,
};
