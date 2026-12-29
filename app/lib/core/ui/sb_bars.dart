import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_icon_data.dart';
import 'sb_icon_set.dart';
import 'sb_surfaces.dart';
import 'sb_theme.dart';
import 'tokens.dart';

enum SbLeading { none, back, close }

class SbAppBar extends StatelessWidget {
  const SbAppBar({
    super.key,
    this.title,
    this.titleWidget,
    this.leading = SbLeading.none,
    this.onLeading,
    this.leadingLabel,
    this.actions = const [],
    this.safeTop = true,
    this.qaKey,
    this.leadingQaKey,
  });

  final String? title;
  final Widget? titleWidget;
  final SbLeading leading;
  final VoidCallback? onLeading;
  final String? leadingLabel;
  final List<Widget> actions;
  final bool safeTop;
  final String? qaKey;
  final String? leadingQaKey;

  static double heightFor(BuildContext context) {
    final sb = context.sb;
    if (sbTextScale(context) < 1.3 && !sb.isSun) return sb.sizing.appBar;
    return sb.sizing.appBar + 24;
  }

  static TextStyle titleStyle(BuildContext context) {
    final sb = context.sb;
    final scale = sbTextScale(context);
    final base = sb.text.title;
    if (scale < 1.3 && !sb.isSun) return base;
    final fit = (heightFor(context) - 16) / (2 * (base.height ?? 1.3) * scale);
    return base.copyWith(fontSize: math.min(base.fontSize ?? 20, fit));
  }

  static PreferredSizeWidget preferred(BuildContext context, SbAppBar bar) {
    return PreferredSize(
      preferredSize: Size.fromHeight(
        heightFor(context) + (bar.safeTop ? MediaQuery.paddingOf(context).top : 0),
      ),
      child: bar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final scale = sbTextScale(context);
    final bar = Container(
      height: heightFor(context),
      padding: EdgeInsets.only(left: leading == SbLeading.none ? sb.margin : 4, right: 4),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          bottom: BorderSide(color: sb.isSun ? c.lineStrong : c.line, width: sb.borderWidth),
        ),
      ),
      child: Row(
        children: [
          if (leading != SbLeading.none)
            sbQa(
              leading == SbLeading.back ? 'shell.back' : 'shell.close',
              sbQa(
                leadingQaKey,
                SbPressable(
                  onTap: onLeading,
                  radius: 24,
                  semanticLabel: leadingLabel,
                  excludeChildSemantics: true,
                  child: SizedBox(
                    width: sb.target,
                    height: sb.target,
                    child: Icon(
                      leading == SbLeading.back ? Icons.arrow_back_rounded : Icons.close_rounded,
                      color: c.ink,
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: Semantics(
              header: true,
              child:
                  titleWidget ??
                  Text(
                    title ?? '',
                    maxLines: scale >= 1.3 || sb.isSun ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle(context),
                  ),
            ),
          ),
          for (final a in actions) a,
        ],
      ),
    );
    return Material(
      color: c.surface,
      child: sbQa(qaKey, safeTop ? SafeArea(bottom: false, child: bar) : bar),
    );
  }
}

class SbAvatarButton extends StatelessWidget {
  const SbAvatarButton({
    super.key,
    this.name,
    required this.onTap,
    this.semanticLabel,
    this.qaKey,
    this.selected = false,
  });

  final String? name;
  final VoidCallback onTap;
  final String? semanticLabel;
  final String? qaKey;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return sbQa(
      qaKey,
      SbPressable(
        onTap: onTap,
        radius: 24,
        selected: selected,
        semanticLabel: semanticLabel,
        excludeChildSemantics: true,
        child: SizedBox(
          width: sb.target,
          height: sb.target,
          child: Center(child: SbAvatar(name: name, size: 40)),
        ),
      ),
    );
  }
}

enum SbSyncState { upToDate, pending, sending, offline, failed }

class SbSyncChip extends StatefulWidget {
  const SbSyncChip({
    super.key,
    required this.state,
    required this.label,
    this.count = 0,
    this.onTap,
    this.semanticLabel,
    this.qaKey,
    this.labelQaKey,
    this.badgeQaKey,
  });

  final SbSyncState state;
  final String label;
  final int count;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final String? qaKey;
  final String? labelQaKey;
  final String? badgeQaKey;

  @override
  State<SbSyncChip> createState() => _SbSyncChipState();
}

class _SbSyncChipState extends State<SbSyncChip> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void initState() {
    super.initState();
  }

  bool _first = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_first && widget.state == SbSyncState.sending && !sbReduceMotion(context)) {
      _spin.forward(from: 0);
    }
    _first = false;
  }

  @override
  void didUpdateWidget(SbSyncChip old) {
    super.didUpdateWidget(old);
    if (widget.state == SbSyncState.sending && old.state != SbSyncState.sending) {
      if (!sbReduceMotion(context)) _spin.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  IconData get _icon => switch (widget.state) {
    SbSyncState.upToDate => Icons.cloud_done_rounded,
    SbSyncState.pending => Icons.cloud_upload_rounded,
    SbSyncState.sending => Icons.sync_rounded,
    SbSyncState.offline => Icons.cloud_off_rounded,
    SbSyncState.failed => Icons.sync_problem_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final compact = sbTextScale(context) > 1.5;
    final failed = widget.state == SbSyncState.failed;
    final offline = widget.state == SbSyncState.offline;
    final fg = failed
        ? c.danger
        : offline
        ? c.onInfoContainer
        : c.inkMuted;
    final showLabel = failed || offline || !compact;
    final showBadge = widget.count > 0;
    Widget icon = Icon(_icon, size: 20, color: fg);
    if (widget.state == SbSyncState.sending) {
      icon = RotationTransition(turns: _spin, child: icon);
    }
    final badgeBg = failed ? c.danger : c.accent;
    final badgeFg = failed ? c.onDanger : c.onAccent;
    final chip = Container(
      constraints: BoxConstraints(minHeight: sb.target),
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
      decoration: BoxDecoration(
        color: failed
            ? c.dangerContainer
            : offline
            ? c.infoContainer
            : c.surfaceSunken,
        borderRadius: BorderRadius.circular(sb.target / 2),
        border: sb.isSun ? Border.all(color: c.lineStrong, width: 2) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          if (showLabel) ...[
            const SizedBox(width: 6),
            Flexible(
              child: sbQa(
                widget.labelQaKey,
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sb.text.labelSmall.copyWith(color: fg),
                ),
              ),
            ),
          ],
          if (showBadge) ...[
            const SizedBox(width: 6),
            sbQa(
              widget.badgeQaKey,
              Container(
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(10)),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    '${widget.count}',
                    style: sb.text.caption.copyWith(
                      color: badgeFg,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return sbQa(
      widget.qaKey,
      SbPressable(
        onTap: widget.onTap,
        radius: sb.target / 2,
        semanticLabel: widget.semanticLabel ?? widget.label,
        excludeChildSemantics: true,
        minSize: Size(sb.target, sb.target),
        child: Center(widthFactor: 1, child: chip),
      ),
    );
  }
}

class SbCaptureButton extends StatelessWidget {
  const SbCaptureButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.onLongPress,
    this.showLabel = true,
    this.qaKey,
    this.enabled = true,
  });

  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String label;
  final bool showLabel;
  final String? qaKey;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final size = sb.sizing.captureButton;
    final fill = sb.isSun ? c.primary : const Color(0xFF14503F);
    final disc = SbPressable(
      onTap: enabled ? onPressed : null,
      onLongPress: enabled ? onLongPress : null,
      radius: size,
      semanticLabel: label,
      excludeChildSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: enabled ? fill : c.surfaceSunken,
          shape: BoxShape.circle,
          border: Border.all(color: c.accent, width: 3),
          boxShadow: sb.floatShadow,
        ),
        alignment: Alignment.center,
        child: SbIcon(
          SbIcons.speciesPygargus,
          size: sb.isSun ? 32 : 28,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        sbQa(qaKey, disc),
        if (showLabel)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ExcludeSemantics(
              child: SizedBox(
                width: size + 24,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    textAlign: TextAlign.center,
                    style: sb.text.labelSmall.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SbNavItem {
  const SbNavItem({
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.qaKey,
    this.semanticLabel,
    this.badgeCount = 0,
    this.badgeQaKey,
  });

  final int badgeCount;
  final String? badgeQaKey;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final String? qaKey;
  final String? semanticLabel;
}

class SbNavBar extends StatelessWidget {
  const SbNavBar({
    super.key,
    required this.leading,
    this.trailing = const [],
    required this.selectedIndex,
    required this.onSelected,
    required this.capture,
  });

  final List<SbNavItem> leading;
  final List<SbNavItem> trailing;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget capture;

  static const protrusion = 12.0;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final barHeight = sb.sizing.navBar;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    Widget item(int i, SbNavItem it) {
      final selected = i == selectedIndex;
      return Expanded(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: sbQa(
            it.qaKey,
            Tooltip(
              message: it.label,
              triggerMode: TooltipTriggerMode.longPress,
              textStyle: sb.text.title.copyWith(color: c.onInverseSurface),
              child: SbPressable(
                onTap: () => onSelected(i),
                selected: selected,
                radius: SbRadius.m,
                scale: false,
                semanticLabel: it.semanticLabel ?? it.label,
                excludeChildSemantics: true,
                child: SizedBox(
                  height: barHeight,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: sbDuration(context, 150),
                        width: 56,
                        height: 32,
                        decoration: BoxDecoration(
                          color: selected ? c.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                          border: selected && sb.isSun
                              ? Border.all(color: c.lineStrong, width: 2)
                              : null,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              selected ? (it.selectedIcon ?? it.icon) : it.icon,
                              size: sb.iconSize,
                              color: selected ? c.onAccent : c.inkMuted,
                            ),
                            if (it.badgeCount > 0)
                              Positioned(
                                top: -2,
                                right: 4,
                                child: sbQa(
                                  it.badgeQaKey,
                                  Container(
                                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.danger,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(color: c.surface, width: 1.5),
                                    ),
                                    child: Text(
                                      it.badgeCount > 99 ? '99+' : '${it.badgeCount}',
                                      style: sb.text.labelSmall.copyWith(
                                        color: c.onDanger,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: Text(
                          it.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sb.text.labelSmall.copyWith(
                            color: selected ? c.ink : c.inkMuted,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: barHeight + protrusion + bottomInset,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: barHeight + bottomInset,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(
                  top: BorderSide(color: sb.isSun ? c.lineStrong : c.line, width: sb.borderWidth),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            height: barHeight + protrusion,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < leading.length; i++) item(i, leading[i]),
                SizedBox(
                  width: sb.sizing.captureButton + 24,
                  child: Align(alignment: Alignment.topCenter, child: capture),
                ),
                for (var i = 0; i < trailing.length; i++) item(leading.length + i, trailing[i]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
