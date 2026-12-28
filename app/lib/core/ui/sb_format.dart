abstract final class SbFormat {
  static const nbsp = '\u00A0';
  static const _months = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  static const _compass = [
    'nord',
    'nord-est',
    'est',
    'sud-est',
    'sud',
    'sud-ouest',
    'ouest',
    'nord-ouest',
  ];

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String integer(num value) {
    final negative = value < 0;
    final digits = value.abs().round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(nbsp);
      buffer.write(digits[i]);
    }
    return '${negative ? '\u2212' : ''}$buffer';
  }

  static String decimal(num value, {int digits = 2}) {
    final fixed = value.abs().toStringAsFixed(digits);
    final parts = fixed.split('.');
    final whole = integer(int.parse(parts[0]));
    final sign = value < 0 && double.parse(fixed) != 0 ? '\u2212' : '';
    return digits == 0 ? '$sign$whole' : '$sign$whole,${parts[1]}';
  }

  static String percent(num ratio, {int digits = 0}) =>
      '${decimal(ratio * 100, digits: digits)}$nbsp%';

  static String measure(num value, String unit, {int digits = 0}) =>
      '${decimal(value, digits: digits)}$nbsp$unit';

  static String distance(num meters) {
    if (meters < 1000) return '${integer(meters)}${nbsp}m';
    return '${decimal(meters / 1000, digits: 1)}${nbsp}km';
  }

  static String accuracy(num meters) => '\u00B1$nbsp${integer(meters)}${nbsp}m';

  static String date(DateTime value) => '${_two(value.day)}/${_two(value.month)}/${value.year}';

  static String shortDate(DateTime value) => '${_two(value.day)}/${_two(value.month)}';

  static String time(DateTime value) => '${_two(value.hour)}:${_two(value.minute)}';

  static String dateTime(DateTime value) => '${date(value)} ${time(value)}';

  static String isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${_two(value.month)}-${_two(value.day)}';

  static String localDay(DateTime value) => isoDate(value.toLocal());

  static DateTime? parseIsoDate(String? value) => value == null ? null : DateTime.tryParse(value);

  static String fileStamp(DateTime value) {
    final utc = value.toUtc();
    return '${utc.year}${_two(utc.month)}${_two(utc.day)}-${_two(utc.hour)}${_two(utc.minute)}';
  }

  static String longDate(DateTime value) =>
      '${value.day == 1 ? '1er' : value.day} ${_months[value.month - 1]} ${value.year}';

  static String dayMonth(DateTime value) =>
      '${value.day == 1 ? '1er' : value.day} ${_months[value.month - 1]}';

  static String monthYear(DateTime value) => '${_months[value.month - 1]} ${value.year}';

  static String duration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${_two(s)}';
  }

  static String coordinate(double value, {int digits = 5}) => decimal(value, digits: digits);

  static String coordinates(double lat, double lng) =>
      '${coordinate(lat)} \u00B7 ${coordinate(lng)}';

  static String bearing(double degrees) {
    final d = ((degrees % 360) + 360) % 360;
    final index = ((d + 22.5) ~/ 45) % 8;
    return '${d.round()}\u00B0$nbsp${_compass[index]}';
  }

  static String relativeDay(
    DateTime value,
    DateTime now, {
    required String today,
    required String yesterday,
  }) {
    final a = DateTime(value.year, value.month, value.day);
    final b = DateTime(now.year, now.month, now.day);
    final diff = b.difference(a).inDays;
    if (diff == 0) return today;
    if (diff == 1) return yesterday;
    return value.year == now.year ? dayMonth(value) : '${dayMonth(value)} ${value.year}';
  }
}
