import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> _json() => Directory('lib/i18n').listSync().whereType<File>().where((f) => f.path.endsWith('.i18n.json'));

void main() {
  test('no string uses a glyph missing from the bundled font', () {
    const missing = ['›', '‹', '→', '←', '✓', '✔', '✕', '▸', '▾', '▶', '●', '⚠'];
    for (final file in _json()) {
      final text = file.readAsStringSync();
      for (final glyph in missing) {
        expect(text.contains(glyph), isFalse, reason: '${file.path} contains $glyph');
      }
    }
  });

  test('the privacy text does not mention an e-mail account', () {
    final text = File('lib/i18n/privacy_fr.i18n.json').readAsStringSync().toLowerCase();
    expect(text.contains('email'), isFalse);
    expect(text.contains('e-mail') && text.contains('(email'), isFalse);
    expect(text.contains('votre compte (email'), isFalse);
  });

  test('the e-mail appears only in registration, administration and privacy strings', () {
    final pattern = RegExp(r'e-?mail', caseSensitive: false);
    const allowedFiles = {'auth_fr.i18n.json', 'admin_fr.i18n.json', 'privacy_fr.i18n.json'};
    final allowed = RegExp(r"(pas d'e-mail|sans e-mail|sans adresse e-mail)", caseSensitive: false);
    for (final file in _json()) {
      final name = file.uri.pathSegments.last;
      for (final line in file.readAsLinesSync()) {
        if (pattern.hasMatch(line) && !allowedFiles.contains(name)) {
          expect(allowed.hasMatch(line), isTrue, reason: '${file.path}: $line');
        }
      }
    }
    final privacy = File('lib/i18n/privacy_fr.i18n.json').readAsStringSync();
    expect(privacy, contains('Ils ne sont visibles que de vous et des administrateurs'));
    expect(privacy, contains('Aucun e-mail ne vous est envoyé'));
    final login = File('lib/i18n/auth_fr.i18n.json').readAsStringSync();
    expect(login, contains('Visibles des seuls administrateurs'));
  });

  test('no string claims that a position is blurred', () {
    final pattern = RegExp(r'flout|brouill|position (approximative|décalée|dégradée)', caseSensitive: false);
    final photo = RegExp(r'photo|carte illisible|floue');
    for (final file in _json()) {
      for (final line in file.readAsLinesSync()) {
        if (pattern.hasMatch(line)) {
          expect(photo.hasMatch(line), isTrue, reason: '${file.path}: $line');
        }
      }
    }
  });
}
