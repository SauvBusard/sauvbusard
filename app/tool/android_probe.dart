import 'dart:io';
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sauvbusard/core/device/image_intake.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';

const _fixtureHost = String.fromEnvironment('FIXTURE_URL', defaultValue: 'http://10.0.2.2:8099');
const _fixtures = <String>[
  'photo.jpg',
  'photo.png',
  'photo.webp',
  'photo.heic',
  'photo.avif',
  'big.jpg',
  'cmyk.jpg',
  'progressive.jpg',
  'portrait.jpg',
];

void _log(String line) => debugPrint('PROBE $line');

Future<File> _download(String name, Directory dir) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse('$_fixtureHost/$name'));
    final response = await request.close();
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
    final file = File('${dir.path}/$name');
    await response.pipe(file.openWrite());
    return file;
  } finally {
    client.close();
  }
}

Future<T?> _stage<T>(String name, List<String> failures, Future<T> Function() body) async {
  final watch = Stopwatch()..start();
  try {
    final value = await body();
    _log('ok $name ${watch.elapsedMilliseconds}ms');
    return value;
  } on Object catch (e, s) {
    _log('FAIL $name ${e.runtimeType}: $e\n$s');
    failures.add('$name ${e.runtimeType}');
    return null;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final failures = <String>[];
  try {
    final dir = await getTemporaryDirectory();
    await _stage('ffi.encode', failures, () async {
      final bytes = Uint8List(64 * 64 * 4)..fillRange(0, 64 * 64 * 4, 127);
      final jpeg = await encodeJpeg(bytes, 64, 64);
      if (jpeg.length < 100) throw StateError('jpeg too short');
    });
    for (final name in _fixtures) {
      final file = await _stage('$name.download', failures, () => _download(name, dir));
      if (file == null) continue;
      final picked = await _stage(
        '$name.intake',
        failures,
        () => PhotoIntake().process(path: file.path, name: name, origin: PhotoOrigin.gallery),
      );
      if (picked == null) continue;
      final decoded = await _stage('$name.decode', failures, () => decodePhoto(picked.bytes));
      if (decoded == null) continue;
      final encoded = await _stage('$name.encode', failures, () => encodePhoto(decoded));
      if (encoded != null) {
        _log(
          'size $name ${decoded.width}x${decoded.height} -> ${encoded.bytes.length} bytes decoder=${picked.decoder}',
        );
      }
    }
  } on Object catch (e, s) {
    _log('FAIL setup ${e.runtimeType}: $e\n$s');
    failures.add('setup');
  }
  _log(failures.isEmpty ? 'RESULT pass' : 'RESULT fail ${failures.join(',')}');
}
