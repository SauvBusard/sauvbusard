import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_widgets.dart';
import '../settings/diagnostic_actions.dart';
import 'membership_card_flow.dart';
import 'membership_card_upload.dart';

class MembershipCardSender extends ConsumerStatefulWidget {
  const MembershipCardSender({
    super.key,
    required this.keyPrefix,
    required this.buttonKey,
    required this.label,
    this.filled = true,
    this.confirm,
    this.autoStart = false,
  });

  final String keyPrefix;
  final String buttonKey;
  final String label;
  final bool filled;
  final Future<bool> Function(BuildContext context)? confirm;
  final bool autoStart;

  @override
  ConsumerState<MembershipCardSender> createState() =>
      _MembershipCardSenderState();
}

class _MembershipCardSenderState extends ConsumerState<MembershipCardSender> {
  late final CardUploadController _controller;
  bool _preparing = false;
  String? _prepareError;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(cardUploadProvider.notifier);
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_start());
      });
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    Future<void>.microtask(controller.release);
    super.dispose();
  }

  Future<void> _start() async {
    if (_preparing) return;
    final confirm = widget.confirm;
    if (confirm != null && !await confirm(context)) return;
    if (!mounted) return;
    final origin = await chooseCardSource(
      context,
      cameraKey: '${widget.keyPrefix}.camera',
      galleryKey: '${widget.keyPrefix}.gallery',
    );
    if (origin == null || !mounted) return;
    setState(() {
      _preparing = true;
      _prepareError = null;
    });
    try {
      final decoded = await pickCardPhoto(ref, origin);
      if (decoded == null || !mounted) return;
      setState(() => _preparing = false);
      final edited = await editCardPhoto(context, decoded);
      if (edited == null || !mounted) return;
      setState(() => _preparing = true);
      final jpeg = await prepareCardJpeg(edited);
      if (!mounted) return;
      setState(() => _preparing = false);
      unawaited(_controller.send(jpeg));
    } on Object catch (e, stack) {
      if (mounted) setState(() => _prepareError = cardPrepareErrorMessage(ref, e, origin: origin, stack: stack));
    } finally {
      if (mounted && _preparing) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final upload = ref.watch(cardUploadProvider);
    final uploading = upload.phase == CardUploadPhase.uploading;
    final failed = upload.phase == CardUploadPhase.failed;
    final prefix = widget.keyPrefix;
    final error = _prepareError ?? (failed ? cardUploadErrorMessage(upload.failure) : null);
    final Widget? progress;
    if (_preparing) {
      progress = _ProgressLine(
        qaKey: '$prefix.progress',
        label: t.auth.register.card_preparing,
      );
    } else if (uploading) {
      progress = _ProgressLine(
        qaKey: '$prefix.progress',
        label: t.auth.card.sending(percent: upload.percent),
        value: upload.progress,
      );
    } else if (upload.phase == CardUploadPhase.done) {
      progress = _DoneLine(qaKey: '$prefix.progress', label: t.auth.card.sent);
    } else {
      progress = null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?progress,
        if (error != null) ...[
          AuthErrorBox(message: error, qaKey: '$prefix.error'),
          if (_prepareError != null && _prepareError != t.auth.register.card_too_small)
            Align(
              alignment: Alignment.centerLeft,
              child: SbButton(
                label: t.settings.diagnostic_link,
                kind: SbButtonKind.text,
                onPressed: () => showDiagnosticSheet(context, ref),
                qaKey: '$prefix.diagnostic',
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (upload.canRetry && _prepareError == null) ...[
          SbButton(
            label: t.auth.card.retry,
            expanded: true,
            leading: const Icon(Icons.refresh_rounded),
            onPressed: _controller.retry,
            qaKey: '$prefix.retry',
          ),
          const SizedBox(height: 12),
        ],
        if (!uploading && !_preparing)
          SbButton(
            label: widget.label,
            expanded: true,
            kind: widget.filled && !failed
                ? SbButtonKind.filled
                : SbButtonKind.outline,
            onPressed: _start,
            qaKey: widget.buttonKey,
          )
      ],
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.qaKey, required this.label, this.value});

  final String qaKey;
  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Semantics(
      liveRegion: true,
      container: true,
      child: QaId(
        qaKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (value == null) ...[
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(child: Text(label, style: sb.text.bodySmall)),
              ],
            ),
            if (value != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: value,
                minHeight: 4,
                color: sb.colors.primary,
                backgroundColor: sb.colors.line,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DoneLine extends StatelessWidget {
  const _DoneLine({required this.qaKey, required this.label});

  final String qaKey;
  final String label;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Semantics(
      liveRegion: true,
      container: true,
      child: QaId(
        qaKey,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Icon(Icons.check_circle_rounded, size: 20, color: sb.colors.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: sb.text.bodySmall)),
            ],
          ),
        ),
      ),
    );
  }
}

class CardUploadStatusLine extends ConsumerWidget {
  const CardUploadStatusLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upload = ref.watch(cardUploadProvider);
    if (upload.phase == CardUploadPhase.idle) return const SizedBox.shrink();
    final r = t.auth.recovery_codes;
    final Widget body;
    switch (upload.phase) {
      case CardUploadPhase.uploading:
        body = _ProgressLine(
          qaKey: 'auth.recovery_codes.card_status',
          label: r.card_sending(percent: upload.percent),
          value: upload.progress,
        );
      case CardUploadPhase.done:
        body = _DoneLine(qaKey: 'auth.recovery_codes.card_status', label: r.card_sent);
      case CardUploadPhase.failed:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthErrorBox(
              message: '${r.card_failed}\n${cardUploadErrorMessage(upload.failure)}',
              qaKey: 'auth.recovery_codes.card_status',
            ),
            if (upload.canRetry) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: SbButton(
                  label: t.auth.card.retry,
                  kind: SbButtonKind.outline,
                  leading: const Icon(Icons.refresh_rounded),
                  onPressed: () => ref.read(cardUploadProvider.notifier).retry(),
                  qaKey: 'auth.recovery_codes.card_retry',
                ),
              ),
            ],
          ],
        );
      case CardUploadPhase.idle:
        body = const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: body,
    );
  }
}
