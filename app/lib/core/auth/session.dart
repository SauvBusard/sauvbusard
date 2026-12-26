import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/auth_interceptor.dart';
import '../api/models.dart';
import '../api/problem.dart';
import '../db/db_provider.dart';
import '../device/providers.dart';
import '../reference/reference_repository.dart';
import 'token_manager.dart';
import 'token_store.dart';

sealed class SessionState {
  const SessionState();
}

class SessionRestoring extends SessionState {
  const SessionRestoring();
}

class SessionSignedOut extends SessionState {
  const SessionSignedOut();
}

class SessionSignedIn extends SessionState {
  const SessionSignedIn(this.user);

  final Me user;

  bool get consentRequired => user.consentRequired;
}

class SessionBlocked extends SessionState {
  const SessionBlocked(this.status, {this.reason});

  final AccountStatus status;
  final String? reason;
}

const _membershipDenials = {
  'account_pending',
  'account_rejected',
  'account_suspended',
  'account_deletion_pending',
};

bool isMembershipDenial(Object? error) =>
    error is ApiException &&
    error.status == 403 &&
    _membershipDenials.contains(error.code);

enum AuthNotice { sessionExpired, accountDeleted, accountDeletionScheduled }

class PendingRecoveryCodes extends Notifier<List<String>?> {
  @override
  List<String>? build() => null;

  void show(List<String> codes) => state = List.unmodifiable(codes);

  void clear() => state = null;
}

final pendingRecoveryCodesProvider =
    NotifierProvider<PendingRecoveryCodes, List<String>?>(
      PendingRecoveryCodes.new,
    );

class AuthNoticeNotifier extends Notifier<AuthNotice?> {
  @override
  AuthNotice? build() => null;

  void set(AuthNotice? value) => state = value;
}

final authNoticeProvider =
    NotifierProvider<AuthNoticeNotifier, AuthNotice?>(AuthNoticeNotifier.new);

final tokenStoreProvider = Provider<TokenStore>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return MemoryTokenStore();
  return SecureTokenStore();
});

final tokenManagerProvider = Provider<TokenManager>((ref) {
  final config = ref.watch(appConfigProvider);
  final refreshDio = buildDio(config.apiRoot)
    ..interceptors.add(ref.watch(offlineHttpClientProvider));
  final manager = TokenManager(
    store: ref.watch(tokenStoreProvider),
    refreshDio: refreshDio,
  );
  ref.onDispose(manager.dispose);
  return manager;
});

final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = buildDio(config.apiRoot);
  dio.interceptors
    ..add(ref.watch(offlineHttpClientProvider))
    ..add(AuthInterceptor(tokens: ref.watch(tokenManagerProvider), dio: dio));
  return dio;
});

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(
    dio: ref.watch(dioProvider),
    tokens: ref.watch(tokenManagerProvider),
  ),
);

const _ownerKey = 'owner_id';

final logoutHooksProvider = Provider<List<Future<void> Function()>>((ref) => []);

class SessionController extends Notifier<SessionState> {
  StreamSubscription<void>? _lostSub;

  ApiClient get _api => ref.read(apiClientProvider);
  TokenManager get _tokens => ref.read(tokenManagerProvider);

  @override
  SessionState build() {
    _lostSub = _tokens.sessionLost.listen((_) => _expire());
    ref.onDispose(() => _lostSub?.cancel());
    Future<void>.microtask(_restore);
    return const SessionRestoring();
  }

  Future<void> _restore() async {
    final store = ref.read(tokenStoreProvider);
    if (!await _tokens.hasRefreshToken()) {
      state = const SessionSignedOut();
      return;
    }
    final cached = await store.readUserJson();
    if (cached != null) {
      try {
        state = SessionSignedIn(
          Me.fromJson(jsonDecode(cached) as Map<String, dynamic>),
        );
        unawaited(refreshMe());
        return;
      } catch (_) {}
    }
    try {
      await _setUser(await _api.getMe());
    } on ApiException {
      state = const SessionSignedOut();
    }
  }

  Future<void> _wipeCommunityData() async {
    await ref.read(appDatabaseProvider).wipeCommunityCache();
  }

  Future<void> membershipDenied() async {
    await _wipeCommunityData();
    await refreshMe();
  }

  Future<void> _setUser(Me user) async {
    if (user.status != AccountStatus.active || user.deletionPending) {
      await _wipeCommunityData();
    }
    if (user.status == AccountStatus.suspended) {
      await _tokens.clear();
      state = SessionBlocked(user.status, reason: user.statusReason);
      return;
    }
    await ref.read(tokenStoreProvider).writeUserJson(jsonEncode(user.toJson()));
    state = SessionSignedIn(user);
  }

  Future<void> _complete(TokenPair pair) async {
    await _tokens.setTokens(pair);
    final user = pair.user ?? await _api.getMe();
    final kv = ref.read(kvDaoProvider);
    final owner = await kv.pref(_ownerKey);
    if (owner != null && owner != user.id) {
      await ref.read(appDatabaseProvider).wipeUserData();
    }
    await kv.setPref(_ownerKey, user.id);
    ref.read(authNoticeProvider.notifier).set(null);
    await _setUser(user);
  }

  Future<LoginOutcome> login({
    required String login,
    required String password,
  }) => _guard(() async {
    final outcome = await _api.login(login: login, password: password);
    if (outcome is LoggedIn) await _complete(outcome.pair);
    return outcome;
  });

  Future<void> loginMfa({required String mfaToken, required String code}) =>
      _guard(() async => _complete(await _api.loginMfa(mfaToken: mfaToken, code: code)));

  Future<LoginOutcome> recover({
    required String login,
    required String code,
    required String newPassword,
  }) => _guard(() async {
    final outcome = await _api.recover(
      login: login,
      code: code,
      newPassword: newPassword,
    );
    if (outcome is LoggedIn) await _complete(outcome.pair);
    return outcome;
  });

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on ApiException catch (e) {
      final status = switch (e.code) {
        'account_rejected' => AccountStatus.rejected,
        'account_suspended' => AccountStatus.suspended,
        _ => null,
      };
      if (status != null) {
        state = SessionBlocked(status, reason: e.problem?.detail);
      }
      rethrow;
    }
  }

  Future<void> register({
    required String pseudonym,
    required String password,
    required String firstName,
    required String lastName,
    required String email,
    String? displayName,
    String? note,
  }) async {
    final reference = await ref.read(referenceProvider.future);
    final result = await _api.register(
      pseudonym: pseudonym,
      password: password,
      policyVersion: reference.privacyPolicyVersion,
      termsVersion: reference.termsVersion,
      firstName: firstName,
      lastName: lastName,
      email: email,
      displayName: displayName,
      note: note,
    );
    ref.read(pendingRecoveryCodesProvider.notifier).show(result.recoveryCodes);
    await _complete(result.pair);
  }

  Future<void> resubmitRegistration({
    required String firstName,
    required String lastName,
    required String email,
    String? pseudonym,
    String? displayName,
    String? note,
  }) async {
    await _setUser(
      await _api.resubmitRegistration(
        firstName: firstName,
        lastName: lastName,
        email: email,
        pseudonym: pseudonym,
        displayName: displayName,
        note: note,
      ),
    );
  }

  Future<void> refreshMe() async {
    try {
      await _setUser(await _api.getMe());
    } on ApiException {
      return;
    }
  }

  Future<void> acceptTerms() async {
    final reference = await ref.read(referenceProvider.future);
    await _api.acceptTerms(reference.termsVersion);
    await refreshMe();
  }

  Future<void> acceptConsent() async {
    final reference = await ref.read(referenceProvider.future);
    await _api.giveConsent(reference.privacyPolicyVersion);
    await refreshMe();
  }

  Future<void> logout() async {
    for (final hook in [...ref.read(logoutHooksProvider)]) {
      await hook();
    }
    final store = ref.read(tokenStoreProvider);
    final refreshToken = await store.readRefreshToken();
    if (refreshToken != null) {
      await _api.logout(refreshToken).catchError((Object _) {});
    }
    await _tokens.clear();
    await _wipeCommunityData();
    if (await ref.read(outboxDaoProvider).count() == 0) {
      await ref.read(appDatabaseProvider).wipeUserData();
      await ref.read(kvDaoProvider).removePref(_ownerKey);
    }
    state = const SessionSignedOut();
  }

  Future<void> accountDeleted() async {
    await _tokens.clear();
    await ref.read(appDatabaseProvider).wipeUserData();
    await ref.read(kvDaoProvider).removePref(_ownerKey);
    ref.read(authNoticeProvider.notifier).set(AuthNotice.accountDeleted);
    state = const SessionSignedOut();
  }

  Future<void> accountDeletionScheduled() async {
    await _tokens.clear();
    await _wipeCommunityData();
    ref.read(authNoticeProvider.notifier).set(AuthNotice.accountDeletionScheduled);
    state = const SessionSignedOut();
  }

  Future<void> cancelDeletion() async {
    await _setUser(await _api.cancelDeletion());
  }

  Future<void> leaveBlocked() async {
    state = const SessionSignedOut();
  }

  void updateUser(Me user) => unawaited(_setUser(user));

  void _expire() {
    unawaited(_wipeCommunityData());
    if (state is SessionSignedIn) {
      ref.read(authNoticeProvider.notifier).set(AuthNotice.sessionExpired);
    }
    state = const SessionSignedOut();
  }
}

final sessionProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

final currentUserProvider = Provider<Me?>((ref) {
  final session = ref.watch(sessionProvider);
  return session is SessionSignedIn ? session.user : null;
});
