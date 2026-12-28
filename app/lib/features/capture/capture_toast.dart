import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';

ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showFlightLineToast(
  BuildContext context, {
  required String message,
  required String qaKey,
  String? actionLabel,
  String? actionQaKey,
  VoidCallback? onAction,
}) {
  final sb = context.sb;
  final c = sb.colors;
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  return messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 4),
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.inverseSurface,
      margin: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 16),
      padding: EdgeInsets.zero,
      elevation: sb.isSun ? 0 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SbRadius.s),
        side: sb.isSun
            ? BorderSide(color: c.onInverseSurface, width: 2)
            : BorderSide.none,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      sbQa(
                        qaKey,
                        Text(
                          message,
                          style: sb.text.bodySmall.copyWith(
                            color: c.onInverseSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      _FlightLineTrace(color: c.accent),
                    ],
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
                      constraints: BoxConstraints(
                        minHeight: sb.target,
                        minWidth: sb.target,
                      ),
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

class _FlightLineTrace extends StatelessWidget {
  const _FlightLineTrace({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final reduce = sbReduceMotion(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduce ? 1 : 0, end: 1),
        duration: sbDuration(context, 650),
        curve: const Interval(250 / 650, 1, curve: Curves.easeOut),
        builder: (context, progress, _) => CustomPaint(
          size: const Size(72, 8),
          painter: _TracePainter(color: color, progress: progress),
        ),
      ),
    );
  }
}

class _TracePainter extends CustomPainter {
  const _TracePainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.8)
      ..quadraticBezierTo(
        size.width * 0.5,
        -size.height * 0.4,
        size.width,
        size.height * 0.3,
      );
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_TracePainter old) =>
      old.progress != progress || old.color != color;
}
