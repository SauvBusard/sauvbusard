import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/glossary/glossary_data.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

Map<String, dynamic> _section(Map<String, dynamic> fixture, String key) =>
    fixture[key] as Map<String, dynamic>;

void main() {
  final fixture =
      jsonDecode(File('../qa/fixtures/glossaire.json').readAsStringSync())
          as Map<String, dynamic>;

  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));

  test('every field label and help equals the shared fixture', () {
    final fields = _section(fixture, 'fields');
    expect(glossaryFieldIds, fields.keys.toList());
    for (final entry in fields.entries) {
      final value = entry.value as Map<String, dynamic>;
      expect(glossaryFieldLabel(entry.key), value['label'], reason: entry.key);
      expect(glossaryFieldHelp(entry.key), value['help'], reason: entry.key);
    }
  });

  test('every list option label, code and help equals the fixture', () {
    final lists = _section(fixture, 'lists');
    expect(
      glossaryLists.map((l) => l.id).toList(),
      lists.keys.toList(),
    );
    for (final list in glossaryLists) {
      final options = lists[list.id] as Map<String, dynamic>;
      expect(list.codes, options.keys.toList(), reason: list.id);
      for (final code in list.codes) {
        final value = options[code] as Map<String, dynamic>;
        final reason = '${list.id}.$code';
        expect(list.label(code), value['label'], reason: reason);
        expect(glossaryOptionCode(list.id, code) ?? '', value['code'], reason: reason);
        expect(glossaryOptionHelp(list.id, code) ?? '', value['help'], reason: reason);
        if (list.id == 'breeding_index') {
          expect(breedingGroupOf(int.parse(code)), value['group'], reason: reason);
        }
      }
    }
  });

  test('every breeding group equals the fixture', () {
    final groups = _section(fixture, 'breeding_groups');
    expect(breedingGroupIds, groups.keys.toList());
    for (final entry in groups.entries) {
      final value = entry.value as Map<String, dynamic>;
      expect(breedingGroupLabel(entry.key), value['label'], reason: entry.key);
      expect(breedingGroupHelp(entry.key), value['help'], reason: entry.key);
    }
  });

  test('every term equals the fixture', () {
    final terms = _section(fixture, 'terms');
    expect(glossaryTermIds, terms.keys.toList());
    for (final entry in terms.entries) {
      final value = entry.value as Map<String, dynamic>;
      expect(glossaryTermName(entry.key), value['term'], reason: entry.key);
      expect(glossaryTermHelp(entry.key), value['help'], reason: entry.key);
    }
  });

  test('search ignores case and accents', () {
    final sections = buildGlossary();
    final hits = filterGlossary(sections, 'TAQUET');
    final ids = [for (final s in hits) for (final e in s.entries) e.id];
    expect(ids, contains('nest_type.hack'));
    expect(
      [for (final s in filterGlossary(sections, 'oeufs')) for (final e in s.entries) e.id],
      contains('laying_code.OBS'),
    );
    expect(filterGlossary(sections, 'zzzzqq'), isEmpty);
  });
}
