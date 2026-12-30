import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:image_picker/image_picker.dart' show XFile;

abstract class FileSaver {
  Future<bool> saveBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  });
}

class SystemFileSaver implements FileSaver {
  const SystemFileSaver();

  @override
  Future<bool> saveBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    if (kIsWeb) {
      await XFile.fromData(bytes, mimeType: mimeType, name: filename).saveTo(filename);
      return true;
    }
    final path = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(
        data: bytes,
        fileName: filename,
        mimeTypesFilter: [mimeType],
      ),
    );
    return path != null;
  }
}

class FakeFileSaver implements FileSaver {
  FakeFileSaver(this.artifactsDir);

  final String? artifactsDir;
  final List<String> saved = [];
  Uint8List? lastBytes;
  bool cancel = false;
  Object? failure;

  @override
  Future<bool> saveBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final error = failure;
    if (error != null) throw error;
    if (cancel) return false;
    saved.add(filename);
    lastBytes = bytes;
    final dir = artifactsDir;
    if (dir != null) {
      final target = Directory('$dir/files');
      await target.create(recursive: true);
      await File('${target.path}/$filename').writeAsBytes(bytes, flush: true);
    }
    return true;
  }
}
