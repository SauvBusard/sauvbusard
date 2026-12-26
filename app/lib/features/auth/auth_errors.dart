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
    case 'registration_closed':
      return t.auth.register.closed;
    case 'rate_limited':
      return t.auth.rate_limited;
    case 'mfa_invalid':
      return t.auth.mfa.invalid;
    case 'mfa_locked':
      return t.auth.mfa.locked;
    case 'unauthorized':
    case 'token_expired':
      return t.auth.mfa.expired;
    case 'recovery_invalid':
      return t.auth.recover.invalid;
    case 'recovery_locked':
      return t.auth.recover.locked;
    case 'account_rejected':
      return _blocked(t.auth.blocked.message_rejected, error);
    case 'account_suspended':
      return _blocked(t.auth.blocked.message_suspended, error);
    case 'refresh_invalid':
    case 'refresh_reused':
      return t.auth.session_expired;
    case 'validation':
      final errors = error.problem?.errors ?? const [];
      if (errors.isNotEmpty && errors.first.message.isNotEmpty) {
        return errors.first.message;
      }
      return t.auth.generic_error;
    default:
      return t.auth.generic_error;
  }
}

String _blocked(String label, ApiException error) {
  final reason = error.problem?.detail;
  return reason == null || reason.isEmpty ? label : '$label : $reason';
}

bool isMfaTokenExpired(Object error) =>
    error is ApiException &&
    (error.code == 'unauthorized' || error.code == 'token_expired');
