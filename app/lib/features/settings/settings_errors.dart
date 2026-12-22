import '../../core/api/problem.dart';
import '../../i18n/strings.g.dart';

String securityErrorMessage(Object error) {
  final e = t.settings.security_screen.errors;
  if (error is! ApiException) return e.generic;
  if (error.isNetwork) return e.network;
  return switch (error.code) {
    'invalid_credentials' => e.invalid_credentials,
    'mfa_invalid' => e.mfa_invalid,
    'mfa_locked' => e.mfa_locked,
    'rate_limited' => e.rate_limited,
    _ => e.generic,
  };
}
