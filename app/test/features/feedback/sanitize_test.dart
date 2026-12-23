import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/feedback/sanitize.dart';

void main() {
  final fixture = jsonDecode(
    File('../qa/fixtures/feedback/sanitize.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final names = [
    for (final n in fixture['names'] as List<dynamic>) n as String,
  ];

  group('jeu partagé', () {
    for (final c in fixture['cases'] as List<dynamic>) {
      final item = c as Map<String, dynamic>;
      test(item['name'], () {
        expect(
          item['mode'] == 'text'
              ? sanitizeText(item['input'] as String, names: names)
              : sanitizeLogs(item['input'] as String, names: names),
          item['expected'],
        );
      });
    }
  });

  test('garde les 300 dernières lignes', () {
    final raw = [
      for (var i = 0; i < 400; i++)
        'ligne $i ${i.isOdd ? 'impaire' : 'paire'}\n',
    ].join();
    final lines = sanitizeLogs(raw).split('\n');
    expect(lines, hasLength(feedbackMaxLines));
    expect(lines.first, 'ligne 100 paire');
    expect(lines.last, 'ligne 399 impaire');
  });

  test('tronque les lignes longues', () {
    expect(sanitizeLine('a ' * 400).runes.length, feedbackMaxLineChars);
  });

  test('cas adverses : aucun secret ne survit', () {
    const raw = '''
12:00:00.000 D Authorization:Bearer eyJabc.def.ghi
12:00:00.001 D set-cookie: sb=1
12:00:00.002 I POST /api/v1/auth/login password="pa ss" pseudonym=Camille
12:00:00.003 I nids 48.7,6.2000 et 49.12345;6.98765
12:00:00.004 I joindre camille@example.test au 0612345678
12:00:00.005 W PAT sbp_x1 code=987654 reset_code=ABCD-EFGH
12:00:00.006 I https://tile.example.test/a/b.png?token=abc&lat=48.1
12:00:00.007 I farmer_contact = 'M. Dupont, 3 rue X'
''';
    final out = sanitizeLogs(raw, names: ['camille']);
    for (final leak in [
      'eyJ',
      'sb=1',
      'pa ss',
      'Camille',
      '49.12345',
      '6.98765',
      'camille@',
      '0612345678',
      'sbp_',
      '987654',
      'ABCD',
      'token=abc',
      'Dupont',
    ]) {
      expect(out, isNot(contains(leak)), reason: leak);
    }
    expect(out.split('\n'), hasLength(8));
  });

  test('un nom avec des caractères spéciaux est échappé', () {
    expect(
      sanitizeLine('vu par a.b+c (test)', names: ['a.b+c']),
      'vu par <pseudo> (test)',
    );
  });
}
