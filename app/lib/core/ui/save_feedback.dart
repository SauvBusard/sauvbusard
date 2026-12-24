import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/strings.g.dart';
import '../device/file_saver.dart';
import '../device/providers.dart';
import 'sb_overlays.dart';

Future<bool> saveFile(
  BuildContext context,
  WidgetRef ref, {
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) => saveFileWith(
  context,
  ref.read(fileSaverProvider),
  filename: filename,
  bytes: bytes,
  mimeType: mimeType,
);

Future<bool> saveFileWith(
  BuildContext context,
  FileSaver saver, {
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async {
  try {
    final saved = await saver.saveBytes(
      filename: filename,
      bytes: bytes,
      mimeType: mimeType,
    );
    if (!saved || !context.mounted) return saved;
    SbToast.show(
      context,
      message: t.common.save_done(name: filename),
      qaKey: 'file.saved',
    );
    return true;
  } on Object {
    if (!context.mounted) return false;
    SbToast.show(
      context,
      message: t.common.save_failed,
      actionLabel: t.common.retry,
      qaKey: 'file.save_failed',
      actionQaKey: 'file.save_failed.retry',
      onAction: () => saveFileWith(
        context,
        saver,
        filename: filename,
        bytes: bytes,
        mimeType: mimeType,
      ),
    );
    return false;
  }
}
