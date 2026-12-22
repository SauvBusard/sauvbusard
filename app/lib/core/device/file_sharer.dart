import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

abstract class FileSharer {
  Future<void> shareBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  });

  Future<void> purge();
}

const _exportsDir = 'sb_exports';

class SharePlusFileSharer implements FileSharer {
  const SharePlusFileSharer({Future<Directory> Function()? tempDir})
      : _tempDir = tempDir ?? getTemporaryDirectory;

  final Future<Directory> Function() _tempDir;

  Future<Directory> _dir() async => Directory('${(await _tempDir()).path}/$_exportsDir');

  @override
  Future<void> purge() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  @override
  Future<void> shareBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    await purge();
    final dir = await _dir();
    await dir.create(recursive: true);
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, name: filename, mimeType: mimeType)],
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

  @override
  Future<void> purge() async {
    shared.clear();
  }
}
