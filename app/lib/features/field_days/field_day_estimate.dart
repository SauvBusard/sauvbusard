import '../map/geo.dart';

const roadFactor = 1.3;

class FieldPoint {
  const FieldPoint({required this.at, required this.lat, required this.lon});

  final DateTime at;
  final double lat;
  final double lon;
}

class FieldDayEstimate {
  const FieldDayEstimate({
    required this.km,
    required this.partial,
    required this.points,
  });

  final int km;
  final bool partial;
  final int points;

  @override
  bool operator ==(Object other) =>
      other is FieldDayEstimate &&
      other.km == km &&
      other.partial == partial &&
      other.points == points;

  @override
  int get hashCode => Object.hash(km, partial, points);
}

String localDay(DateTime at) {
  final l = at.toLocal();
  return '${l.year.toString().padLeft(4, '0')}-'
      '${l.month.toString().padLeft(2, '0')}-'
      '${l.day.toString().padLeft(2, '0')}';
}

FieldDayEstimate? estimateFieldDay(
  Iterable<FieldPoint> points,
  String day, {
  ({double lat, double lon})? home,
}) {
  final sorted = [
    for (final p in points)
      if (localDay(p.at) == day) p,
  ]..sort((a, b) => a.at.compareTo(b.at));
  if (sorted.isEmpty) return null;
  var meters = 0.0;
  for (var i = 1; i < sorted.length; i++) {
    meters += distanceMeters(
      sorted[i - 1].lat,
      sorted[i - 1].lon,
      sorted[i].lat,
      sorted[i].lon,
    );
  }
  if (home != null) {
    meters += distanceMeters(home.lat, home.lon, sorted.first.lat, sorted.first.lon);
    meters += distanceMeters(sorted.last.lat, sorted.last.lon, home.lat, home.lon);
  }
  return FieldDayEstimate(
    km: (meters * roadFactor / 1000).round(),
    partial: home == null,
    points: sorted.length,
  );
}

({bool valid, int? minutes}) parseHoursToMinutes(String input) {
  final text = input.trim().replaceAll(',', '.');
  if (text.isEmpty) return (valid: true, minutes: null);
  final hours = double.tryParse(text);
  if (hours == null || !hours.isFinite || hours < 0 || hours > 24) {
    return (valid: false, minutes: null);
  }
  return (valid: true, minutes: (hours * 60).round());
}

String formatHours(int minutes) {
  final tenths = (minutes / 6).round() / 10;
  final text = tenths == tenths.roundToDouble()
      ? tenths.toStringAsFixed(0)
      : tenths.toStringAsFixed(1);
  return text.replaceAll('.', ',');
}

String formatHoursInput(int? minutes) {
  if (minutes == null) return '';
  final hours = minutes / 60;
  final text = hours == hours.roundToDouble()
      ? hours.toStringAsFixed(0)
      : hours.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  return text.replaceAll('.', ',');
}
