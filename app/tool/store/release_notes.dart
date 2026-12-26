import 'dart:convert';
import 'dart:io';

const maxLength = 500;

final _key = RegExp(r'^v(\d+)_(\d+)_(\d+)$');

class ReleaseNotes {
  const ReleaseNotes(this.version, this.text);

  final String version;
  final String text;
}

ReleaseNotes latestReleaseNotes(String changelogJson) {
  final versions =
      (jsonDecode(changelogJson) as Map<String, dynamic>)['versions'] as Map<String, dynamic>;
  List<int> parts(String key) => [
    for (var i = 1; i <= 3; i++) int.parse(_key.firstMatch(key)!.group(i)!),
  ];
  final keys = versions.keys.where(_key.hasMatch).toList()
    ..sort((a, b) {
      final x = parts(a), y = parts(b);
      for (var i = 0; i < 3; i++) {
        if (x[i] != y[i]) return y[i].compareTo(x[i]);
      }
      return 0;
    });
  if (keys.isEmpty) throw StateError('no version in the changelog');
  final text = (versions[keys.first] as Map<String, dynamic>)['store'] as String;
  return ReleaseNotes(keys.first.substring(1).replaceAll('_', '.'), text);
}

List<String> targets(String root) => [
  '$root/store/android/fr-FR/changelogs/default.txt',
  '$root/store/ios/fr-FR/release_notes.txt',
];

List<String> drift(String root) {
  final notes = latestReleaseNotes(
    File('$root/app/lib/i18n/whatsNew_fr.i18n.json').readAsStringSync(),
  );
  final problems = <String>[];
  if (notes.text.isEmpty || notes.text.runes.length > maxLength || notes.text.endsWith('\n')) {
    problems.add(
      'store text of ${notes.version} must hold 1 to $maxLength characters, no trailing newline',
    );
  }
  for (final path in targets(root)) {
    final file = File(path);
    if (!file.existsSync() || file.readAsStringSync() != notes.text) {
      problems.add(
        '$path differs from the changelog ${notes.version}: run dart run tool/store/release_notes.dart',
      );
    }
  }
  return problems;
}

void main(List<String> args) {
  final root = Directory.current.parent.path;
  if (args.contains('--check')) {
    final problems = drift(root);
    problems.forEach(stderr.writeln);
    exit(problems.isEmpty ? 0 : 1);
  }
  final notes = latestReleaseNotes(
    File('$root/app/lib/i18n/whatsNew_fr.i18n.json').readAsStringSync(),
  );
  for (final path in targets(root)) {
    File(path).writeAsStringSync(notes.text);
  }
  stdout.writeln('release notes written for ${notes.version}');
}
