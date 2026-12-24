import 'dart:io';

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sauvbusard/core/device/image_intake.dart';
import 'package:sauvbusard/core/device/photo_pipeline.dart';
import 'package:sauvbusard/features/auth/membership_card_encode.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/capture/photo_editor_screen.dart';

const _fixtureHost = String.fromEnvironment('FIXTURE_URL', defaultValue: 'http://10.0.2.2:8099');

typedef _Fixture = ({String name, int minApi});

const _fixtures = <_Fixture>[
  (name: 'photo.jpg', minApi: 0),
  (name: 'photo.png', minApi: 0),
  (name: 'photo.webp', minApi: 0),
  (name: 'photo.heic', minApi: 28),
  (name: 'photo.avif', minApi: 31),
  (name: 'big.jpg', minApi: 0),
  (name: 'cmyk.jpg', minApi: 0),
  (name: 'progressive.jpg', minApi: 0),
  (name: 'portrait.jpg', minApi: 0),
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

Future<void> _expectTypedRefusal(String name, List<String> failures, Future<Object?> Function() body) async {
  try {
    await body();
    _log('ok $name decoded although the platform is below the supported level');
  } on ImageIntakeException catch (e) {
    _log('ok $name refused as expected ${e.reason.name}');
    if (e.reason != ImageIntakeReason.unsupportedFormat) failures.add('$name ${e.reason.name}');
  } on Object catch (e, s) {
    _log('FAIL $name untyped ${e.runtimeType}: $e\n$s');
    failures.add('$name ${e.runtimeType}');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final failures = <String>[];
  try {
    final dir = await getTemporaryDirectory();
    final device = await const MethodChannelDeviceInfo().read();
    _log('device model=${device.model} os=${device.os} abis=${device.abis}');
    final api = int.tryParse(RegExp(r'API (\d+)').firstMatch(device.os)?.group(1) ?? '') ?? 0;
    if (api == 0) failures.add('deviceInfo');
    await _stage('ffi.encode', failures, () async {
      final bytes = Uint8List(64 * 64 * 4)..fillRange(0, 64 * 64 * 4, 127);
      final jpeg = await encodeJpeg(bytes, 64, 64);
      if (jpeg.length < 100) throw StateError('jpeg too short');
    });
    for (final fixture in _fixtures) {
      final name = fixture.name;
      final file = await _stage('$name.download', failures, () => _download(name, dir));
      if (file == null) continue;
      Future<PickedPhoto> intake() =>
          PhotoIntake().process(path: file.path, name: name, origin: PhotoOrigin.gallery);
      if (api < fixture.minApi) {
        await _expectTypedRefusal('$name.intake', failures, () async => decodePhoto((await intake()).bytes));
        continue;
      }
      final picked = await _stage('$name.intake', failures, intake);
      if (picked == null) continue;
      final decoded = await _stage('$name.decode', failures, () => decodePhoto(picked.bytes));
      if (decoded == null) continue;
      await _stage('$name.edit', failures, () async {
        final edited = await compute(
          applyPhotoEdits,
          PhotoEditJob(photo: decoded, turns: 1, crop: const [0.1, 0.1, 0.9, 0.9], brightness: 10),
        );
        if (edited.width <= 0) throw StateError('empty edit');
      });
      final encoded = await _stage('$name.encode', failures, () => encodePhoto(decoded));
      if (encoded != null) {
        _log(
          'size $name ${decoded.width}x${decoded.height} -> ${encoded.bytes.length} bytes decoder=${picked.decoder}',
        );
      }
      await _stage('$name.card', failures, () async {
        final jpeg = await encodeMembershipCard(decoded);
        if (jpeg.length < 100) throw StateError('card too short');
      });
      await _stage('$name.nest', failures, () async {
        final processed = await compressForUpload(picked.bytes);
        if (processed.bytes.length < 100) throw StateError('nest photo too short');
      });
    }
  } on Object catch (e, s) {
    _log('FAIL setup ${e.runtimeType}: $e\n$s');
    failures.add('setup');
  }
  _log(failures.isEmpty ? 'RESULT pass' : 'RESULT fail ${failures.join(',')}');
}
