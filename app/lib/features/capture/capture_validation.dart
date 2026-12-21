import '../../i18n/strings.g.dart';

const futureToleranceMinutes = 5;

class CaptureInput {
  const CaptureInput({
    required this.observedAt,
    required this.now,
    required this.countText,
    required this.tagStatus,
    required this.wingTagCode,
    required this.ringNumber,
    required this.notes,
  });

  final DateTime observedAt;
  final DateTime now;
  final String countText;
  final String tagStatus;
  final String wingTagCode;
  final String ringNumber;
  final String notes;
}

List<String> validateCapture(CaptureInput input) {
  final errors = <String>[];
  final count = int.tryParse(input.countText.trim());
  if (count == null) {
    errors.add(t.capture.validation.count_invalid);
  } else if (count < 1) {
    errors.add(t.capture.validation.count_min);
  } else if (count > 999) {
    errors.add(t.capture.validation.count_max);
  }
  if (input.tagStatus == 'read') {
    if (input.wingTagCode.trim().length > 16) {
      errors.add(t.capture.validation.wing_tag_max);
    }
    if (input.ringNumber.trim().length > 32) {
      errors.add(t.capture.validation.ring_max);
    }
  }
  if (input.notes.length > 2000) {
    errors.add(t.capture.validation.notes_max);
  }
  final limit = input.now.add(const Duration(minutes: futureToleranceMinutes));
  if (input.observedAt.isAfter(limit)) {
    errors.add(t.capture.validation.future);
  }
  return errors;
}
