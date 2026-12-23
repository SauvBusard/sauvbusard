import 'dart:convert';

import '../../core/log/app_log.dart' show similarityKey;

const feedbackMaxLines = 300;
const feedbackMaxLineChars = 500;

class _Rule {
  _Rule(String pattern, this.replacement, {bool insensitive = false})
    : re = RegExp(pattern, caseSensitive: !insensitive);

  final RegExp re;
  final String replacement;
}

final _dollar = RegExp(r'\$(\d+)');

String _expand(Match m, String replacement) =>
    replacement.replaceAllMapped(_dollar, (d) {
      final index = int.parse(d.group(1)!);
      return index <= m.groupCount ? (m.group(index) ?? '') : '';
    });

final List<_Rule> _rules = [
  _Rule(r'\[\s*[\[{"].*\]', '<json>'),
  _Rule(r'\{.*\}', '<json>'),
  _Rule(
    r'\b(authorization|proxy-authorization|cookie|set-cookie|x-api-key)\b\s*[:=].*',
    r'$1: <secret>',
    insensitive: true,
  ),
  _Rule(
    r'\bbearer\s+[A-Za-z0-9._~+/=-]+',
    'Bearer <secret>',
    insensitive: true,
  ),
  _Rule(r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)?', '<secret>'),
  _Rule(r'\bsbp_[A-Za-z0-9_-]+', '<secret>'),
  _Rule(
    r'''\b(password|passwd|pwd|token|access_token|refresh_token|secret|code|totp|otp|recovery_code|recovery_codes|reset_code|api_key|session|sid)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&]+)''',
    r'$1$2<secret>',
    insensitive: true,
  ),
  _Rule(
    r'''\b(farmer_name|farmer_phone|farmer_email|farmer_contact|farmer|agriculteur|exploitant|phone|telephone|tel|email|name|nom|prenom|first_name|last_name|display_name|pseudonym|pseudo|address|adresse|contact|commune|lieu_dit|lieu-dit|lieudit|locality|place_name)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^,;&]+)''',
    r'$1$2<redacted>',
    insensitive: true,
  ),
  _Rule(
    r'''\b(local_code|national_code|code_local|code_national|insee|code_insee)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&]+)''',
    r'$1$2<code>',
    insensitive: true,
  ),
  _Rule(
    r'\b(lat|lon|lng|latitude|longitude|x|y|easting|northing)\b(\s*[:=]\s*)-?\d+([.,]\d+)?',
    r'$1$2<coord>',
    insensitive: true,
  ),
  _Rule(r'\bgeo:-?\d\S*', 'geo:<coord>', insensitive: true),
  _Rule(r'@-?\d{1,3}\.\d+,-?\d{1,3}\.\d+(,\d+(\.\d+)?z)?', '@<coord>'),
  _Rule(r'/\d{1,2}/-?\d{1,3}\.\d+/-?\d{1,3}\.\d+', '/<coord>'),
  _Rule(r'([A-Za-z0-9/._~%-])#\S+', r'$1#<fragment>'),
  _Rule(r'([A-Za-z0-9/._~%-])\?\S+', r'$1?<query>'),
  _Rule(r'(/home/|/Users/|[A-Za-z]:\\Users\\)[^/\\\s]+', r'$1<user>'),
  _Rule(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '<email>'),
  _Rule(
    r'\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b',
    '<id>',
  ),
  _Rule(r'\b[0-9A-Fa-f]{16,}\b', '<id>'),
  _Rule(r'\b\d{2}[A-Z]{2,3}(\d{5}|2[AB]\d{3})[A-Z]{1,2}\b', '<code>'),
  _Rule(r'(\+33\s?|\b0)[1-9]([\s.-]?\d{2}){4}\b', '<phone>'),
  _Rule(r'\+\d{1,3}([\s.-]?\d){7,14}\b', '<phone>'),
  _Rule(r'\b\d{1,3}(\.\d{1,3}){3}\b', '<ip>'),
  _Rule(r'\b([0-9A-Fa-f]{1,4}:){7}[0-9A-Fa-f]{1,4}\b', '<ip>'),
  _Rule(
    r'\b([0-9A-Fa-f]{1,4}:)+:([0-9A-Fa-f]{1,4}(:[0-9A-Fa-f]{1,4})*)?',
    '<ip>',
  ),
  _Rule(
    r'''\d{1,3}\s*°\s*\d{1,2}\s*['′’]\s*(\d{1,2}([.,]\d+)?\s*("|″|”|''))?\s*[NSEOW]?''',
    '<coord>',
  ),
  _Rule(r'-?\d{1,3}([.,]\d+)?\s*°\s*[NSEOW]?', '<coord>'),
  _Rule(r'-?\b\d{1,3}[.,]\d{2,}\s*[,; /]\s*-?\d{1,3}[.,]\d{2,}\b', '<coord>'),
  _Rule(r'\b\d{6,7}([.,]\d+)?\s*[,; /]\s*\d{6,7}([.,]\d+)?\b', '<coord>'),
  _Rule(r'-?\b\d{1,3}[.,]\d{4,}\b', '<coord>'),
  _Rule(r'\b(\d{5}|2[AB]\d{3})\b', '<code>'),
  _Rule(r'([A-Za-z_-]/)\d+\b', r'$1<id>'),
  _Rule(r'\b[A-Za-z0-9]{32,}\b', '<secret>'),
  _Rule(r'@[A-Za-z][A-Za-z0-9_.-]+', '@<pseudo>'),
];

final _special = RegExp(r'[\\^$.*+?()[\]{}|/]');

String _escape(String s) => s.replaceAllMapped(_special, (m) => '\\${m[0]}');

List<RegExp> _nameRules(Iterable<String> names) {
  final trimmed = [
    for (final n in names.map((n) => n.trim()))
      if (n.runes.length >= 3) n,
  ];
  final indexed = trimmed.indexed.toList()
    ..sort((a, b) {
      final byLength = utf8.encode(b.$2).length - utf8.encode(a.$2).length;
      return byLength != 0 ? byLength : a.$1 - b.$1;
    });
  final ordered = <String>[];
  for (final (_, n) in indexed) {
    if (ordered.isEmpty || ordered.last != n) ordered.add(n);
  }
  return [
    for (final n in ordered)
      RegExp(
        '(^|[^\\p{L}\\p{N}_])${_escape(n)}([^\\p{L}\\p{N}_]|\$)',
        caseSensitive: false,
        unicode: true,
      ),
  ];
}

String _line(String raw, List<RegExp> names) =>
    _apply(String.fromCharCodes(raw.runes.take(feedbackMaxLineChars)), names);

String _apply(String input, List<RegExp> names) {
  var out = input;
  for (final rule in _rules) {
    out = out.replaceAllMapped(rule.re, (m) => _expand(m, rule.replacement));
  }
  for (final re in names) {
    for (var i = 0; i < 2; i++) {
      out = out.replaceAllMapped(re, (m) => '${m[1]}<pseudo>${m[2]}');
    }
  }
  return out;
}

List<String> _splitLines(String raw) {
  if (raw.isEmpty) return const [];
  final parts = raw.split('\n');
  if (raw.endsWith('\n')) parts.removeLast();
  return [
    for (final p in parts) p.endsWith('\r') ? p.substring(0, p.length - 1) : p,
  ];
}

String sanitizeLine(String raw, {Iterable<String> names = const []}) =>
    _line(raw, _nameRules(names));

final _repeat = RegExp(r' \(×(\d+)\)$');
List<String> collapseRepeats(Iterable<String> lines) {
  final texts = <String>[];
  final keys = <String>[];
  final counts = <int>[];
  for (final l in lines) {
    final m = _repeat.firstMatch(l);
    final text = m == null ? l : l.substring(0, m.start);
    final count = m == null ? 1 : int.tryParse(m.group(1)!) ?? 1;
    final key = similarityKey(text);
    if (keys.isNotEmpty && keys.last == key) {
      counts[counts.length - 1] += count;
    } else {
      texts.add(text);
      keys.add(key);
      counts.add(count);
    }
  }
  return [
    for (var i = 0; i < texts.length; i++)
      counts[i] > 1 ? '${texts[i]} (×${counts[i]})' : texts[i],
  ];
}

String sanitizeLogs(String raw, {Iterable<String> names = const []}) {
  final rules = _nameRules(names);
  final lines = _splitLines(raw);
  final start = lines.length > feedbackMaxLines
      ? lines.length - feedbackMaxLines
      : 0;
  return collapseRepeats([for (final l in lines.skip(start)) _line(l, rules)])
      .join('\n');
}

String sanitizeText(String raw, {Iterable<String> names = const []}) {
  final rules = _nameRules(names);
  return [for (final l in _splitLines(raw)) _apply(l, rules)].join('\n');
}
