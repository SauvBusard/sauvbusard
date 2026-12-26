import '../../core/api/models.dart';
import '../../core/reference/codes.dart' as codes;
import '../content_rules.dart';
import 'nest_record.dart';

bool hasSectorAuthority(Me me, NestRecord nest) {
  if (canEditAnyContent(me)) return true;
  final sector = nest.sectorId;
  return me.isSectorResponsible &&
      sector != null &&
      me.coordinatorSectorIds.contains(sector);
}

bool canEditNest(Me? me, NestRecord nest) {
  if (me == null) return false;
  return nest.authorId == me.id || hasSectorAuthority(me, nest);
}

List<String> allowedTransitions(Me? me, NestRecord nest) {
  if (!canEditNest(me, nest)) return const [];
  final current = nest.status;
  if (hasSectorAuthority(me!, nest)) {
    return [
      for (final s in codes.nestStatuses)
        if (s != current) s,
    ];
  }
  return codes.nestStatusTransitions[current] ?? const [];
}

bool seesFarmerContact(NestRecord nest) => nest.str('farmer_contact') != null;

int? sumOrNull(int? a, int? b) => a == null && b == null ? null : (a ?? 0) + (b ?? 0);

int? parseNonNegative(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final value = int.tryParse(trimmed);
  return value != null && value >= 0 ? value : null;
}

bool isBlankOrNonNegative(String text) =>
    text.trim().isEmpty || parseNonNegative(text) != null;

final inseePattern = RegExp(r'^[0-9][0-9AB][0-9]{3}$');

String seasonYearSuffix(int seasonYear) =>
    (seasonYear % 100).toString().padLeft(2, '0');
