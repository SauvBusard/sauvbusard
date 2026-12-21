import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/capture/capture_validation.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

final _now = DateTime(2026, 6, 15, 10);

CaptureInput _input({
  DateTime? observedAt,
  String count = '1',
  String tagStatus = 'undefined',
  String wing = '',
  String ring = '',
  String notes = '',
}) {
  return CaptureInput(
    observedAt: observedAt ?? _now,
    now: _now,
    countText: count,
    tagStatus: tagStatus,
    wingTagCode: wing,
    ringNumber: ring,
    notes: notes,
  );
}

void main() {
  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));

  test('defaults are valid', () {
    expect(validateCapture(_input()), isEmpty);
  });

  test('count must be at least 1', () {
    expect(validateCapture(_input(count: '0')), ['Au moins 1']);
    expect(validateCapture(_input(count: '')), isNotEmpty);
    expect(validateCapture(_input(count: '1000')), isNotEmpty);
  });

  test('wing tag is limited to 16 characters only when the tag was read', () {
    final long = 'A' * 20;
    expect(
      validateCapture(_input(tagStatus: 'read', wing: long)),
      ['16 caractères maximum'],
    );
    expect(validateCapture(_input(tagStatus: 'no', wing: long)), isEmpty);
    expect(validateCapture(_input(tagStatus: 'read', wing: 'R12')), isEmpty);
  });

  test('a date in the future is refused beyond the tolerance', () {
    expect(
      validateCapture(_input(observedAt: _now.add(const Duration(days: 1)))),
      ['La date ne peut pas être dans le futur'],
    );
    expect(
      validateCapture(_input(observedAt: _now.add(const Duration(minutes: 4)))),
      isEmpty,
    );
  });
}
