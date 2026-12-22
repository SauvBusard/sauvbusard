import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand/partner_logo.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';
import 'auth_widgets.dart';

const emblemAsset = 'assets/brand/emblem.png';

class AuthHero extends StatelessWidget {
  const AuthHero({super.key});

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final compact = MediaQuery.viewInsetsOf(context).bottom > 0;
    final duration = sbDuration(context, 200);
    final size = compact ? 56.0 : 96.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          height: compact ? 72 : 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedOpacity(
                  duration: duration,
                  opacity: compact ? 0 : 1,
                  child: const SbFurrows(),
                ),
              ),
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                width: size,
                height: size,
                child: Image.asset(
                  emblemAsset,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AuthHeadline(t.shell.app_name, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(
          t.auth.tagline,
          textAlign: TextAlign.center,
          style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.children,
    this.title,
    this.headline,
    this.intro,
    this.primary,
    this.secondary,
    this.reason,
    this.showBack = false,
    this.onBack,
    this.hero = false,
    this.partner = false,
  });

  final List<Widget> children;
  final String? title;
  final String? headline;
  final String? intro;
  final Widget? primary;
  final Widget? secondary;
  final String? reason;
  final bool showBack;
  final VoidCallback? onBack;
  final bool hero;
  final bool partner;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final hasBar = showBack || title != null;
    final stacked = sbTextScale(context) > 1.3;
    final bottom = primary == null
        ? null
        : SbStickyActionBar(
            primary: primary!,
            secondary: stacked ? null : secondary,
            reason: reason,
          );
    return Scaffold(
      backgroundColor: sb.colors.background,
      appBar: hasBar
          ? SbAppBar.preferred(
              context,
              SbAppBar(
                title: title,
                leading: showBack ? SbLeading.back : SbLeading.none,
                leadingLabel: t.common.back,
                leadingQaKey: showBack ? AuthKeys.back : null,
                onLeading:
                    onBack ??
                    () {
                      final router = GoRouter.maybeOf(context);
                      if (router != null && router.canPop()) {
                        router.pop();
                      } else {
                        Navigator.maybeOf(context)?.maybePop();
                      }
                    },
              ),
            )
          : null,
      body: SafeArea(
        top: !hasBar,
        bottom: bottom == null,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  sb.margin,
                  hero ? 0 : 24,
                  sb.margin,
                  24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (hero) const AuthHero(),
                        if (headline != null) ...[
                          AuthHeadline(headline!),
                          const SizedBox(height: 12),
                        ],
                        if (intro != null) ...[
                          Text(
                            intro!,
                            style: sb.text.body.copyWith(
                              color: sb.colors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        ...children,
                        if (stacked && secondary != null) ...[
                          const SizedBox(height: 12),
                          secondary!,
                        ],
                        if (partner) ...[
                          const SizedBox(height: 32),
                          const Center(child: PartnerLogo()),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ?bottom,
          ],
        ),
      ),
    );
  }
}
