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

enum CaptureField { datetime, count, wingTag, ring, notes }

class CaptureIssue {
  const CaptureIssue(this.field, this.message);

  final CaptureField field;
  final String message;
}

List<String> validateCapture(CaptureInput input) => [
  for (final issue in validateCaptureFields(input)) issue.message,
];

List<CaptureIssue> validateCaptureFields(CaptureInput input) {
  final errors = <CaptureIssue>[];
  final count = int.tryParse(input.countText.trim());
  if (count == null) {
    errors.add(CaptureIssue(CaptureField.count, t.capture.validation.count_invalid));
  } else if (count < 1) {
    errors.add(CaptureIssue(CaptureField.count, t.capture.validation.count_min));
  } else if (count > 999) {
    errors.add(CaptureIssue(CaptureField.count, t.capture.validation.count_max));
  }
  if (input.tagStatus == 'read') {
    if (input.wingTagCode.trim().length > 16) {
      errors.add(CaptureIssue(CaptureField.wingTag, t.capture.validation.wing_tag_max));
    }
    if (input.ringNumber.trim().length > 32) {
      errors.add(CaptureIssue(CaptureField.ring, t.capture.validation.ring_max));
    }
  }
  if (input.notes.length > 2000) {
    errors.add(CaptureIssue(CaptureField.notes, t.capture.validation.notes_max));
  }
  final limit = input.now.add(const Duration(minutes: futureToleranceMinutes));
  if (input.observedAt.isAfter(limit)) {
    errors.add(CaptureIssue(CaptureField.datetime, t.capture.validation.future));
  }
  return errors;
}
