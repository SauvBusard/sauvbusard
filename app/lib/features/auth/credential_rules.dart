import '../../i18n/strings.g.dart';

const pseudonymMin = 3;
const pseudonymMax = 32;
const passwordMin = 10;
const passwordMax = 128;

final pseudonymPattern = RegExp(r'^[A-Za-z0-9_.-]{3,32}$');
final _pseudonymChar = RegExp(r'^[A-Za-z0-9_.-]$');

String? pseudonymProblem(String value, {required bool complete}) {
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    if (!_pseudonymChar.hasMatch(char)) {
      return t.auth.register.pseudonym_char(
        char: char.trim().isEmpty ? t.auth.register.pseudonym_space : char,
      );
    }
  }
  final length = value.runes.length;
  if (length > pseudonymMax) {
    return t.auth.register.pseudonym_long(n: length);
  }
  if (complete && length < pseudonymMin) {
    return t.auth.register.pseudonym_short(n: pseudonymMin - length);
  }
  return null;
}
