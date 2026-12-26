import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/onboarding/changelog.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';

import '../../../tool/store/release_notes.dart';

void main() {
  final json =
      jsonDecode(File('lib/i18n/whatsNew_fr.i18n.json').readAsStringSync()) as Map<String, dynamic>;

  test('every changelog version has texts and a store summary', () {
    final keys = (json['versions'] as Map<String, dynamic>).keys.toSet();
    expect({for (final e in changelog) 'v${e.version.replaceAll('.', '_')}'}, keys);
    for (final e in changelog) {
      expect(parseVersion(e.version), isNotNull);
      expect(e.items(), isNotEmpty);
    }
  });

  test('store release notes follow the latest changelog version', () {
    expect(drift('..'), isEmpty);
    final latest = latestReleaseNotes(File('lib/i18n/whatsNew_fr.i18n.json').readAsStringSync());
    expect(
      latest.version,
      changelog
          .map((e) => e.version)
          .reduce((a, b) => compareVersions(parseVersion(a)!, parseVersion(b)!) >= 0 ? a : b),
    );
  });

  test('news tags point to a declared changelog version', () {
    final versions = {for (final e in changelog) e.version};
    for (final chapter in tutorialChapters) {
      for (final step in chapter.steps) {
        if (step.news == null) continue;
        expect(versions, contains(step.news), reason: '${chapter.id}.${step.id}');
      }
    }
  });

  group('changelogSince', () {
    test('unknown or dev build shows nothing', () {
      expect(changelogSince(null, 'dev'), isEmpty);
    });

    test('never seen shows everything up to the current version', () {
      expect(changelogSince(null, '9.9.9').map((e) => e.version), contains('0.2.7'));
    });

    test('already seen or older build shows nothing', () {
      expect(changelogSince('0.2.7', '0.2.7'), isEmpty);
      expect(changelogSince('0.2.6', '0.2.6'), isEmpty);
      expect(changelogSince('0.2.6', '0.2.7').map((e) => e.version), ['0.2.7']);
    });
  });
}
