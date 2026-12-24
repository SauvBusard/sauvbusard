import 'dart:io';
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sauvbusard/core/device/image_intake.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';

const _fixtureHost = String.fromEnvironment('FIXTURE_URL', defaultValue: 'http://10.0.2.2:8099');
const _fixtures = <String>['photo.jpg', 'photo.png', 'photo.webp', 'photo.heic', 'photo.avif', 'big.jpg', 'cmyk.jpg', 'progressive.jpg', 'portrait.jpg'];

Future<File> _download(String name, Directory dir) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(Uri.parse('$_fixtureHost/$name'));
    final response = await request.close();
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
    final file = File('${dir.path}/$name');
    final sink = file.openWrite();
    await response.pipe(sink);
    return file;
  } finally {
    client.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android device photo pipeline', (tester) async {
    final failures = <String>[];
    Future<T?> stage<T>(String name, Future<T> Function() body) async {
      final watch = Stopwatch()..start();
      try {
        final value = await body();
        // ignore: avoid_print
        print('PROBE ok $name ${watch.elapsedMilliseconds}ms');
        return value;
      } on Object catch (e, s) {
        // ignore: avoid_print
        print('PROBE FAIL $name ${e.runtimeType}: $e\n$s');
        failures.add('$name ${e.runtimeType}');
        return null;
      }
    }

    final dir = await getTemporaryDirectory();

    await stage('ffi.malloc', () async {
      final bytes = Uint8List(64 * 64 * 4)..fillRange(0, 64 * 64 * 4, 127);
      final jpeg = await encodeJpeg(bytes, 64, 64);
      expect(jpeg.length, greaterThan(100));
    });

    for (final name in _fixtures) {
      final file = await stage('$name.download', () => _download(name, dir));
      if (file == null) continue;
      final picked = await stage('$name.intake', () => PhotoIntake().process(
        path: file.path,
        name: name,
        origin: PhotoOrigin.gallery,
      ));
      if (picked == null) continue;
      final decoded = await stage('$name.decode', () => decodePhoto(picked.bytes));
      if (decoded == null) continue;
      final encoded = await stage('$name.encode', () => encodePhoto(decoded));
      if (encoded != null) {
        // ignore: avoid_print
        print('PROBE size $name ${decoded.width}x${decoded.height} -> ${encoded.bytes.length} bytes decoder=${picked.decoder}');
      }
    }

    expect(failures, isEmpty);
  });
}
