import 'codes.dart';

const _maxWingGapMm = 20;

int? _wingFor(String species, ({int pygargus, int cyaneus, int aeruginosus}) r) {
  return switch (species) {
    'pygargus' => r.pygargus,
    'cyaneus' => r.cyaneus,
    'aeruginosus' => r.aeruginosus,
    _ => null,
  };
}

int? chickAgeDays({required String species, required int? wingMm}) {
  if (wingMm == null) return null;
  int? bestAge;
  var bestGap = 1 << 30;
  for (final entry in wingAgeTable.entries) {
    final reference = _wingFor(species, entry.value);
    if (reference == null) return null;
    final gap = (reference - wingMm).abs();
    if (gap < bestGap) {
      bestGap = gap;
      bestAge = entry.key;
    }
  }
  if (bestGap > _maxWingGapMm) return null;
  return bestAge;
}

DateTime? chickBirthDate(DateTime measuredOn, int? ageDays) {
  if (ageDays == null) return null;
  return DateTime.utc(measuredOn.year, measuredOn.month, measuredOn.day - ageDays);
}
