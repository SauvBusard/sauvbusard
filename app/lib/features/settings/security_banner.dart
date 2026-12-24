import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

const prefSecurityEventsSeen = 'security_events_seen_at';

const _bannerKinds = {
  'password_reset_by_admin',
  'password_recovered',
  'password_changed',
  'mfa_reset_by_admin',
  'mfa_disabled',
  'suspended',
  'content_moderated',
  'role_changed',
};

const _staleAfter = Duration(days: 30);

@immutable
class SecurityBannerState {
  const SecurityBannerState({required this.event, required this.message});

  final SecurityEvent event;
  final String message;
}

String securityBannerMessage(SecurityEvent event) {
  final b = t.settings.banner;
  final date = SbFormat.longDate(event.at.toLocal());
  return switch (event.kind) {
    'password_reset_by_admin' => b.password_reset_by_admin(date: date),
    'password_recovered' => b.password_recovered(date: date),
    'password_changed' => b.password_changed(date: date),
    'mfa_reset_by_admin' => b.mfa_reset_by_admin(date: date),
    'mfa_disabled' => b.mfa_disabled(date: date),
    'suspended' => b.suspended(date: date),
    'content_moderated' => b.content_moderated(date: date),
    _ when event.kind == 'role_changed' && (event.role ?? '').isNotEmpty =>
      b.role_changed_to(role: roleLabel(event.role!), date: date),
    _ => b.role_changed(date: date),
  };
}

class SecurityBannerController extends Notifier<SecurityBannerState?> {
  bool _loaded = false;

  @override
  SecurityBannerState? build() {
    final userId = ref.watch(currentUserProvider.select((u) => u?.id));
    _loaded = false;
    ref.listen(onlineProvider, (_, next) {
      if (next.value == true && !_loaded) _load();
    });
    if (userId != null) Future<void>.microtask(_load);
    return null;
  }

  Future<void> refresh() => _load();

  Future<void> _load() async {
    if (ref.read(currentUserProvider) == null) return;
    if (!await ref.read(connectivityProvider).isOnline()) return;
    if (!ref.mounted) return;
    _loaded = true;
    try {
      final events = await ref.read(apiClientProvider).securityEvents();
      final seen = await _seenAt();
      if (!ref.mounted) return;
      final now = ref.read(clockProvider).now();
      final fresh =
          events.where((e) {
              if (!_bannerKinds.contains(e.kind)) return false;
              if (seen != null) return e.at.isAfter(seen);
              return now.difference(e.at) < _staleAfter;
            }).toList()
            ..sort((a, b) => b.at.compareTo(a.at));
      state = fresh.isEmpty
          ? null
          : SecurityBannerState(
              event: fresh.first,
              message: securityBannerMessage(fresh.first),
            );
    } on ApiException {
      _loaded = false;
    }
  }

  Future<DateTime?> _seenAt() async {
    final raw = await ref.read(kvDaoProvider).pref(prefSecurityEventsSeen);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> dismiss() async {
    final current = state;
    if (current == null) return;
    state = null;
    await _store(current.event.at);
  }

  Future<void> acknowledge([List<SecurityEvent>? known]) async {
    try {
      final events = known ?? await ref.read(apiClientProvider).securityEvents();
      if (events.isEmpty) return;
      final latest = events.map((e) => e.at).reduce((a, b) => a.isAfter(b) ? a : b);
      state = null;
      await _store(latest);
    } on ApiException {
      return;
    }
  }

  Future<void> _store(DateTime at) async {
    final seen = await _seenAt();
    if (seen != null && !at.isAfter(seen)) return;
    await ref
        .read(kvDaoProvider)
        .setPref(prefSecurityEventsSeen, at.toUtc().toIso8601String());
  }
}

final securityBannerProvider =
    NotifierProvider<SecurityBannerController, SecurityBannerState?>(
      SecurityBannerController.new,
    );

SbNotice? securityNoticeFor(WidgetRef ref, BuildContext context) {
  final banner = ref.watch(securityBannerProvider);
  if (banner == null) return null;
  final controller = ref.read(securityBannerProvider.notifier);
  return SbNotice(
    message: banner.message,
    kind: SbNoticeKind.security,
    qaKey: SettingsKeys.banner,
    action: SbNoticeAction(
      label: t.settings.banner.see,
      onTap: () {
        controller.dismiss();
        context.push('/settings/security/journal');
      },
    ),
    onDismiss: controller.dismiss,
    dismissLabel: t.settings.banner.dismiss,
    dismissQaKey: SettingsKeys.bannerDismiss,
  );
}
