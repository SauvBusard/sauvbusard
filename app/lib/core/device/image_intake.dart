import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../db/daos.dart';
import '../diagnostics/diagnostic_journal.dart';
import '../diagnostics/scrub.dart';

export '../diagnostics/scrub.dart' show scrubDiagnostic;

enum PhotoOrigin { camera, gallery }

enum ImageIntakeReason {
  empty,
  notAnImage,
  unsupportedFormat,
  tooLarge,
  unreadable,
  notDownloaded,
  cameraDenied,
  noCamera,
  pickerFailed,
}

class ImageIntakeException implements Exception {
  const ImageIntakeException(
    this.reason, {
    this.detail,
    this.format,
    this.origin,
  });

  final ImageIntakeReason reason;
  final String? detail;
  final String? format;
  final PhotoOrigin? origin;

  ImageIntakeException withOrigin(PhotoOrigin? value) => origin != null || value == null
      ? this
      : ImageIntakeException(reason, detail: detail, format: format, origin: value);

  String get summary {
    final parts = <String>[
      if (origin != null) origin!.name,
      reason.name,
      if (format != null) 'fmt=$format',
      if (detail != null && detail!.isNotEmpty) detail!,
    ];
    return parts.join(' ');
  }

  @override
  String toString() => 'ImageIntakeException($summary)';
}

const _textBytes = 64;

String sniffImageFormat(Uint8List b) {
  if (b.isEmpty) return 'empty';
  bool starts(List<int> magic, [int at = 0]) {
    if (b.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (b[at + i] != magic[i]) return false;
    }
    return true;
  }

  String ascii(int at, int n) =>
      b.length < at + n ? '' : String.fromCharCodes(b.sublist(at, at + n));

  if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpeg';
  if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (starts(const [0x47, 0x49, 0x46, 0x38])) return 'gif';
  if (starts(const [0x52, 0x49, 0x46, 0x46]) && ascii(8, 4) == 'WEBP') return 'webp';
  if (starts(const [0x42, 0x4D])) return 'bmp';
  if (starts(const [0x49, 0x49, 0x2A, 0x00]) || starts(const [0x4D, 0x4D, 0x00, 0x2A])) {
    return 'tiff';
  }
  if (starts(const [0x25, 0x50, 0x44, 0x46])) return 'pdf';
  if (ascii(4, 4) == 'ftyp') {
    final brand = ascii(8, 4);
    if (const {'avif', 'avis'}.contains(brand)) return 'avif';
    if (const {'heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1', 'msf1'}.contains(brand)) {
      return 'heic';
    }
    return 'ftyp-$brand'.trim();
  }
  final sample = b.length > _textBytes ? b.sublist(0, _textBytes) : b;
  if (sample.every((c) => c == 9 || c == 10 || c == 13 || (c >= 32 && c < 127))) return 'text';
  return 'unknown';
}

ImageIntakeReason reasonForNative(ImageNormalizeError code) => switch (code) {
  ImageNormalizeError.empty => ImageIntakeReason.empty,
  ImageNormalizeError.unsupportedFormat => ImageIntakeReason.unsupportedFormat,
  ImageNormalizeError.tooLarge => ImageIntakeReason.tooLarge,
  ImageNormalizeError.unreadable ||
  ImageNormalizeError.unavailable => ImageIntakeReason.unreadable,
};

ImageIntakeException intakeFromPickerError(Object error, PhotoOrigin origin) {
  if (error is ImageIntakeException) return error.withOrigin(origin);
  if (error is PlatformException) {
    final reason = switch (error.code) {
      'camera_access_denied' => ImageIntakeReason.cameraDenied,
      'no_available_camera' => ImageIntakeReason.noCamera,
      'missing_valid_image_uri' ||
      'no_valid_image_uri' ||
      'invalid_image' => ImageIntakeReason.notDownloaded,
      _ => ImageIntakeReason.pickerFailed,
    };
    return ImageIntakeException(
      reason,
      detail: 'picker:${error.code}',
      origin: origin,
    );
  }
  if (error is FileSystemException) {
    return ImageIntakeException(
      ImageIntakeReason.notDownloaded,
      detail: 'fs:${error.osError?.errorCode ?? 0}',
      origin: origin,
    );
  }
  return ImageIntakeException(
    ImageIntakeReason.pickerFailed,
    detail: scrubDiagnostic('${error.runtimeType}: $error'),
    origin: origin,
  );
}

class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.name, this.decoder = 'raw'});

  final Uint8List bytes;
  final String name;
  final String decoder;
}

typedef DiagnosticSink = void Function(String entry);

class PhotoIntake {
  PhotoIntake({
    this.normalizer = const MethodChannelImageNormalizer(),
    this.maxLongSide = 2048,
    this.maxRawBytes = 32 * 1024 * 1024,
    this.retryDelays = const [
      Duration(milliseconds: 300),
      Duration(milliseconds: 900),
      Duration(milliseconds: 2000),
    ],
    this.onDiagnostic,
    this.onTrace,
    this.wait = Future.delayed,
  });

  final ImageNormalizer normalizer;
  final int maxLongSide;
  final int maxRawBytes;
  final List<Duration> retryDelays;
  final DiagnosticSink? onDiagnostic;
  final DiagnosticSink? onTrace;
  final Future<void> Function(Duration delay) wait;

  static const _rasterFormats = {'jpeg', 'png', 'webp', 'gif', 'bmp', 'tiff'};

  Future<PickedPhoto> process({
    required String path,
    required String name,
    required PhotoOrigin origin,
  }) async {
    try {
      return await _process(path, name);
    } on ImageIntakeException catch (e) {
      throw e.withOrigin(origin);
    }
  }

  Future<int> _settledLength(File file) async {
    var length = 0;
    for (var attempt = 0; ; attempt++) {
      try {
        length = await file.exists() ? await file.length() : 0;
      } on FileSystemException {
        length = 0;
      }
      if (length > 0 || attempt >= retryDelays.length) return length;
      await wait(retryDelays[attempt]);
    }
  }

  Future<Uint8List> _head(File file) async {
    final reader = await file.open();
    try {
      return await reader.read(32);
    } finally {
      await reader.close();
    }
  }

  Future<PickedPhoto> _processWeb(String path, String name) async {
    final bytes = await XFile(path).readAsBytes();
    if (bytes.isEmpty) {
      throw const ImageIntakeException(ImageIntakeReason.empty, detail: 'size=0');
    }
    final format = sniffImageFormat(bytes);
    if (format == 'pdf' || format == 'text') {
      throw ImageIntakeException(ImageIntakeReason.notAnImage, format: format, detail: 'size=${bytes.length}');
    }
    if (bytes.length > maxRawBytes) {
      throw ImageIntakeException(ImageIntakeReason.tooLarge, format: format, detail: 'size=${bytes.length}');
    }
    return PickedPhoto(bytes: bytes, name: name);
  }

  Future<PickedPhoto> _process(String path, String name) async {
    if (kIsWeb) return _processWeb(path, name);
    final file = File(path);
    final length = await _settledLength(file);
    if (length == 0) {
      throw const ImageIntakeException(ImageIntakeReason.empty, detail: 'size=0');
    }
    final format = sniffImageFormat(await _head(file));
    if (format == 'pdf' || format == 'text') {
      throw ImageIntakeException(ImageIntakeReason.notAnImage, format: format, detail: 'size=$length');
    }
    ImageNormalizeException? nativeError;
    try {
      final image = await normalizer.normalize(path, maxLongSide: maxLongSide);
      onTrace?.call(
        'intake ok fmt=$format size=$length ${image.sourceWidth}x${image.sourceHeight} -> ${image.width}x${image.height} out=${image.bytes.length} decoder=${image.decoder}',
      );
      return PickedPhoto(bytes: image.bytes, name: name, decoder: image.decoder);
    } on ImageNormalizeException catch (e) {
      nativeError = e;
    }
    if (nativeError.code == ImageNormalizeError.empty) {
      throw ImageIntakeException(ImageIntakeReason.empty, format: format, detail: nativeError.detail);
    }
    final native = nativeError.code != ImageNormalizeError.unavailable;
    if (native) {
      onDiagnostic?.call(
        scrubDiagnostic('natif ${nativeError.code.name} fmt=$format size=$length ${nativeError.detail ?? ''}'.trim()),
      );
    }
    final fallbackAllowed = !native || _rasterFormats.contains(format);
    if (!fallbackAllowed || length > maxRawBytes) {
      throw ImageIntakeException(
        length > maxRawBytes ? ImageIntakeReason.tooLarge : _nativeReason(nativeError, format),
        format: format,
        detail: scrubDiagnostic('natif ${nativeError.code.name} size=$length ${nativeError.detail ?? ''}'.trim()),
      );
    }
    return PickedPhoto(bytes: await file.readAsBytes(), name: name);
  }

  ImageIntakeReason _nativeReason(ImageNormalizeException e, String format) {
    final reason = reasonForNative(e.code);
    if (reason == ImageIntakeReason.unreadable && (format == 'heic' || format == 'avif')) {
      return ImageIntakeReason.unsupportedFormat;
    }
    return reason;
  }
}

class ImageDiagnostics {
  ImageDiagnostics(this._kv, {DateTime Function()? now, this._journal}) : _now = now ?? DateTime.now;

  static const prefKey = 'diag_images';
  static const maxEntries = 8;

  final KvDao _kv;
  final DateTime Function() _now;
  final DiagnosticJournal? _journal;

  Future<List<String>> recent() async {
    final raw = await _kv.pref(prefKey);
    if (raw == null) return const [];
    try {
      return [for (final e in jsonDecode(raw) as List<dynamic>) '$e'];
    } on FormatException {
      return const [];
    }
  }

  Future<void> record(String entry) async {
    final stamp = _now().toUtc().toIso8601String().substring(0, 16);
    final list = [...await recent(), '$stamp ${scrubDiagnostic(entry)}'];
    final kept = list.length > maxEntries ? list.sublist(list.length - maxEntries) : list;
    await _kv.setPref(prefKey, jsonEncode(kept));
    await _journal?.record('image', entry);
  }

  Future<void> recordFailure(ImageIntakeException e) => record(e.summary);
}

ImageIntakeException intakeFromAny(Object error, {PhotoOrigin? origin}) {
  if (error is ImageIntakeException) return error.withOrigin(origin);
  if (error is PlatformException || error is FileSystemException) {
    return intakeFromPickerError(error, origin ?? PhotoOrigin.gallery);
  }
  if (error is OutOfMemoryError) {
    return ImageIntakeException(ImageIntakeReason.tooLarge, detail: 'oom', origin: origin);
  }
  return ImageIntakeException(
    ImageIntakeReason.unreadable,
    detail: scrubDiagnostic('${error.runtimeType}: $error'),
    origin: origin,
  );
}
