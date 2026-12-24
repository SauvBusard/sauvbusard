import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/device/image_intake.dart';
import '../../../core/device/providers.dart';
import 'fake_video_platform.dart';

const maxPhotosPerObservation = 6;
const maxVideosPerObservation = 1;
const mediaSpec = MediaSpec();

class DecodedPhoto {
  const DecodedPhoto({
    required this.rgba,
    required this.width,
    required this.height,
  });

  final Uint8List rgba;
  final int width;
  final int height;
}

class EncodedPhoto {
  const EncodedPhoto({
    required this.bytes,
    required this.thumb,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final Uint8List thumb;
  final int width;
  final int height;
}

class PhotoTooSmallException implements Exception {
  const PhotoTooSmallException();
}

Future<ui.Image> _toImage(DecodedPhoto photo) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    photo.rgba,
    photo.width,
    photo.height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

Future<DecodedPhoto> _fromImage(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final photo = DecodedPhoto(
    rgba: data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
  );
  image.dispose();
  return photo;
}

Future<DecodedPhoto> resizePhoto(DecodedPhoto photo, int maxLongSide) async {
  final size = fitLongSide(photo.width, photo.height, maxLongSide);
  if (size.width == photo.width && size.height == photo.height) return photo;
  final source = await _toImage(photo);
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    source,
    ui.Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, size.width.toDouble(), size.height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final scaled = await picture.toImage(size.width, size.height);
  picture.dispose();
  source.dispose();
  return _fromImage(scaled);
}

const dartDecodePixelCap = 24000000;

void flattenAlphaOnWhite(Uint8List rgba) {
  var opaque = true;
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 255) {
      opaque = false;
      break;
    }
  }
  if (opaque) return;
  for (var i = 0; i < rgba.length; i += 4) {
    final a = rgba[i + 3];
    if (a == 255) continue;
    for (var c = 0; c < 3; c++) {
      rgba[i + c] = (rgba[i + c] * a + 255 * (255 - a) + 127) ~/ 255;
    }
    rgba[i + 3] = 255;
  }
}

Future<DecodedPhoto> _decodeWithEngine(Uint8List bytes, int maxLongSide) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final long = math.max(descriptor.width, descriptor.height);
      final scale = long > maxLongSide ? maxLongSide / long : 1.0;
      final codec = await descriptor.instantiateCodec(
        targetWidth: descriptor.width >= descriptor.height && scale < 1
            ? maxLongSide
            : null,
        targetHeight: descriptor.height > descriptor.width && scale < 1
            ? maxLongSide
            : null,
      );
      try {
        final frame = await codec.getNextFrame();
        return await _fromImage(frame.image);
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

typedef DartDecodeResult = ({Uint8List? rgba, int width, int height, String? error, bool tooLarge});

DartDecodeResult decodePhotoWithDart(({Uint8List bytes, int maxLongSide}) args) {
  DartDecodeResult failure(String error, {bool tooLarge = false}) =>
      (rgba: null, width: 0, height: 0, error: error, tooLarge: tooLarge);
  try {
    final decoder = img.findDecoderForData(args.bytes);
    if (decoder == null) return failure('format inconnu');
    final info = decoder.startDecode(args.bytes);
    if (info != null && info.width * info.height > dartDecodePixelCap) {
      return failure('${info.width}x${info.height}', tooLarge: true);
    }
    final decoded = decoder.decode(args.bytes);
    if (decoded == null) return failure('décodage impossible');
    var image = img.bakeOrientation(decoded);
    if (math.max(image.width, image.height) > args.maxLongSide) {
      image = image.width >= image.height
          ? img.copyResize(image, width: args.maxLongSide)
          : img.copyResize(image, height: args.maxLongSide);
    }
    final rgba = image
        .convert(format: img.Format.uint8, numChannels: 4)
        .getBytes(order: img.ChannelOrder.rgba);
    flattenAlphaOnWhite(rgba);
    return (rgba: rgba, width: image.width, height: image.height, error: null, tooLarge: false);
  } on Object catch (e) {
    return failure('${e.runtimeType}');
  }
}

Future<DecodedPhoto> decodePhoto(
  Uint8List bytes, {
  int maxLongSide = 2048,
}) async {
  final format = sniffImageFormat(bytes);
  if (bytes.isEmpty) {
    throw const ImageIntakeException(ImageIntakeReason.empty, detail: 'size=0');
  }
  if (format == 'pdf' || format == 'text') {
    throw ImageIntakeException(ImageIntakeReason.notAnImage, format: format);
  }
  Object? engineError;
  try {
    final photo = await _decodeWithEngine(bytes, maxLongSide);
    flattenAlphaOnWhite(photo.rgba);
    return await resizePhoto(photo, maxLongSide);
  } on Object catch (e) {
    engineError = e;
  }
  final dart = await compute(decodePhotoWithDart, (bytes: bytes, maxLongSide: maxLongSide));
  final rgba = dart.rgba;
  if (rgba != null) {
    return DecodedPhoto(rgba: rgba, width: dart.width, height: dart.height);
  }
  final detail = scrubDiagnostic('moteur ${engineError.runtimeType}; dart ${dart.error}');
  if (dart.tooLarge) {
    throw ImageIntakeException(ImageIntakeReason.tooLarge, format: format, detail: detail);
  }
  throw ImageIntakeException(
    format == 'heic' || format == 'avif'
        ? ImageIntakeReason.unsupportedFormat
        : ImageIntakeReason.unreadable,
    format: format,
    detail: detail,
  );
}

Future<EncodedPhoto> encodePhoto(DecodedPhoto photo) async {
  final size = Size2(photo.width, photo.height);
  if (size.shortSide < mediaSpec.photoMinShortSide) {
    throw const PhotoTooSmallException();
  }
  final full = await resizePhoto(photo, mediaSpec.photoMaxLongSide);
  final small = await resizePhoto(full, mediaSpec.thumbMaxLongSide);
  final bytes = await encodeJpegWithin(
    full.rgba,
    full.width,
    full.height,
    maxBytes: mediaSpec.photoMaxBytes,
  );
  final thumb = await encodeJpegWithin(
    small.rgba,
    small.width,
    small.height,
    maxBytes: mediaSpec.thumbMaxBytes,
    quality: MediaSpec.thumbQuality,
  );
  return EncodedPhoto(
    bytes: bytes,
    thumb: thumb,
    width: full.width,
    height: full.height,
  );
}

enum VideoOrigin { camera, gallery }

class PickedVideo {
  const PickedVideo({required this.path, required this.name});

  final String path;
  final String name;
}

abstract class CaptureVideoSource {
  Future<PickedVideo?> pick(VideoOrigin origin);
}

class ImagePickerVideoSource implements CaptureVideoSource {
  ImagePickerVideoSource([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedVideo?> pick(VideoOrigin origin) async {
    final file = await _picker.pickVideo(
      source: origin == VideoOrigin.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxDuration: origin == VideoOrigin.camera
          ? Duration(milliseconds: mediaSpec.videoMaxDurationMs)
          : null,
    );
    if (file == null) return null;
    return PickedVideo(path: file.path, name: file.name);
  }
}

class FakeCaptureVideoSource implements CaptureVideoSource {
  FakeCaptureVideoSource({AssetBundle? bundle, this.directory})
    : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  Directory? directory;
  VideoOrigin? lastOrigin;
  int pickCount = 0;
  bool cancelNext = false;

  @override
  Future<PickedVideo?> pick(VideoOrigin origin) async {
    lastOrigin = origin;
    pickCount++;
    if (cancelNext) {
      cancelNext = false;
      return null;
    }
    final name = origin == VideoOrigin.camera
        ? 'harrier_clip.mp4'
        : 'harrier_clip_45s.mp4';
    directory ??= await Directory.systemTemp.createTemp('sb_pick');
    final file = File('${directory!.path}/$name');
    Uint8List bytes;
    try {
      bytes = (await _bundle.load('assets/qa/$name')).buffer.asUint8List();
    } catch (_) {
      bytes = Uint8List.fromList(List<int>.filled(4096, 7));
    }
    await file.writeAsBytes(bytes);
    return PickedVideo(path: file.path, name: name);
  }
}

final captureVideoSourceProvider = Provider<CaptureVideoSource>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return FakeCaptureVideoSource();
  return ImagePickerVideoSource();
});

final captureVideoPipelineProvider = Provider<VideoPipeline>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) {
    return VideoPipeline(platform: FakeVideoPlatform());
  }
  return VideoPipeline();
});

final captureVideoDirectoryProvider = Provider<Future<Directory>>((ref) async {
  final Directory base;
  if (ref.watch(appConfigProvider).fakeDevice) {
    base = await Directory.systemTemp.createTemp('sb_support');
  } else {
    base = await getApplicationSupportDirectory();
  }
  return Directory('${base.path}/videos').create(recursive: true);
});
