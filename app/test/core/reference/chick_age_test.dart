import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/reference/chick_age.dart';

void main() {
  test('98 mm wing of a Montagu harrier chick is 14 days old', () {
    expect(chickAgeDays(species: 'pygargus', wingMm: 98), 14);
  });

  test('a wing outside the table range gives no age', () {
    expect(chickAgeDays(species: 'pygargus', wingMm: 300), isNull);
    expect(chickAgeDays(species: 'pygargus', wingMm: 10), isNull);
  });

  test('species without a table or missing wing give no age', () {
    expect(chickAgeDays(species: 'macrourus', wingMm: 98), isNull);
    expect(chickAgeDays(species: 'unknown', wingMm: 98), isNull);
    expect(chickAgeDays(species: 'pygargus', wingMm: null), isNull);
  });

  test('table is read per species', () {
    expect(chickAgeDays(species: 'aeruginosus', wingMm: 98), 15);
    expect(chickAgeDays(species: 'cyaneus', wingMm: 252), 32);
  });

  test('birth date is the measure date minus the age', () {
    final birth = chickBirthDate(DateTime.utc(2026, 6, 15), 14);
    expect(birth, DateTime.utc(2026, 6, 1));
    expect(chickBirthDate(DateTime.utc(2026, 6, 15), null), isNull);
  });
}
