final _pathLike = RegExp(r'(file://)?/[^\s,;)\]]+');
final _email = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
final _jwt = RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+');
final _uuid = RegExp(
  r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b',
);
final _token = RegExp(
  r'\b(?=[A-Za-z0-9_\-]*\d)(?=[A-Za-z0-9_\-]*[A-Za-z])[A-Za-z0-9_\-]{24,}\b',
);
final _coordinate = RegExp(r'(?<![\w.])-?\d{1,3}\.\d{4,}');

String scrubDiagnostic(String text, {int maxLength = 200}) {
  final clean = text
      .replaceAll(_pathLike, '<chemin>')
      .replaceAll(_email, '<courriel>')
      .replaceAll(_jwt, '<jeton>')
      .replaceAll(_uuid, '<id>')
      .replaceAll(_token, '<jeton>')
      .replaceAll(_coordinate, '<nombre>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return clean.length > maxLength ? '${clean.substring(0, maxLength)}…' : clean;
}

final _frame = RegExp(r'(package:[\w.]+/[\w/.]+\.dart)(?::(\d+))?');

String stackExcerpt(StackTrace? stack, {int frames = 4}) {
  if (stack == null) return '';
  final found = <String>[];
  for (final match in _frame.allMatches(stack.toString())) {
    final line = match.group(2);
    found.add('${match.group(1)!.replaceAll('/', '.')}${line == null ? '' : ':$line'}');
    if (found.length == frames) break;
  }
  return found.join(' < ');
}

String errorTypeName(Object error) {
  final name = error.runtimeType.toString().replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
  if (name.isEmpty) return 'Error';
  return name.length > 32 ? name.substring(0, 32) : name;
}
