import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/map/geo.dart';

void main() {
  test('distance between two known points', () {
    final d = distanceMeters(48.68, 5.89, 48.68, 5.9);
    expect(d, closeTo(735, 15));
  });

  test('bearing is clockwise from north', () {
    expect(bearingDegrees(48, 6, 49, 6), closeTo(0, 0.5));
    expect(bearingDegrees(48, 6, 48, 7), closeTo(90, 1));
    expect(bearingDegrees(48, 6, 47, 6), closeTo(180, 0.5));
    expect(bearingDegrees(48, 6, 48, 5), closeTo(270, 1));
  });

  test('direction codes cover the compass', () {
    expect(directionCode(0), 'n');
    expect(directionCode(44), 'ne');
    expect(directionCode(180), 's');
    expect(directionCode(359), 'n');
    expect(directionCode(271), 'w');
  });

  test('distance formatting uses French decimals', () {
    expect(formatDistance(850), '850 m');
    expect(formatDistance(2340), '2,3 km');
    expect(formatDistance(12000), '12,0 km');
  });

  test('blur cell is a square of the grid size around its centre', () {
    final corners = blurCellCorners(48.7, 6.2, 5000);
    expect(corners, hasLength(4));
    final height = distanceMeters(
      corners[0].latitude,
      corners[0].longitude,
      corners[3].latitude,
      corners[3].longitude,
    );
    final width = distanceMeters(
      corners[0].latitude,
      corners[0].longitude,
      corners[1].latitude,
      corners[1].longitude,
    );
    expect(height, closeTo(5000, 60));
    expect(width, closeTo(5000, 60));
  });
}
