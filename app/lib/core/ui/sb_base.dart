import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../qa/qa_id.dart';
import 'sb_icon_data.dart';
import 'sb_icon_set.dart';
import 'sb_theme.dart';
import 'tokens.dart';

Widget sbQa(String? key, Widget child) => key == null ? child : QaId(key, child: child);

double sbTextScale(BuildContext context) => MediaQuery.textScalerOf(context).scale(16) / 16;

class SbPressable extends StatefulWidget {
  const SbPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.selected,
    this.toggled,
    this.radius = SbRadius.s,
    this.haptic = false,
    this.overlay = true,
    this.scale = true,
    this.minSize,
    this.inGroup = false,
    this.excludeChildSemantics = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final bool? selected;
  final bool? toggled;
  final double radius;
  final bool haptic;
  final bool overlay;
  final bool scale;
  final Size? minSize;
  final bool inGroup;
  final bool excludeChildSemantics;

  @override
  State<SbPressable> createState() => _SbPressableState();
}

class _SbPressableState extends State<SbPressable> {
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  void _activate() {
    if (widget.haptic) HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final radius = BorderRadius.circular(widget.radius);
    Widget content = widget.child;
    if (widget.minSize != null) {
      content = ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: widget.minSize!.width,
          minHeight: widget.minSize!.height,
        ),
        child: content,
      );
    }
    if (widget.overlay) {
      content = Stack(
        children: [
          content,
          if (_pressed && _enabled)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: sb.colors.ink.withValues(alpha: 0.08),
                    borderRadius: radius,
                  ),
                ),
              ),
            ),
        ],
      );
    }
    if (widget.scale) {
      content = AnimatedScale(
        scale: _pressed && _enabled ? 0.98 : 1,
        duration: sbDuration(context, 100),
        curve: Curves.easeOut,
        child: content,
      );
    }
    if (_focused) {
      content = Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          Positioned(
            left: -4,
            top: -4,
            right: -4,
            bottom: -4,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: sb.colors.focus, width: 2),
                  borderRadius: BorderRadius.circular(widget.radius + 4),
                ),
              ),
            ),
          ),
        ],
      );
    }
    content = FocusableActionDetector(
      enabled: _enabled,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
        onTap: widget.onTap == null ? null : _activate,
        onLongPress: widget.onLongPress,
        child: content,
      ),
    );
    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      inMutuallyExclusiveGroup: widget.inGroup ? true : null,
      label: widget.semanticLabel,
      onTap: widget.onTap == null ? null : _activate,
      onLongPress: widget.onLongPress,
      excludeSemantics: widget.excludeChildSemantics,
      child: content,
    );
  }
}

class SbCheckMark extends StatelessWidget {
  const SbCheckMark({super.key, this.size = 18, required this.color, this.background});

  final double size;
  final Color color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(Icons.check_rounded, size: size - 2, color: color),
    );
  }
}

class SbGlyph extends StatelessWidget {
  const SbGlyph({super.key, required this.icon, this.size = 24, this.color, this.semanticLabel});

  final SbIconData icon;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) =>
      SbIcon(icon, size: size, color: color ?? context.sb.colors.ink, semanticLabel: semanticLabel);
}

SbIconData sbSpeciesIcon(String? code) =>
    SbIcons.byName('species_${code ?? 'unknown'}') ?? SbIcons.speciesUnknown;

SbIconData? sbSexIcon(String code) => SbIcons.byName('sex_$code');

SbIconData? sbBreedingIcon(int index) => SbIcons.byName('breeding_$index');

SbIconData sbStatusIcon(String code) => switch (code) {
  'suspected' => SbIcons.statusSuspected,
  'located' => SbIcons.statusLocated,
  'marked' => SbIcons.statusMarked,
  'protected' => SbIcons.statusProtected,
  'fledged' => SbIcons.statusFledged,
  'fledged_cleared' => SbIcons.statusCleared,
  'failed_protected' => SbIcons.statusFailedProtected,
  _ => SbIcons.statusFailed,
};
