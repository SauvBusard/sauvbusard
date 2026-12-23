import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/log/app_log.dart';

void main() {
  test('regroupe les lignes consécutives semblables avec un compteur', () {
    final log = AppLog(now: () => DateTime(2026, 1, 1, 12));
    for (final colour in ['#ff0000', '#00ff00', 'rgb(1, 2, 3)']) {
      log.add('W', 'Style fill-color $colour unsupported');
    }
    log.add('W', 'tuile 14/8/5 absente');
    log.add('W', 'tuile 14/8/6 absente');
    log.add('I', 'démarrage');
    log.add('W', 'tuile 14/8/7 absente');
    expect(log.lines, [
      '12:00:00.000 W Style fill-color #ff0000 unsupported (×3)',
      '12:00:00.000 W tuile 14/8/5 absente (×2)',
      '12:00:00.000 I démarrage',
      '12:00:00.000 W tuile 14/8/7 absente',
    ]);
  });

  test('reste borné avec des lignes distinctes', () {
    final log = AppLog(capacity: 3);
    for (final word in ['un', 'deux', 'trois', 'quatre']) {
      log.add('I', word);
    }
    expect(log.lines.map((l) => l.split(' ').last), [
      'deux',
      'trois',
      'quatre',
    ]);
  });
}
