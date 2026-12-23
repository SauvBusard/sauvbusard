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

  test('accounts have no e-mail field anywhere in the strings', () {
    final pattern = RegExp(r'e-?mail', caseSensitive: false);
    final allowed = RegExp(r"(pas d'e-mail|sans e-mail|sans adresse e-mail)", caseSensitive: false);
    for (final file in _json()) {
      for (final line in file.readAsLinesSync()) {
        if (pattern.hasMatch(line)) {
          expect(allowed.hasMatch(line), isTrue, reason: '${file.path}: $line');
        }
      }
    }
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
