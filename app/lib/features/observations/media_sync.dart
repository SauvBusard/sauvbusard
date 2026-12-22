import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/sync/video_messages.dart';
import '../../core/sync/video_progress.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';

class VideoSyncLine extends ConsumerWidget {
  const VideoSyncLine({
    super.key,
    required this.videoId,
    required this.sent,
    this.syncError,
    this.onRemove,
    this.qaKey,
    this.removeQaKey,
    this.removeSemanticLabel,
  });

  final String videoId;
  final bool sent;
  final String? syncError;
  final VoidCallback? onRemove;
  final String? qaKey;
  final String? removeQaKey;
  final String? removeSemanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final progress = ref.watch(
      videoUploadProgressProvider.select((m) => m[videoId]),
    );
    final error = syncError;
    final Widget body;
    if (error != null) {
      body = Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: c.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              videoRefusalMessage(error),
              style: sb.text.bodySmall.copyWith(color: c.danger),
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 8),
            SbButton(
              label: t.common.remove,
              kind: SbButtonKind.dangerOutline,
              semanticLabel: removeSemanticLabel,
              qaKey: removeQaKey,
              onPressed: onRemove,
            ),
          ],
        ],
      );
    } else if (progress != null) {
      final percent = (progress.fraction * 100).round();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.sync.video_progress(percent: percent),
            style: sb.text.bodySmall.copyWith(color: c.inkMuted),
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: progress.fraction.clamp(0.0, 1.0),
            minHeight: 4,
            semanticsLabel: t.sync.video_progress(percent: percent),
          ),
        ],
      );
    } else if (!sent) {
      body = Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: c.inkMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t.sync.video_waiting,
              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
            ),
          ),
        ],
      );
    } else {
      return const SizedBox.shrink();
    }
    final keyed = qaKey == null ? body : QaId(qaKey!, child: body);
    return Padding(padding: const EdgeInsets.only(top: 4), child: keyed);
  }
}

class PhotoWaitingPill extends StatelessWidget {
  const PhotoWaitingPill({super.key, this.qaKey});

  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    return SbStatusPill(
      qaKey: qaKey,
      icon: Icons.cloud_off_rounded,
      tone: SbTone.neutral,
      label: t.sync.photo_waiting,
    );
  }
}
