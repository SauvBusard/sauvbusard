import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';

typedef GlossaryList = ({
  String id,
  String fieldId,
  List<String> codes,
  String Function(String code) label,
});

String layingCodeLabel(String code) =>
    t.glossary.laying_code_labels[code] ?? code;

String _breedingLabel(String code) => breedingLabel(int.parse(code));

final List<GlossaryList> glossaryLists = [
  (
    id: 'sheet_type',
    fieldId: 'sheet_type',
    codes: codes.sheetTypes,
    label: sheetTypeLabel,
  ),
  (
    id: 'nest_type',
    fieldId: 'nest_type',
    codes: codes.nestTypes,
    label: nestTypeLabel,
  ),
  (
    id: 'habitat',
    fieldId: 'habitat',
    codes: codes.habitats,
    label: habitatLabel,
  ),
  (
    id: 'protection_method',
    fieldId: 'protection_method',
    codes: codes.protectionMethods,
    label: protectionMethodLabel,
  ),
  (
    id: 'laying_code',
    fieldId: 'laying_code',
    codes: codes.layingCodes,
    label: layingCodeLabel,
  ),
  (
    id: 'adult_identity',
    fieldId: 'adult_identity',
    codes: codes.adultIdentities,
    label: adultIdentityLabel,
  ),
  (
    id: 'date_precision',
    fieldId: 'harvest_precision',
    codes: codes.datePrecisions,
    label: datePrecisionLabel,
  ),
  (
    id: 'breeding_index',
    fieldId: 'breeding_index',
    codes: [for (final i in codes.breedingIndices) '$i'],
    label: _breedingLabel,
  ),
];

const glossaryFieldIds = <String>[
  'sheet_type',
  'nest_type',
  'habitat',
  'local_code',
  'national_code',
  'status',
  'harvest_precision',
  'brood_stage',
  'laying_code',
  'protection_method',
  'stakes',
  'moves',
  'adult_identity',
  'tag_code',
  'melanistic',
  'wing_mm',
  'chicks_ringed',
  'drone_used',
  'drone_flights',
  'harvest_on',
  'eggs_unhatched',
  'fledged_before_harvest',
  'fledged_after_harvest',
  'fledged_ringed',
  'failure_cause',
  'protection_installed_on',
  'protection_removed_on',
];

const glossaryTermIds = <String>[
  'cantonne',
  'jalon',
  'enclos',
  'moisson',
  'envol',
  'baguage',
  'marque_alaire',
  'drone',
  'insee',
  'table_cebc',
];

String glossaryFieldLabel(String id) => switch (id) {
  'sheet_type' => t.nests.fields.sheet_type,
  'nest_type' => t.nests.fields.nest_type,
  'habitat' => t.nests.fields.habitat,
  'local_code' => t.nests.fields.local_code,
  'status' => t.nests.fields.status,
  'harvest_precision' => t.nests.fields.harvest_precision,
  'brood_stage' => t.nests.fields.brood_stage,
  'laying_code' => t.nests.fields.laying_code,
  'protection_method' => t.nests.fields.protection_method,
  'stakes' => t.nests.fields.stakes,
  'moves' => t.nests.fields.moves,
  'tag_code' => t.nests.fields.tag_code,
  'melanistic' => t.nests.fields.melanistic,
  'chicks_ringed' => t.nests.fields.chicks_ringed,
  'drone_used' => t.nests.fields.drone_used,
  'drone_flights' => t.nests.fields.drone_flights,
  'harvest_on' => t.nests.fields.harvest_on,
  'eggs_unhatched' => t.nests.fields.eggs_unhatched,
  'fledged_before_harvest' => t.nests.fields.fledged_before_harvest,
  'fledged_after_harvest' => t.nests.fields.fledged_after_harvest,
  'fledged_ringed' => t.nests.fields.fledged_ringed,
  'failure_cause' => t.nests.fields.failure_cause,
  'protection_installed_on' => t.nests.fields.protection_installed_on,
  'protection_removed_on' => t.nests.fields.protection_removed_on,
  'national_code' => t.glossary.national_code_label,
  'adult_identity' => t.nests.fields.identity,
  'wing_mm' => t.nests.chick.wing_mm,
  'breeding_index' => t.capture.behaviour,
  _ => id,
};

String glossaryFieldHelp(String id) => t.glossary.field_help[id] ?? '';

String? glossaryOptionCode(String list, String code) {
  final value = t.glossary.list_codes['$list.$code'] ?? '';
  return value.isEmpty ? null : value;
}

String? glossaryOptionHelp(String list, String code) {
  final value = t.glossary.list_helps['$list.$code'] ?? '';
  return value.isEmpty ? null : value;
}

String glossaryTermName(String id) => t.glossary.term_names[id] ?? id;

String glossaryTermHelp(String id) => t.glossary.term_helps[id] ?? '';

GlossaryList? glossaryListOfField(String fieldId) {
  for (final list in glossaryLists) {
    if (list.fieldId == fieldId) return list;
  }
  return null;
}

class GlossaryEntry {
  const GlossaryEntry({
    required this.id,
    required this.label,
    required this.help,
    this.code,
  });

  final String id;
  final String label;
  final String help;
  final String? code;

  String get searchText => fold('$label ${code ?? ''} $help');
}

class GlossarySection {
  const GlossarySection({required this.id, required this.title, required this.entries});

  final String id;
  final String title;
  final List<GlossaryEntry> entries;
}

List<GlossarySection> buildGlossary() => [
  GlossarySection(
    id: 'fields',
    title: t.glossary.group_fields,
    entries: [
      for (final id in glossaryFieldIds)
        GlossaryEntry(
          id: id,
          label: glossaryFieldLabel(id),
          help: glossaryFieldHelp(id),
        ),
    ],
  ),
  for (final list in glossaryLists)
    GlossarySection(
      id: list.id,
      title: t.glossary.group_options(field: glossaryFieldLabel(list.fieldId)),
      entries: [
        for (final code in list.codes)
          GlossaryEntry(
            id: '${list.id}.$code',
            label: list.label(code),
            code: glossaryOptionCode(list.id, code),
            help: glossaryOptionHelp(list.id, code) ?? '',
          ),
      ],
    ),
  GlossarySection(
    id: 'terms',
    title: t.glossary.group_terms,
    entries: [
      for (final id in glossaryTermIds)
        GlossaryEntry(
          id: id,
          label: glossaryTermName(id),
          help: glossaryTermHelp(id),
        ),
    ],
  ),
];

List<GlossarySection> filterGlossary(List<GlossarySection> sections, String query) {
  final q = fold(query.trim());
  if (q.isEmpty) return sections;
  return [
    for (final s in sections)
      if (s.entries.any((e) => e.searchText.contains(q)))
        GlossarySection(
          id: s.id,
          title: s.title,
          entries: [for (final e in s.entries) if (e.searchText.contains(q)) e],
        ),
  ];
}

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e',
  'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u',
  'ü': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae', '’': "'",
};

String fold(String input) {
  final lower = input.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    out.write(_accents[ch] ?? ch);
  }
  return out.toString();
}

const breedingGroupIds = <String>['none', 'possible', 'probable', 'certain'];

String breedingGroupOf(int index) =>
    t.glossary.list_groups['breeding_index.$index'] ?? 'none';

String breedingGroupLabel(String group) =>
    t.glossary.breeding_group_labels[group] ?? group;

String breedingGroupHelp(String group) =>
    t.glossary.breeding_group_helps[group] ?? '';

String breedingHelp(int index) =>
    glossaryOptionHelp('breeding_index', '$index') ?? '';

String breedingLine(int index) =>
    t.glossary.breeding_line(label: breedingLabel(index), index: index);
