import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../device/providers.dart';
import 'sb_overlays.dart';

Future<void> shareFile(
  BuildContext context,
  WidgetRef ref, {
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async {
  await ref.read(fileSharerProvider).shareBytes(
        filename: filename,
        bytes: bytes,
        mimeType: mimeType,
      );
  if (!context.mounted) return;
  SbToast.show(
    context,
    message: t.common.share_done(name: filename),
    qaKey: 'share.done',
  );
}
