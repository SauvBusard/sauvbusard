import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'community_keys.dart';
import 'moderation.dart';

Future<bool> confirmAndBlock(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required String? pseudonym,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => SbConfirmDialog(
      title: t.moderation.block.title,
      message: t.moderation.block.body,
      confirmLabel: t.moderation.block.confirm,
      cancelLabel: t.moderation.block.cancel,
      destructive: true,
      confirmQaKey: CommunityKeys.blockConfirm,
      cancelQaKey: CommunityKeys.blockCancel,
    ),
  );
  if (confirmed != true) return false;
  final outcome = await ref.read(blocksProvider.notifier).block(userId, pseudonym);
  if (!context.mounted) return outcome != BlockOutcome.failed;
  if (outcome == BlockOutcome.failed) {
    SbToast.show(
      context,
      message: t.moderation.block.failed,
      qaKey: CommunityKeys.blockToast,
    );
    return false;
  }
  SbToast.show(
    context,
    message: t.moderation.block.done,
    qaKey: CommunityKeys.blockToast,
  );
  return true;
}
