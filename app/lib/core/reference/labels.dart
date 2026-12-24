import '../../i18n/strings.g.dart';
import 'codes.dart';

String speciesLabel(String code) => t.reference.species[code] ?? code;
String sexLabel(String code) => t.reference.sexes[code] ?? code;
String breedingLabel(int code) => t.reference.breeding['$code'] ?? '$code';
String breedingShortLabel(int code) =>
    t.reference.breeding_short['$code'] ?? '$code';
String breedingOptionLabel(int code) => '$code – ${breedingShortLabel(code)}';
String tagStatusLabel(String code) => t.reference.tag_statuses[code] ?? code;
String nestStatusLabel(String code) => t.reference.nest_statuses[code] ?? code;
String nestStatusLongLabel(String code) =>
    t.reference.nest_status_long[code] ?? code;
String nextActionLabel(String status) {
  final action = nestNextAction[status] ?? status;
  return t.reference.next_actions[action] ?? action;
}

String sheetTypeLabel(String code) => t.reference.sheet_types[code] ?? code;
String nestTypeLabel(String code) => t.reference.nest_types[code] ?? code;
String habitatLabel(String code) => t.reference.habitats[code] ?? code;
String protectionMethodLabel(String code) =>
    t.reference.protection_methods[code] ?? code;
String adultIdentityLabel(String code) =>
    t.reference.adult_identities[code] ?? code;
String chickSexLabel(String code) => t.reference.chick_sexes[code] ?? code;
String farmerAgreementLabel(String code) =>
    t.reference.farmer_agreements[code] ?? code;
String datePrecisionLabel(String code) =>
    t.reference.date_precisions[code] ?? code;
String _canonicalRole(String code) => code == 'coordinator' ? 'confirmed_observer' : code;
String roleLabel(String code) =>
    t.reference.roles[_canonicalRole(code)] ?? t.reference.roles['observer']!;
String roleDescription(String code) =>
    t.reference.role_descriptions[_canonicalRole(code)] ??
    t.reference.role_descriptions['observer']!;
