import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';
import 'auth_widgets.dart';
import 'membership_card_panel.dart';

const _welcomeDuration = Duration(seconds: 1);

class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key});

  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen>
    with WidgetsBindingObserver {
  bool _refreshing = false;
  bool _welcome = false;
  bool _welcomeElapsed = false;
  Animation<double>? _covered;
  late bool _wasPending;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final user = ref.read(currentUserProvider);
    _wasPending = user?.isPending ?? false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_wasPending) {
        _refresh();
      } else {
        context.go('/map');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.of(context)?.secondaryAnimation;
    if (next == _covered) return;
    _covered?.removeStatusListener(_onCoveredStatus);
    _covered = next?..addStatusListener(_onCoveredStatus);
  }

  void _onCoveredStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _leaveWelcome());
  }

  void _leaveWelcome() {
    if (!mounted || !_welcomeElapsed) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) context.go('/map');
  }

  @override
  void dispose() {
    _covered?.removeStatusListener(_onCoveredStatus);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wasPending && !_welcome) {
      _refresh();
    }
  }

  Future<void> _refresh({bool announce = false}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await ref.read(sessionProvider.notifier).refreshMe();
    if (!mounted) return;
    setState(() => _refreshing = false);
    final user = ref.read(currentUserProvider);
    if (announce && (user?.isPending ?? false)) {
      SbToast.show(context, message: t.auth.pending.still_pending);
    }
  }

  void _onSession(SessionState? previous, SessionState next) {
    if (next is! SessionSignedIn || next.user.isPending) return;
    if (_wasPending && !_welcome) {
      _wasPending = false;
      setState(() => _welcome = true);
      _timer = Timer(_welcomeDuration, () {
        _welcomeElapsed = true;
        _leaveWelcome();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, _onSession);
    final hasCard = ref.watch(
      currentUserProvider.select((u) => u?.membershipCard.isRequired ?? false),
    );
    final rejected = ref.watch(
      currentUserProvider.select((u) => u?.isRejected ?? false),
    );
    final reason = ref.watch(
      currentUserProvider.select((u) => u?.statusReason),
    );
    return PendingView(
      rejected: rejected,
      rejectedReason: reason,
      onResubmit: () => context.push('/pending/resubmit'),
      onLogout: () => ref.read(sessionProvider.notifier).logout(),
      welcome: _welcome,
      refreshing: _refreshing,
      onRefresh: () => _refresh(announce: true),
      onPullRefresh: _refresh,
      onCapture: () => context.push('/capture'),
      cardBlock: hasCard && !rejected ? const PendingCardBlock() : null,
    );
  }
}

class PendingView extends StatelessWidget {
  const PendingView({
    super.key,
    required this.onRefresh,
    required this.onPullRefresh,
    required this.onCapture,
    this.welcome = false,
    this.refreshing = false,
    this.cardBlock,
    this.rejected = false,
    this.rejectedReason,
    this.onResubmit,
    this.onLogout,
  });

  final bool rejected;
  final String? rejectedReason;
  final VoidCallback? onResubmit;
  final VoidCallback? onLogout;

  final bool welcome;
  final bool refreshing;
  final VoidCallback onRefresh;
  final Future<void> Function() onPullRefresh;
  final VoidCallback onCapture;
  final Widget? cardBlock;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final body = welcome
        ? Column(
            children: [
              const SizedBox(height: 48),
              const SbIllustration(
                kind: SbIllustrationKind.harrier,
                width: 200,
              ),
              const SizedBox(height: 24),
              QaId(
                AuthKeys.pendingWelcome,
                child: AuthHeadline(
                  t.auth.pending.welcome,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              if (!rejected) ...[
                const Center(
                  child: SbIllustration(
                    kind: SbIllustrationKind.wait,
                    width: 200,
                  ),
                ),
                const SizedBox(height: 20),
              ],
              QaId(
                AuthKeys.pendingStatus,
                child: AuthHeadline(
                  rejected
                      ? t.auth.pending.rejected_title
                      : t.auth.pending.title,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                rejected ? t.auth.pending.rejected_body : t.auth.pending.body,
                style: sb.text.body.copyWith(color: c.inkMuted),
              ),
              const SizedBox(height: 20),
              if (rejected) ...[
                if (rejectedReason?.trim().isNotEmpty ?? false) ...[
                  QaId(
                    AuthKeys.pendingRejectedReason,
                    child: SbCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            t.auth.pending.rejected_reason,
                            style: sb.text.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(rejectedReason!, style: sb.text.body),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  t.auth.pending.rejected_hint,
                  style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                ),
                const SizedBox(height: 20),
                SbButton(
                  label: t.auth.pending.resubmit,
                  expanded: true,
                  leading: const Icon(Icons.edit_outlined),
                  onPressed: onResubmit,
                  qaKey: AuthKeys.pendingResubmit,
                ),
                const SizedBox(height: 12),
                SbButton(
                  label: t.auth.pending.logout,
                  kind: SbButtonKind.outline,
                  expanded: true,
                  onPressed: onLogout,
                  qaKey: AuthKeys.pendingLogout,
                ),
                const SizedBox(height: 20),
              ],
              if (cardBlock != null) ...[
                cardBlock!,
                const SizedBox(height: 20),
              ],
              if (!rejected)
                SbCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(t.auth.pending.meanwhile, style: sb.text.titleSmall),
                      const SizedBox(height: 12),
                      _Bullet(t.auth.pending.meanwhile_capture),
                      const SizedBox(height: 8),
                      _Bullet(t.auth.pending.meanwhile_codes),
                      QaId(
                        AuthKeys.pendingMembersData,
                        child: _Bullet(t.auth.pending.meanwhile_data),
                      ),
                    ],
                  ),
                ),
              if (!rejected) ...[
                const SizedBox(height: 20),
                SbButton(
                  label: t.auth.pending.capture,
                  expanded: true,
                  leading: const Icon(Icons.add_location_alt_outlined),
                  onPressed: onCapture,
                  qaKey: AuthKeys.pendingCapture,
                ),
                const SizedBox(height: 12),
                SbButton(
                  label: t.auth.pending.refresh,
                  kind: SbButtonKind.outline,
                  expanded: true,
                  loading: refreshing,
                  leading: const Icon(Icons.refresh_rounded),
                  onPressed: onRefresh,
                  qaKey: AuthKeys.pendingRefresh,
                ),
                const SizedBox(height: 12),
                Text(
                  t.auth.pending.pull_hint,
                  textAlign: TextAlign.center,
                  style: sb.text.caption.copyWith(color: c.inkMuted),
                ),
              ],
            ],
          );
    final scroll = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: body,
        ),
      ),
    );
    return rejected
        ? scroll
        : RefreshIndicator(onRefresh: onPullRefresh, child: scroll);
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(Icons.check_rounded, size: 20, color: sb.colors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: sb.text.bodySmall)),
      ],
    );
  }
}
