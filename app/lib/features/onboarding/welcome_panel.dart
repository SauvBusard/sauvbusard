import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'onboarding_keys.dart';
import 'tutorial_model.dart';

class WelcomePanel extends StatefulWidget {
  const WelcomePanel({
    super.key,
    required this.kind,
    required this.name,
    required this.onStart,
    required this.onLater,
  });

  final WelcomeKind kind;
  final String name;
  final VoidCallback onStart;
  final VoidCallback onLater;

  @override
  State<WelcomePanel> createState() => _WelcomePanelState();
}

class _WelcomePanelState extends State<WelcomePanel> with SingleTickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_enter.value == 0 && !_enter.isAnimating) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _enter.value = 1;
      } else {
        _enter.forward();
      }
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final w = t.tutorial.welcome;
    final pending = widget.kind == WelcomeKind.pending;
    final points = pending
        ? [
            (Icons.hourglass_empty_rounded, w.pending_wait_title, w.pending_wait),
            (Icons.key_outlined, w.pending_codes_title, w.pending_codes),
            (Icons.lock_outline_rounded, w.pending_data_title, w.pending_data),
          ]
        : [
            (Icons.add_location_alt_outlined, w.capture_title, w.capture),
            (Icons.shield_outlined, w.protect_title, w.protect),
            (Icons.verified_user_outlined, w.trust_title, w.trust),
          ];
    final media = MediaQuery.of(context);
    final curve = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Positioned(left: 0, right: 0, bottom: 0, child: SbFurrows(height: 110)),
              const SbIllustration(kind: SbIllustrationKind.harrier, width: 180),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          w.eyebrow.toUpperCase(),
          style: sb.text.caption.copyWith(
            color: sb.isSun ? c.ink : c.primary,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(
            pending ? w.pending_title(name: widget.name) : w.title(name: widget.name),
            style: sb.text.headline,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          pending ? w.pending_lead : w.lead,
          style: sb.text.body.copyWith(color: sb.isSun ? c.ink : c.inkMuted),
        ),
        const SizedBox(height: 20),
        for (final (icon, title, body) in points) ...[
          _Point(icon: icon, title: title, body: body),
          const SizedBox(height: 14),
        ],
      ],
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!pending) ...[
          SbButton(
            qaKey: OnboardingKeys.welcomeStart,
            label: w.start,
            leading: const Icon(Icons.explore_outlined),
            expanded: true,
            onPressed: widget.onStart,
          ),
          const SizedBox(height: 4),
        ],
        SbButton(
          qaKey: OnboardingKeys.welcomeLater,
          label: pending ? w.pending_ok : w.later,
          kind: pending ? SbButtonKind.filled : SbButtonKind.text,
          expanded: true,
          onPressed: widget.onLater,
        ),
        if (!pending && sbTextScale(context) <= 1.3)
          Text(
            w.later_hint,
            textAlign: TextAlign.center,
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
      ],
    );
    return QaId(
      OnboardingKeys.welcome,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: t.tutorial.welcome.eyebrow,
        child: Material(
          color: c.background,
          child: Padding(
            padding: EdgeInsets.only(top: media.padding.top, bottom: media.padding.bottom),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: FadeTransition(
                  opacity: curve,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(curve),
                    child: Column(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(sb.margin + 4, 16, sb.margin + 4, 8),
                            child: content,
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: sb.isSun ? c.lineStrong : c.line, width: sb.borderWidth),
                            ),
                          ),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 12),
                            child: actions,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: sb.isSun ? c.surface : c.primaryContainer,
              borderRadius: BorderRadius.circular(SbRadius.s),
              border: sb.isSun ? Border.all(color: c.lineStrong, width: 2) : null,
            ),
            child: Icon(icon, color: sb.isSun ? c.ink : c.onPrimaryContainer, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: sb.text.label),
                const SizedBox(height: 2),
                Text(body, style: sb.text.bodySmall.copyWith(color: sb.isSun ? c.ink : c.inkMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
