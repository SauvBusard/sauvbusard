import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/sb_format.dart';

void main() {
  final at = DateTime(2026, 3, 4, 9, 5);

  test('date formats', () {
    expect(SbFormat.date(at), '04/03/2026');
    expect(SbFormat.dateTime(at), '04/03/2026 09:05');
    expect(SbFormat.isoDate(at), '2026-03-04');
    expect(SbFormat.isoDate(DateTime(987, 1, 2)), '0987-01-02');
    expect(
      SbFormat.localDay(DateTime.utc(2026, 3, 4, 12)),
      SbFormat.isoDate(DateTime.utc(2026, 3, 4, 12).toLocal()),
    );
  });

  test('parseIsoDate', () {
    expect(SbFormat.parseIsoDate(null), isNull);
    expect(SbFormat.parseIsoDate('nope'), isNull);
    expect(SbFormat.parseIsoDate('2026-03-04'), DateTime(2026, 3, 4));
  });

  test('fileStamp uses UTC', () {
    expect(
      SbFormat.fileStamp(DateTime.utc(2026, 12, 4, 9, 5)),
      '20261204-0905',
    );
  });
}
