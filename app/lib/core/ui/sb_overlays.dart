import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_controls.dart';
import 'sb_surfaces.dart';
import 'sb_theme.dart';
import 'tokens.dart';

class SbSheetFrame extends StatelessWidget {
  const SbSheetFrame({
    super.key,
    this.title,
    required this.child,
    this.action,
    this.handle = true,
    this.scrollable = true,
  });

  final String? title;
  final Widget child;
  final Widget? action;
  final bool handle;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (handle)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.lineStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        if (title != null)
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin, 6, sb.margin, 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(header: true, child: Text(title!, style: sb.text.title)),
                ),
                ?action,
              ],
            ),
          ),
        if (scrollable)
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(sb.margin, 4, sb.margin, 16),
              child: child,
            ),
          )
        else
          Flexible(child: child),
      ],
    );
  }
}

Future<T?> showSbSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  Widget? action,
  bool scrollable = true,
}) {
  final sb = context.sb;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    useSafeArea: true,
    backgroundColor: sb.colors.surfaceRaised,
    constraints: BoxConstraints(maxWidth: SbSizing.maxContentWidth),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(SbRadius.l)),
    ),
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height * 0.8;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: height),
        child: SafeArea(
          top: false,
          child: SbSheetFrame(
            title: title,
            action: action,
            scrollable: scrollable,
            child: Builder(builder: builder),
          ),
        ),
      );
    },
  );
}

class SbOption<T> {
  const SbOption({required this.value, required this.label, this.subtitle, this.code});

  final T value;
  final String label;
  final String? subtitle;
  final String? code;
}

Future<T?> showSbOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<SbOption<T>> options,
  T? selected,
  String? qaKey,
  String? searchHint,
}) {
  return showSbSheet<T>(
    context: context,
    title: title,
    builder: (sheetContext) =>
        _OptionList<T>(options: options, selected: selected, qaKey: qaKey, searchHint: searchHint),
  );
}

class _OptionList<T> extends StatefulWidget {
  const _OptionList({required this.options, this.selected, this.qaKey, this.searchHint});

  final List<SbOption<T>> options;
  final T? selected;
  final String? qaKey;
  final String? searchHint;

  @override
  State<_OptionList<T>> createState() => _OptionListState<T>();
}

class _OptionListState<T> extends State<_OptionList<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final q = _query.toLowerCase();
    final shown = [
      for (final o in widget.options)
        if (q.isEmpty || o.label.toLowerCase().contains(q)) o,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.searchHint != null && widget.options.length > 8)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SbTextField(
              hint: widget.searchHint,
              onChanged: (v) => setState(() => _query = v),
              suffix: Icon(Icons.search_rounded, color: c.inkMuted),
            ),
          ),
        for (final option in shown)
          sbQa(
            widget.qaKey == null ? null : '${widget.qaKey}.option.${option.code ?? option.value}',
            SbListRow(
              title: option.label,
              subtitle: option.subtitle,
              trailing: option.value == widget.selected
                  ? Icon(Icons.check_rounded, color: c.primary)
                  : null,
              onTap: () => Navigator.of(context).pop(option.value),
              semanticLabel: option.label,
            ),
          ),
      ],
    );
  }
}

class SbPanel extends StatelessWidget {
  const SbPanel({
    super.key,
    required this.builder,
    this.title,
    this.action,
    this.initialSize = 0.55,
    this.maxSize = 0.9,
    this.minSize = 0.2,
    this.qaKey,
  });

  final Widget Function(BuildContext context, ScrollController controller) builder;
  final String? title;
  final Widget? action;
  final double initialSize;
  final double maxSize;
  final double minSize;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      qaKey,
      DraggableScrollableSheet(
        initialChildSize: initialSize,
        minChildSize: minSize,
        maxChildSize: maxSize,
        snap: true,
        snapSizes: [initialSize, maxSize],
        builder: (context, controller) {
          return DecoratedBox(
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(SbRadius.l)),
              boxShadow: sb.floatShadow,
              border: sb.isSun ? Border.all(color: c.lineStrong, width: 2) : null,
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.lineStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                if (title != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(sb.margin, 4, sb.margin, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(header: true, child: Text(title!, style: sb.text.title)),
                        ),
                        ?action,
                      ],
                    ),
                  ),
                Expanded(child: builder(context, controller)),
              ],
            ),
          );
        },
      ),
    );
  }
}

Future<bool> showSbConfirm({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
  String? confirmQaKey,
  String? cancelQaKey,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => SbConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      confirmQaKey: confirmQaKey,
      cancelQaKey: cancelQaKey,
    ),
  );
  return result ?? false;
}

class SbConfirmDialog extends StatelessWidget {
  const SbConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    this.destructive = false,
    this.confirmQaKey,
    this.cancelQaKey,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final String? confirmQaKey;
  final String? cancelQaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Dialog(
      backgroundColor: sb.colors.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: sb.margin + 8, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SbRadius.m),
        side: sb.isSun ? BorderSide(color: sb.colors.lineStrong, width: 2) : BorderSide.none,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(title, style: sb.text.title)),
              const SizedBox(height: 12),
              Text(message, style: sb.text.body),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  SbButton(
                    label: cancelLabel,
                    kind: SbButtonKind.text,
                    onPressed: () => Navigator.of(context).pop(false),
                    qaKey: cancelQaKey,
                  ),
                  SbButton(
                    label: confirmLabel,
                    kind: destructive ? SbButtonKind.danger : SbButtonKind.filled,
                    onPressed: () => Navigator.of(context).pop(true),
                    qaKey: confirmQaKey,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

abstract final class SbToast {
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context, {
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
    String? qaKey,
    String? actionQaKey,
  }) {
    final sb = context.sb;
    final c = sb.colors;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    return messenger.showSnackBar(
      SnackBar(
        duration: Duration(seconds: actionLabel == null ? 4 : 7),
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.inverseSurface,
        margin: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 16),
        padding: EdgeInsets.zero,
        elevation: sb.isSun ? 0 : 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SbRadius.s),
          side: sb.isSun ? BorderSide(color: c.onInverseSurface, width: 2) : BorderSide.none,
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target),
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: sbQa(
                      qaKey,
                      Text(message, style: sb.text.bodySmall.copyWith(color: c.onInverseSurface)),
                    ),
                  ),
                ),
                if (actionLabel != null)
                  sbQa(
                    actionQaKey,
                    SbPressable(
                      onTap: () {
                        messenger.hideCurrentSnackBar();
                        onAction?.call();
                      },
                      semanticLabel: actionLabel,
                      excludeChildSemantics: true,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: sb.target, minWidth: sb.target),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Center(
                            child: Text(
                              actionLabel,
                              style: sb.text.label.copyWith(color: c.accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SbToastView extends StatelessWidget {
  const SbToastView({super.key, required this.message, this.actionLabel});

  final String message;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Container(
      constraints: BoxConstraints(minHeight: sb.target),
      padding: const EdgeInsets.only(left: 16),
      decoration: BoxDecoration(
        color: c.inverseSurface,
        borderRadius: BorderRadius.circular(SbRadius.s),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(message, style: sb.text.bodySmall.copyWith(color: c.onInverseSurface)),
            ),
          ),
          if (actionLabel != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(actionLabel!, style: sb.text.label.copyWith(color: c.accent)),
            ),
        ],
      ),
    );
  }
}

enum SbNoticeKind { info, warning, error, security, success }

class SbNoticeAction {
  const SbNoticeAction({required this.label, required this.onTap, this.qaKey});

  final String label;
  final VoidCallback onTap;
  final String? qaKey;
}

class SbNotice extends StatelessWidget {
  const SbNotice({
    super.key,
    required this.message,
    this.kind = SbNoticeKind.info,
    this.action,
    this.onDismiss,
    this.dismissLabel,
    this.icon,
    this.qaKey,
    this.dismissQaKey,
    this.segments,
  });

  final String message;
  final SbNoticeKind kind;
  final SbNoticeAction? action;
  final VoidCallback? onDismiss;
  final String? dismissLabel;
  final IconData? icon;
  final String? qaKey;
  final String? dismissQaKey;
  final List<SbNoticeAction>? segments;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final tone = switch (kind) {
      SbNoticeKind.info => SbTone.info,
      SbNoticeKind.warning || SbNoticeKind.security => SbTone.warning,
      SbNoticeKind.error => SbTone.danger,
      SbNoticeKind.success => SbTone.success,
    };
    final colors = sbToneColors(sb, tone);
    final glyph =
        icon ??
        switch (kind) {
          SbNoticeKind.info => Icons.cloud_off_rounded,
          SbNoticeKind.warning => Icons.warning_amber_rounded,
          SbNoticeKind.error => Icons.sync_problem_rounded,
          SbNoticeKind.security => Icons.shield_outlined,
          SbNoticeKind.success => Icons.check_circle_outline_rounded,
        };
    Widget linkButton(SbNoticeAction a, {double pad = 8}) => sbQa(
      a.qaKey,
      SbPressable(
        onTap: a.onTap,
        semanticLabel: a.label,
        excludeChildSemantics: true,
        radius: SbRadius.xs,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target, minWidth: sb.target),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Center(
              widthFactor: 1,
              child: Text(
                a.label,
                style: sb.text.labelSmall.copyWith(
                  color: colors.fg,
                  decoration: TextDecoration.underline,
                  decorationColor: colors.fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final body = segments != null
        ? Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < segments!.length; i++) ...[
                  if (i > 0) Text('\u00B7', style: sb.text.bodySmall.copyWith(color: colors.fg)),
                  linkButton(segments![i], pad: 4),
                ],
              ],
            ),
          )
        : Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(message, style: sb.text.bodySmall.copyWith(color: colors.fg)),
            ),
          );
    final row = Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: EdgeInsets.only(left: sb.margin, right: 4),
      decoration: BoxDecoration(
        color: colors.bg,
        border: Border(
          bottom: BorderSide(
            color: sb.isSun ? sb.colors.lineStrong : sb.colors.line,
            width: sb.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(glyph, size: 20, color: colors.accent),
          const SizedBox(width: 10),
          body,
          if (action != null) linkButton(action!),
          if (onDismiss != null)
            sbQa(
              dismissQaKey,
              SbPressable(
                onTap: onDismiss,
                radius: 24,
                semanticLabel: dismissLabel,
                excludeChildSemantics: true,
                child: SizedBox(
                  width: sb.target,
                  height: sb.target,
                  child: Icon(Icons.close_rounded, size: 20, color: colors.fg),
                ),
              ),
            ),
        ],
      ),
    );
    return Semantics(liveRegion: true, container: true, child: sbQa(qaKey, row));
  }
}

class SbNoticeStack extends StatelessWidget {
  const SbNoticeStack({super.key, required this.notices});

  final List<Widget?> notices;

  @override
  Widget build(BuildContext context) {
    Widget? first;
    for (final n in notices) {
      if (n != null) {
        first = n;
        break;
      }
    }
    return AnimatedSize(
      duration: sbDuration(context, 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: sbDuration(context, 150),
        child: first ?? const SizedBox(width: double.infinity),
      ),
    );
  }
}
