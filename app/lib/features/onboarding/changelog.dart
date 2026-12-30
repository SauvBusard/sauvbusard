import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/diagnostics/app_build.dart';
import '../../i18n/strings.g.dart';

final appVersionProvider = Provider<String>((ref) => buildVersionName);

class ChangelogEntry {
  const ChangelogEntry(this.version, this.items);

  final String version;
  final List<String> Function() items;
}

final List<ChangelogEntry> changelog = [
  ChangelogEntry('0.2.11', () => t.whatsNew.versions.v0_2_11.items),
  ChangelogEntry('0.2.10', () => t.whatsNew.versions.v0_2_10.items),
  ChangelogEntry('0.2.9', () => t.whatsNew.versions.v0_2_9.items),
  ChangelogEntry('0.2.8', () => t.whatsNew.versions.v0_2_8.items),
  ChangelogEntry('0.2.7', () => t.whatsNew.versions.v0_2_7.items),
];

List<int>? parseVersion(String? raw) {
  if (raw == null) return null;
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(raw);
  if (match == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
}

int compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return 0;
}

List<ChangelogEntry> changelogSince(String? seen, String current) {
  final now = parseVersion(current);
  if (now == null) return const [];
  final before = parseVersion(seen);
  final entries = [
    for (final e in changelog)
      if (compareVersions(parseVersion(e.version)!, now) <= 0 &&
          (before == null || compareVersions(parseVersion(e.version)!, before) > 0))
        e,
  ]..sort((a, b) => compareVersions(parseVersion(b.version)!, parseVersion(a.version)!));
  return entries;
}
