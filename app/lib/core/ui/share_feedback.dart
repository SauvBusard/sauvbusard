import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../device/providers.dart';
import '../qa/qa_id.dart';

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
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: QaId('share.done', child: Text(t.common.share_done(name: filename))),
    ),
  );
}
