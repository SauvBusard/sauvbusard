import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import 'sb_theme.dart';

abstract final class PrivacyCapture {
  static bool active = false;
  static const masked = '••••';

  static String text(String value) => active ? masked : value;
}

void rebuildAllElements(Element root) {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  visit(root);
}

class PrivacyMask extends StatelessWidget {
  const PrivacyMask({super.key, required this.child, this.map = false});

  final Widget child;
  final bool map;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        if (PrivacyCapture.active)
          Positioned.fill(
            child: CustomPaint(
              painter: _StripesPainter(base: c.surfaceSunken, stripe: c.line),
              child: map
                  ? Align(
                      alignment: const Alignment(0, 0.35),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          t.feedback.map_masked,
                          style: sb.text.label.copyWith(color: c.inkMuted),
                        ),
                      ),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}

class _StripesPainter extends CustomPainter {
  const _StripesPainter({required this.base, required this.stripe});

  final Color base;
  final Color stripe;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final paint = Paint()
      ..color = stripe
      ..strokeWidth = 2;
    for (var x = -size.height; x < size.width; x += 14) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_StripesPainter old) => old.base != base || old.stripe != stripe;
}
