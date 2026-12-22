import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/sync_status_chip.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.child,
    this.parent = '/settings',
    this.scrollable = true,
    this.onBack,
    this.leadingQaKey,
  });

  final String title;
  final Widget child;
  final String parent;
  final bool scrollable;
  final VoidCallback? onBack;
  final String? leadingQaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Scaffold(
      appBar: SbAppBar.preferred(
        context,
        SbAppBar(
          title: title,
          leading: SbLeading.back,
          leadingLabel: t.common.back,
          leadingQaKey: leadingQaKey,
          onLeading: onBack ?? () => leaveTo(context, parent),
          actions: const [SyncStatusChip(), SizedBox(width: 8)],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: SbSizing.maxContentWidth),
            child: scrollable
                ? SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
                    child: child,
                  )
                : child,
          ),
        ),
      ),
    );
  }
}

void leaveTo(BuildContext context, String parent) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(parent);
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Semantics(
                header: true,
                child: Text(
                  title!.toUpperCase(),
                  style: sb.text.caption.copyWith(
                    color: c.inkMuted,
                    fontWeight: sb.isSun ? FontWeight.w700 : FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          SbCard(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SbRadius.m - 1),
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: sb.isSun ? 2 : 1,
                        indent: sb.margin,
                        color: sb.isSun ? c.lineStrong : c.line,
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.message, this.qaKey});

  final String message;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final colors = sbToneColors(sb, SbTone.danger);
    return Semantics(
      liveRegion: true,
      container: true,
      child: SbCard(
        qaKey: qaKey,
        tone: SbTone.danger,
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: colors.accent, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: sb.text.bodySmall.copyWith(color: colors.fg)),
            ),
          ],
        ),
      ),
    );
  }
}
