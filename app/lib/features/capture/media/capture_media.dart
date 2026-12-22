import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:busard_media/busard_media.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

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

Future<DecodedPhoto> decodePhoto(
  Uint8List bytes, {
  int maxLongSide = 2048,
}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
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
  final frame = await codec.getNextFrame();
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return resizePhoto(await _fromImage(frame.image), maxLongSide);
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
