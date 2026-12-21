import 'dart:io';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

abstract class FileSharer {
  Future<void> shareBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  });
}

class SharePlusFileSharer implements FileSharer {
  const SharePlusFileSharer();

  @override
  Future<void> shareBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: filename, mimeType: mimeType)],
        fileNameOverrides: [filename],
      ),
    );
  }
}

class FakeFileSharer implements FileSharer {
  FakeFileSharer(this.artifactsDir);

  final String? artifactsDir;
  final List<String> shared = [];

  @override
  Future<void> shareBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    shared.add(filename);
    final dir = artifactsDir;
    if (dir == null) return;
    final target = Directory('$dir/files');
    await target.create(recursive: true);
    await File('${target.path}/$filename').writeAsBytes(bytes, flush: true);
  }
}
