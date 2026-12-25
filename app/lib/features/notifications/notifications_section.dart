import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/push/push_controller.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_keys.dart';
import '../settings/settings_page.dart';
import 'notifications_keys.dart';
import 'notifications_models.dart';
import 'notifications_repository.dart';

String pushStatusText(PushStatus status) {
  final p = t.settings.push;
  return switch (status) {
    PushStatus.off => p.status_off,
    PushStatus.registering => p.status_registering,
    PushStatus.active => p.status_active,
    PushStatus.permissionDenied => p.status_permission_denied,
    PushStatus.unavailable => p.status_unavailable,
    PushStatus.limitReached => p.status_limit_reached,
    PushStatus.failed => p.status_failed,
  };
}

String pushTestText(PushTestReport report) {
  final n = t.settings.notifications;
  final local = report.local;
  if (local == null) return n.test_no_device;
  return switch (local.outcome) {
    'delivered' => n.test_delivered,
    'disabled' => n.test_disabled,
    'gone' => n.test_gone,
    _ => n.test_failed(reason: local.reason ?? '?'),
  };
}

String pushTestErrorText(Object error) {
  final n = t.settings.notifications;
  if (error is! ApiException) return n.test_error;
  return switch (error.code) {
    'no_push_device' => n.test_no_device,
    'rate_limited' => n.test_rate_limited,
    _ => n.test_error,
  };
}

class NotificationsSection extends ConsumerStatefulWidget {
  const NotificationsSection({super.key});

  @override
  ConsumerState<NotificationsSection> createState() => _NotificationsSectionState();
}

class _NotificationsSectionState extends ConsumerState<NotificationsSection> {
  NotificationPreferences? _prefs;
  bool _prefsError = false;
  bool _testing = false;
  String? _testText;

  @override
  void initState() {
    super.initState();
    if (ref.read(pushControllerProvider).enabled) _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await ref.read(notificationsRepositoryProvider).preferences();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _prefsError = false;
      });
    } on ApiException {
      if (mounted) setState(() => _prefsError = true);
    }
  }

  Future<void> _patch(Map<String, bool> patch) async {
    final before = _prefs;
    if (before != null) {
      setState(() {
        _prefs = before.copyWith(registrations: patch['registrations'], messages: patch['messages']);
        _prefsError = false;
      });
    }
    try {
      final prefs = await ref.read(notificationsRepositoryProvider).setPreferences(patch);
      if (mounted) setState(() => _prefs = prefs);
    } on ApiException {
      if (mounted) {
        setState(() {
          _prefs = before;
          _prefsError = true;
        });
      }
    }
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testText = null;
    });
    String text;
    try {
      text = pushTestText(await ref.read(pushControllerProvider.notifier).sendTest());
    } on ApiException catch (e) {
      text = pushTestErrorText(e);
    }
    if (mounted) {
      setState(() {
        _testing = false;
        _testText = text;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pushControllerProvider.select((p) => p.enabled), (before, enabled) {
      if (enabled && before != true) _loadPrefs();
    });
    final state = ref.watch(pushControllerProvider);
    final n = t.settings.notifications;
    final prefs = _prefs;
    return QaId(
      NotificationsKeys.section,
      child: SettingsGroup(
        title: n.section,
        children: [
          if (state.available) _MasterSwitch(state: state),
          if (state.available && state.enabled && prefs != null) ...[
            if (prefs.registrations != null)
              SbListRow(
                qaKey: NotificationsKeys.kindRegistrations,
                leading: const Icon(Icons.how_to_reg_outlined),
                title: n.kind_registrations,
                subtitle: n.kind_registrations_hint,
                switchValue: prefs.registrations,
                onSwitch: (on) => _patch({'registrations': on}),
              ),
            SbListRow(
              qaKey: NotificationsKeys.kindMessages,
              leading: const Icon(Icons.campaign_outlined),
              title: n.kind_messages,
              subtitle: n.kind_messages_hint,
              switchValue: prefs.messages,
              onSwitch: (on) => _patch({'messages': on}),
            ),
          ],
          if (state.available && state.enabled && _prefsError)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.sb.margin, vertical: 8),
              child: InlineError(message: n.kinds_error, qaKey: NotificationsKeys.kindsError),
            ),
          if (state.available && state.enabled && state.status == PushStatus.active)
            SbListRow(
              qaKey: NotificationsKeys.test,
              leading: const Icon(Icons.notifications_active_outlined),
              title: n.test,
              subtitle: n.test_hint,
              enabled: !_testing,
              onTap: _testing ? null : _test,
            ),
          if (state.available && state.enabled && _testText != null)
            Padding(
              padding: EdgeInsets.fromLTRB(context.sb.margin, 8, context.sb.margin, 12),
              child: QaId(
                NotificationsKeys.testResult,
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _testText!,
                    style: context.sb.text.bodySmall.copyWith(color: context.sb.colors.inkMuted),
                  ),
                ),
              ),
            ),
          SbListRow(
            qaKey: NotificationsKeys.received,
            leading: const Icon(Icons.inbox_outlined),
            title: n.received,
            subtitle: n.received_hint,
            chevron: true,
            onTap: () => context.push('/settings/messages'),
          ),
        ],
      ),
    );
  }
}

class _MasterSwitch extends ConsumerWidget {
  const _MasterSwitch({required this.state});

  final PushState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(pushControllerProvider.notifier);
    final sb = context.sb;
    final c = sb.colors;
    final p = t.settings.push;
    final status = state.status;
    final problem = state.enabled &&
        status != PushStatus.active &&
        status != PushStatus.registering;
    final canRetry = state.enabled &&
        const {PushStatus.limitReached, PushStatus.failed}.contains(status);
    return QaId(
      SettingsKeys.push,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbListRow(
            qaKey: SettingsKeys.pushToggle,
            leading: const Icon(Icons.phone_android_rounded),
            title: p.title,
            subtitle: p.hint,
            switchValue: state.enabled,
            onSwitch: (on) => on ? controller.enable() : controller.disable(),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin + sb.iconSize + 14, 0, sb.margin, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                QaId(
                  SettingsKeys.pushStatus,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      pushStatusText(status),
                      style: sb.text.bodySmall.copyWith(
                        color: problem ? c.danger : c.inkMuted,
                        fontWeight: problem ? FontWeight.w600 : null,
                      ),
                    ),
                  ),
                ),
                if (state.enabled && status == PushStatus.permissionDenied) ...[
                  const SizedBox(height: 8),
                  SbButton(
                    qaKey: SettingsKeys.pushOpenSettings,
                    label: p.open_settings,
                    kind: SbButtonKind.tonal,
                    leading: const Icon(Icons.settings_outlined),
                    onPressed: controller.openSystemSettings,
                  ),
                ],
                if (canRetry) ...[
                  const SizedBox(height: 8),
                  SbButton(
                    qaKey: SettingsKeys.pushRetry,
                    label: p.retry,
                    kind: SbButtonKind.tonal,
                    leading: const Icon(Icons.refresh_rounded),
                    onPressed: controller.retry,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
