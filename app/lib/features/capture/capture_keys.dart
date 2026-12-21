abstract final class CaptureKeys {
  static const fab = 'capture.fab';
  static const screen = 'capture.screen';
  static const locationSummary = 'capture.location.summary';
  static const locationEditOnMap = 'capture.location.edit_on_map';
  static const locationRetry = 'capture.location.retry';
  static const gpsDenied = 'capture.gps_denied';
  static const datetime = 'capture.datetime';
  static const species = 'capture.species';
  static const sex = 'capture.sex';
  static const behaviour = 'capture.behaviour';
  static const tagStatus = 'capture.tag_status';
  static const wingTagCode = 'capture.wing_tag_code';
  static const ringNumber = 'capture.ring_number';
  static const melanistic = 'capture.melanistic';
  static const count = 'capture.count';
  static const countInc = 'capture.count.inc';
  static const countDec = 'capture.count.dec';
  static const notes = 'capture.notes';
  static const sensitiveHint = 'capture.sensitive_hint';
  static const photoAdd = 'capture.photo.add';
  static const photoSourceCamera = 'capture.photo.source.camera';
  static const photoSourceGallery = 'capture.photo.source.gallery';
  static const validationError = 'capture.validation_error';
  static const save = 'capture.save';
  static const saved = 'capture.saved';

  static String photoThumb(int i) => 'capture.photo.thumb.$i';
  static String photoRemove(int i) => 'capture.photo.remove.$i';
  static String photoBlur(int i) => 'capture.photo.blur.$i';

  static const pickerScreen = 'location_picker.screen';
  static const pickerMap = 'location_picker.map';
  static const pickerCoords = 'location_picker.coords';
  static const pickerConfirm = 'location_picker.confirm';
  static const pickerRecenter = 'location_picker.recenter';
  static const pickerCancel = 'location_picker.cancel';

  static const editorScreen = 'photo_editor.screen';
  static const editorRotate = 'photo_editor.rotate';
  static const editorCrop = 'photo_editor.crop';
  static const editorCropCancel = 'photo_editor.crop_cancel';
  static const editorBrightness = 'photo_editor.brightness';
  static const editorDone = 'photo_editor.done';
  static const editorCancel = 'photo_editor.cancel';
  static const editorPreview = 'photo_editor.preview';
}
