import '../api/api_client.dart';
import '../api/models.dart';
import '../api/problem.dart';

const termsRequiredDetail = 'terms_required';

bool isAccountWait(ApiException e) =>
    e.code == 'account_pending' || e.code == 'account_deletion_pending';

bool isTermsRefusal(ApiException e) =>
    e.status == 403 &&
    (e.problem?.detail == termsRequiredDetail || e.code == termsRequiredDetail);

bool isTransientMediaError(ApiException e, {bool storageFullIsFinal = false}) =>
    e.isNetwork ||
    ((e.status ?? 500) >= 500 && !(storageFullIsFinal && e.status == 507)) ||
    e.status == 401 ||
    e.status == 408 ||
    e.status == 429 ||
    isAccountWait(e) ||
    isTermsRefusal(e);

Future<void> restoreUndoneRemoval(
  ApiClient api,
  TrashType type,
  String id,
) async {
  try {
    await api.restoreFromTrash(type, id);
  } on ApiException catch (e) {
    if (isTransientMediaError(e)) rethrow;
  }
}
