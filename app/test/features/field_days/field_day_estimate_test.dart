import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/field_days/field_day_estimate.dart';

import 'package:sauvbusard/core/ui/sb_format.dart';
import '../../support/test_app.dart';

FieldPoint _p(int h, double lat, double lon, {int day = 15, int min = 0}) =>
    FieldPoint(at: DateTime(2026, 6, day, h, min), lat: lat, lon: lon);

void main() {
  const home = (lat: 48.675, lon: 5.892);
  final a = _p(8, 48.68, 5.89);
  final b = _p(9, 48.70, 5.95);
  final c = _p(11, 48.66, 5.99);

  group('estimateFieldDay', () {
    test('returns null without points of the day', () {
      expect(estimateFieldDay(const [], '2026-06-15', home: home), isNull);
      expect(estimateFieldDay([_p(8, 48.68, 5.89, day: 14)], '2026-06-15'), isNull);
    });

    test('sums successive legs, sorted by time, and flags partial without home', () {
      final result = estimateFieldDay([c, a, b], '2026-06-15')!;
      expect(result.km, 13);
      expect(result.partial, isTrue);
      expect(result.points, 3);
    });

    test('adds the round trip from the home commune centroid', () {
      final result = estimateFieldDay([c, a, b], '2026-06-15', home: home)!;
      expect(result.km, 24);
      expect(result.partial, isFalse);
    });

    test('a single point with a home commune is a round trip', () {
      expect(estimateFieldDay([a], '2026-06-15', home: home)!.km, 1);
      expect(estimateFieldDay([a], '2026-06-15')!.km, 0);
    });

    test('keeps only points whose local date is the day', () {
      final lateEvening = _p(23, 48.80, 6.10, day: 14, min: 59);
      final midnight = FieldPoint(at: DateTime(2026, 6, 15), lat: 48.68, lon: 5.89);
      final justBefore = FieldPoint(
        at: DateTime(2026, 6, 14, 23, 59, 59),
        lat: 48.9,
        lon: 6.3,
      );
      final result = estimateFieldDay(
        [lateEvening, justBefore, midnight, b],
        '2026-06-15',
      )!;
      expect(result.points, 2);
      expect(result.km, 6);
    });

    test('uses the device local date of UTC instants', () {
      final instant = DateTime.utc(2026, 6, 15, 9);
      expect(SbFormat.localDay(instant), instant.toLocal().toString().substring(0, 10));
    });
  });

  group('hours', () {
    test('parses decimal comma and dot into minutes', () {
      expect(parseHoursToMinutes('4,5'), (valid: true, minutes: 270));
      expect(parseHoursToMinutes('4.5'), (valid: true, minutes: 270));
      expect(parseHoursToMinutes(' 8 '), (valid: true, minutes: 480));
      expect(parseHoursToMinutes('0,25'), (valid: true, minutes: 15));
      expect(parseHoursToMinutes('24'), (valid: true, minutes: 1440));
      expect(parseHoursToMinutes(''), (valid: true, minutes: null));
    });

    test('rejects out of range and garbage', () {
      expect(parseHoursToMinutes('24,5').valid, isFalse);
      expect(parseHoursToMinutes('-1').valid, isFalse);
      expect(parseHoursToMinutes('abc').valid, isFalse);
    });

    test('formats minutes back to hours with a comma', () {
      expect(formatHoursInput(270), '4,5');
      expect(formatHoursInput(480), '8');
      expect(formatHoursInput(null), '');
      expect(formatHours(270), '4,5');
      expect(formatHours(1500), '25');
      expect(formatHours(0), '0');
    });
  });

  group('commune centroid', () {
    test('Toul 54528 and Nancy 54395 are computed from the bundled polygons', () {
      final toul = testGazetteer.centroidOf('54528')!;
      final nancy = testGazetteer.centroidOf('54395')!;
      expect((toul.lat, toul.lon), (48.687, 5.895));
      expect((nancy.lat, nancy.lon), (48.69, 6.175));
    });

    test('the fake GPS point round trip from the Toul centroid is about 2 km', () {
      final toul = testGazetteer.centroidOf('54528')!;
      final result = estimateFieldDay(
        [FieldPoint(at: DateTime(2026, 6, 15, 9), lat: 48.68, lon: 5.89)],
        '2026-06-15',
        home: toul,
      )!;
      expect(result.km, 2);
    });

    test('unknown INSEE has no centroid', () {
      expect(testGazetteer.centroidOf('00000'), isNull);
    });

    test('search folds accents and case', () {
      final names = testGazetteer.search('toul').map((c) => c.insee);
      expect(names, contains('54528'));
      expect(testGazetteer.search('ÉPINAL').map((c) => c.insee), contains('88160'));
    });
  });
}
