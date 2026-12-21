import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_controls.dart';
import 'sb_icon_data.dart';
import 'sb_icon_set.dart';
import 'sb_theme.dart';
import 'tokens.dart';

enum SbTone { neutral, success, info, warning, danger, accent }

({Color bg, Color fg, Color accent}) sbToneColors(SbTheme sb, SbTone tone) {
  final c = sb.colors;
  return switch (tone) {
    SbTone.neutral => (bg: c.surfaceSunken, fg: c.ink, accent: c.inkMuted),
    SbTone.success => (bg: c.primaryContainer, fg: c.onPrimaryContainer, accent: c.primary),
    SbTone.info => (bg: c.infoContainer, fg: c.onInfoContainer, accent: c.info),
    SbTone.warning => (bg: c.warningContainer, fg: c.onWarningContainer, accent: c.warning),
    SbTone.danger => (bg: c.dangerContainer, fg: c.onDangerContainer, accent: c.danger),
    SbTone.accent => (bg: c.accentContainer, fg: c.onAccentContainer, accent: c.onAccentContainer),
  };
}

class SbCard extends StatelessWidget {
  const SbCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.tone,
    this.onTap,
    this.semanticLabel,
    this.qaKey,
    this.floating = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final SbTone? tone;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final String? qaKey;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final colors = tone == null ? null : sbToneColors(sb, tone!);
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: colors?.bg ?? (floating ? c.surfaceRaised : c.surface),
        borderRadius: BorderRadius.circular(SbRadius.m),
        border: Border.all(
          color: sb.isSun ? c.lineStrong : (colors == null ? c.line : Colors.transparent),
          width: sb.borderWidth,
        ),
        boxShadow: floating ? sb.floatShadow : null,
      ),
      child: child,
    );
    final content = onTap == null
        ? box
        : SbPressable(onTap: onTap, radius: SbRadius.m, semanticLabel: semanticLabel, child: box);
    return sbQa(qaKey, content);
  }
}

class SbFact extends StatelessWidget {
  const SbFact({
    super.key,
    required this.label,
    this.value,
    this.valueWidget,
    this.mono = false,
    this.icon,
    this.qaKey,
    this.muted = false,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;
  final bool mono;
  final SbIconData? icon;
  final String? qaKey;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final style = (mono ? sb.text.mono : sb.text.body).copyWith(color: muted ? c.inkMuted : c.ink);
    final body = valueWidget ?? Text(value ?? '', style: style);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SbIcon(icon!, size: 20, color: c.inkMuted),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
              sbQa(qaKey, body),
            ],
          ),
        ),
      ],
    );
  }
}

class SbFactGroup extends StatelessWidget {
  const SbFactGroup({
    super.key,
    required this.title,
    required this.children,
    this.action,
    this.tone,
    this.qaKey,
    this.columns = 1,
  });

  final String title;
  final List<Widget> children;
  final Widget? action;
  final SbTone? tone;
  final String? qaKey;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final cols = sbTextScale(context) > 1.4 ? 1 : columns;
    Widget body;
    if (cols == 1) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            children[i],
          ],
        ],
      );
    } else {
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += cols) {
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = 0; j < cols; j++) ...[
                if (j > 0) const SizedBox(width: 12),
                Expanded(
                  child: i + j < children.length ? children[i + j] : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        );
      }
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
        ],
      );
    }
    return SbCard(
      qaKey: qaKey,
      tone: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title.toUpperCase(),
                    style: sb.text.caption.copyWith(
                      color: c.inkMuted,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 12),
          body,
        ],
      ),
    );
  }
}

class SbListRow extends StatelessWidget {
  const SbListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.switchValue,
    this.onSwitch,
    this.chevron = false,
    this.entity = false,
    this.danger = false,
    this.enabled = true,
    this.semanticLabel,
    this.qaKey,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;
  final bool chevron;
  final bool entity;
  final bool danger;
  final bool enabled;
  final String? semanticLabel;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final minHeight = entity ? 72.0 : (sb.isSun ? 64.0 : 56.0);
    final isSwitch = switchValue != null;
    final fg = !enabled ? c.inkMuted : (danger ? c.danger : c.ink);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: Row(
          children: [
            if (leading != null) ...[
              IconTheme(
                data: IconThemeData(color: danger ? c.danger : c.inkMuted, size: sb.iconSize),
                child: leading!,
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: (entity ? sb.text.label : sb.text.body).copyWith(color: fg)),
                  if (subtitle != null)
                    Text(subtitle!, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (isSwitch)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: Switch(value: switchValue!, onChanged: enabled ? (_) {} : null),
                  ),
                ),
              ),
            if (chevron)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(Icons.chevron_right_rounded, color: c.inkMuted),
              ),
          ],
        ),
      ),
    );
    final content = SbPressable(
      onTap: !enabled ? null : (isSwitch ? () => onSwitch?.call(!switchValue!) : onTap),
      toggled: switchValue,
      radius: 0,
      scale: false,
      semanticLabel: semanticLabel,
      child: row,
    );
    return sbQa(qaKey, content);
  }
}

class SbStatusPill extends StatelessWidget {
  const SbStatusPill({
    super.key,
    required this.label,
    this.icon,
    this.sbIcon,
    this.tone = SbTone.neutral,
    this.fill,
    this.textColor,
    this.outlined = false,
    this.qaKey,
  });

  factory SbStatusPill.level({
    Key? key,
    required String code,
    required String label,
    String? qaKey,
  }) {
    final token = SbLevels.all[code] ?? SbLevels.all['new']!;
    return SbStatusPill(
      key: key,
      label: label,
      fill: token.fill,
      textColor: token.text,
      outlined: token.fill == null,
      qaKey: qaKey,
    );
  }

  final String label;
  final IconData? icon;
  final SbIconData? sbIcon;
  final SbTone tone;
  final Color? fill;
  final Color? textColor;
  final bool outlined;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final colors = sbToneColors(sb, tone);
    final bg = fill ?? (outlined ? Colors.transparent : colors.bg);
    final fg = textColor ?? (outlined ? sb.colors.ink : colors.fg);
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: outlined || sb.isSun
            ? Border.all(color: sb.colors.lineStrong, width: sb.borderWidth)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
          if (sbIcon != null) ...[SbIcon(sbIcon!, size: 18, color: fg), const SizedBox(width: 6)],
          Flexible(
            child: Text(label, style: sb.text.labelSmall.copyWith(color: fg)),
          ),
        ],
      ),
    );
    return sbQa(qaKey, Semantics(label: label, excludeSemantics: true, child: pill));
  }
}

class SbAvatar extends StatelessWidget {
  const SbAvatar({
    super.key,
    this.name,
    this.size = 40,
    this.hidden = false,
    this.deleted = false,
    this.semanticLabel,
  });

  final String? name;
  final double size;
  final bool hidden;
  final bool deleted;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final special = hidden || deleted;
    final initial = (name == null || name!.isEmpty)
        ? '?'
        : String.fromCharCode(name!.runes.first).toUpperCase();
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: special ? c.surfaceSunken : c.accentContainer,
          shape: BoxShape.circle,
          border: Border.all(
            color: special ? c.lineStrong : (sb.isSun ? c.lineStrong : c.accent),
            width: sb.isSun ? 2 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: special
            ? Icon(
                hidden ? Icons.visibility_off_rounded : Icons.person_off_rounded,
                size: size * 0.5,
                color: c.inkMuted,
              )
            : Text(
                initial,
                style: (size >= 72 ? sb.text.headline : sb.text.label).copyWith(
                  color: c.onAccentContainer,
                  fontSize: size * 0.42,
                  height: 1,
                ),
              ),
      ),
    );
  }
}

enum SbSkeletonKind { line, tile, card, list }

class SbSkeleton extends StatefulWidget {
  const SbSkeleton({
    super.key,
    this.kind = SbSkeletonKind.line,
    this.count = 1,
    this.appearAfter = const Duration(milliseconds: 300),
    this.width,
    this.height,
  });

  final SbSkeletonKind kind;
  final int count;
  final Duration appearAfter;
  final double? width;
  final double? height;

  @override
  State<SbSkeleton> createState() => _SbSkeletonState();
}

class _SbSkeletonState extends State<SbSkeleton> {
  Timer? _timer;
  late bool _visible = widget.appearAfter == Duration.zero;

  @override
  void initState() {
    super.initState();
    if (!_visible) {
      _timer = Timer(widget.appearAfter, () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final color = sb.colors.surfaceSunken;
    Widget box(double? w, double h, double r) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(r)),
    );
    Widget one() => switch (widget.kind) {
      SbSkeletonKind.line => box(widget.width, widget.height ?? 16, SbRadius.xs),
      SbSkeletonKind.tile => box(widget.width, widget.height ?? 64, SbRadius.m),
      SbSkeletonKind.card => box(widget.width, widget.height ?? 120, SbRadius.m),
      SbSkeletonKind.list => Row(
        children: [
          box(40, 40, 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                box(null, 16, SbRadius.xs),
                const SizedBox(height: 8),
                box(160, 12, SbRadius.xs),
              ],
            ),
          ),
        ],
      ),
    };
    final gap = widget.kind == SbSkeletonKind.list ? 20.0 : 12.0;
    return Semantics(
      container: true,
      liveRegion: false,
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: _visible ? 1 : 0,
          duration: sbDuration(context, 150),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.count; i++) ...[if (i > 0) SizedBox(height: gap), one()],
            ],
          ),
        ),
      ),
    );
  }
}

enum SbIllustrationKind { field, nest, wait, bin, offline, harrier }

class SbIllustration extends StatelessWidget {
  const SbIllustration({super.key, required this.kind, this.width = 160});

  final SbIllustrationKind kind;
  final double width;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final layers = <(SbIconData, Color)>[
      (
        SbIcons.illusField,
        sb.isSun ? c.lineStrong : (sb.isDark ? c.line : c.accent.withValues(alpha: 0.55)),
      ),
      ...switch (kind) {
        SbIllustrationKind.field || SbIllustrationKind.harrier => [
          (SbIcons.illusHarrier, c.primary),
          (SbIcons.illusFlightline, c.accent),
        ],
        SbIllustrationKind.nest => [(SbIcons.illusNest, c.primary)],
        SbIllustrationKind.wait => [(SbIcons.illusWait, c.primary)],
        SbIllustrationKind.bin => [(SbIcons.illusBin, c.primary)],
        SbIllustrationKind.offline => [(SbIcons.illusOffline, c.inkMuted)],
      },
    ];
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: width * 0.75,
        child: Stack(
          children: [
            for (final (data, color) in layers)
              Positioned.fill(
                child: SbIcon(data, size: width, color: color),
              ),
          ],
        ),
      ),
    );
  }
}

class SbEmptyState extends StatelessWidget {
  const SbEmptyState({
    super.key,
    required this.title,
    this.message,
    this.illustration,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.qaKey,
    this.actionQaKey,
  });

  final String title;
  final String? message;
  final SbIllustrationKind? illustration;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? qaKey;
  final String? actionQaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      qaKey,
      Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(sb.margin + 8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (illustration != null) SbIllustration(kind: illustration!),
                if (icon != null)
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(color: c.surfaceSunken, shape: BoxShape.circle),
                    child: Icon(icon, size: 32, color: c.inkMuted),
                  ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(title, textAlign: TextAlign.center, style: sb.text.titleSmall),
                ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                  ),
                ],
                if (actionLabel != null) ...[
                  const SizedBox(height: 20),
                  SbButton(label: actionLabel!, onPressed: onAction, qaKey: actionQaKey),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SbErrorState extends StatelessWidget {
  const SbErrorState({
    super.key,
    required this.title,
    required this.retryLabel,
    required this.onRetry,
    this.qaKey,
    this.retryQaKey,
  });

  final String title;
  final String retryLabel;
  final VoidCallback? onRetry;
  final String? qaKey;
  final String? retryQaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final colors = sbToneColors(sb, SbTone.danger);
    return sbQa(
      qaKey,
      SbCard(
        tone: SbTone.danger,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline_rounded, color: colors.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(title, style: sb.text.body.copyWith(color: colors.fg)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: SbButton(
                label: retryLabel,
                onPressed: onRetry,
                kind: SbButtonKind.dangerOutline,
                leading: const Icon(Icons.refresh_rounded),
                qaKey: retryQaKey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SbMenuEntry {
  const SbMenuEntry({
    required this.label,
    required this.onTap,
    this.icon,
    this.danger = false,
    this.qaKey,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool danger;
  final String? qaKey;
}

class SbOverflowMenu extends StatelessWidget {
  const SbOverflowMenu({super.key, required this.entries, required this.semanticLabel, this.qaKey});

  final List<SbMenuEntry> entries;
  final String semanticLabel;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      qaKey,
      PopupMenuButton<int>(
        tooltip: semanticLabel,
        icon: Icon(Icons.more_vert_rounded, color: c.ink),
        iconSize: sb.iconSize,
        constraints: const BoxConstraints(minWidth: 200),
        style: IconButton.styleFrom(minimumSize: Size(sb.target, sb.target)),
        onSelected: (i) => entries[i].onTap(),
        itemBuilder: (context) => [
          for (var i = 0; i < entries.length; i++)
            PopupMenuItem<int>(
              value: i,
              height: sb.target,
              child: sbQa(
                entries[i].qaKey,
                Row(
                  children: [
                    if (entries[i].icon != null) ...[
                      Icon(
                        entries[i].icon,
                        size: 22,
                        color: entries[i].danger ? c.danger : c.inkMuted,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Flexible(
                      child: Text(
                        entries[i].label,
                        style: sb.text.body.copyWith(color: entries[i].danger ? c.danger : c.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
