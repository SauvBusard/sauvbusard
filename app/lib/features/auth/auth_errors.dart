import '../../core/api/problem.dart';
import '../../i18n/strings.g.dart';

String authErrorMessage(Object error) {
  if (error is! ApiException) return t.auth.generic_error;
  if (error.isNetwork) return t.auth.network;
  switch (error.code) {
    case 'invalid_credentials':
      return t.auth.login.invalid_credentials;
    case 'pseudonym_taken':
      return t.auth.register.pseudonym_taken;
    case 'email_taken':
      return t.auth.register.email_taken;
    case 'rate_limited':
      return t.auth.rate_limited;
    case 'refresh_invalid':
    case 'refresh_reused':
      return t.auth.session_expired;
    case 'validation':
      final errors = error.problem?.errors ?? const [];
      if (errors.isNotEmpty) return errors.first.message;
      return t.auth.generic_error;
    default:
      return t.auth.generic_error;
  }
}
