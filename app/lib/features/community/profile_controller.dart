import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import 'public_user.dart';

enum EndorseFailure { offline, limit, generic }

class ProfileController extends AsyncNotifier<PublicUser> {
  ProfileController(this.userId);

  final String userId;

  @override
  Future<PublicUser> build() {
    return ref
        .read(apiClientProvider)
        .get(
          '/users/$userId',
          (d) => PublicUser.fromJson(d as Map<String, dynamic>),
        );
  }

  void setBlocked(bool value) {
    final current = state.value;
    if (current != null) state = AsyncData(current.withBlocked(value));
  }

  Future<EndorseFailure?> toggleEndorse() async {
    final current = state.value;
    if (current == null) return null;
    final api = ref.read(apiClientProvider);
    try {
      final updated = current.endorsedByMe
          ? await api.delete(
              '/users/$userId/endorsement',
              (d) => PublicUser.fromJson(d as Map<String, dynamic>),
            )
          : await api.put(
              '/users/$userId/endorsement',
              (d) => PublicUser.fromJson(d as Map<String, dynamic>),
            );
      state = AsyncData(updated);
      return null;
    } on ApiException catch (e) {
      if (e.isNetwork) return EndorseFailure.offline;
      if (e.code == 'rate_limited') return EndorseFailure.limit;
      return EndorseFailure.generic;
    }
  }
}

final profileProvider = AsyncNotifierProvider.autoDispose
    .family<ProfileController, PublicUser, String>(
      ProfileController.new,
      retry: (_, _) => null,
    );
