import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/save_feedback.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';
import 'auth_widgets.dart';

const _clipboardLifetime = Duration(seconds: 60);

class RecoveryCodesView extends StatefulWidget {
  const RecoveryCodesView({
    super.key,
    required this.codes,
    required this.onDone,
    this.doneLabel,
    this.footer,
  });

  final List<String> codes;
  final VoidCallback onDone;
  final String? doneLabel;
  final Widget? footer;

  @override
  State<RecoveryCodesView> createState() => _RecoveryCodesViewState();
}

class _RecoveryCodesViewState extends State<RecoveryCodesView> {
  bool _confirmed = false;
  Timer? _timer;
  String? _copied;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    final text = widget.codes.join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    _copied = text;
    _timer?.cancel();
    _timer = Timer(_clipboardLifetime, _clearClipboard);
    if (mounted) SbToast.show(context, message: t.auth.recovery_codes.copied);
  }

  Future<void> _clearClipboard() async {
    final mine = _copied;
    _copied = null;
    if (mine == null) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text == mine) {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  }

  Future<void> _share() async {
    final saver = ProviderScope.containerOf(context).read(fileSaverProvider);
    final lines = [
      t.auth.recovery_codes.file_header,
      '',
      for (var i = 0; i < widget.codes.length; i++)
        '${i + 1}. ${widget.codes[i]}',
      '',
    ];
    await saveFileWith(
      context,
      saver,
      filename: t.auth.recovery_codes.file_name,
      bytes: Uint8List.fromList(utf8.encode(lines.join('\n'))),
      mimeType: 'text/plain',
    );
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final single = sbTextScale(context) > 1.3;
    return QaId(
      AuthKeys.recoveryCodesScreen,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(sb.margin, 24, sb.margin, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthHeadline(t.auth.recovery_codes.title),
                      const SizedBox(height: 12),
                      Text(
                        t.auth.recovery_codes.body,
                        style: sb.text.body.copyWith(color: sb.colors.inkMuted),
                      ),
                      const SizedBox(height: 20),
                      QaId(
                        AuthKeys.recoveryCodesList,
                        child: _Ticket(codes: widget.codes, single: single),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SbButton(
                            label: t.auth.recovery_codes.copy,
                            kind: SbButtonKind.outline,
                            leading: const Icon(Icons.content_copy_rounded),
                            onPressed: _copy,
                            qaKey: AuthKeys.recoveryCodesCopy,
                          ),
                          SbButton(
                            label: t.auth.recovery_codes.share,
                            kind: SbButtonKind.outline,
                            leading: const Icon(Icons.ios_share_rounded),
                            onPressed: _share,
                            qaKey: AuthKeys.recoveryCodesShare,
                          ),
                        ],
                      ),
                      ?widget.footer,
                      const SizedBox(height: 20),
                      AuthCheckRow(
                        value: _confirmed,
                        onChanged: (v) => setState(() => _confirmed = v),
                        label: t.auth.recovery_codes.confirm,
                        qaKey: AuthKeys.recoveryCodesConfirm,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SbStickyActionBar(
            primary: SbButton(
              label: widget.doneLabel ?? t.auth.recovery_codes.continue_,
              expanded: true,
              onPressed: _confirmed ? widget.onDone : null,
              qaKey: AuthKeys.recoveryCodesContinue,
            ),
          ),
        ],
      ),
    );
  }
}

class _Ticket extends StatelessWidget {
  const _Ticket({required this.codes, required this.single});

  final List<String> codes;
  final bool single;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    Widget entry(int index) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${index + 1}',
              style: sb.text.caption.copyWith(
                color: c.inkMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(codes[index], style: sb.text.mono, maxLines: 1),
            ),
          ),
        ],
      ),
    );
    final half = (codes.length + 1) ~/ 2;
    final body = single
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (var i = 0; i < codes.length; i++) entry(i)],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(children: [for (var i = 0; i < half; i++) entry(i)]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    for (var i = half; i < codes.length; i++) entry(i),
                  ],
                ),
              ),
            ],
          );
    return CustomPaint(
      painter: _DashedBorder(
        color: sb.isSun ? c.ink : c.lineStrong,
        fill: c.surfaceSunken,
        width: sb.isSun ? 2 : 1.5,
      ),
      child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), child: body),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.fill, required this.width});

  final Color color;
  final Color fill;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2),
      const Radius.circular(SbRadius.m),
    );
    canvas.drawRRect(rrect, Paint()..color = fill);
    final path = Path()..addRRect(rrect);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + 8, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), stroke);
        distance += 14;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.fill != fill || old.width != width;
}
