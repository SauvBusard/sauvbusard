import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'jpeg_encoder.dart';
import 'jpegli_ffi.dart';

const isJpegli = true;

Future<Uint8List> encode(
  Uint8List rgba,
  int width,
  int height,
  int quality,
  bool progressive,
) => Isolate.run(() => encodeSync(rgba, width, height, quality, progressive));

Uint8List encodeSync(
  Uint8List rgba,
  int width,
  int height,
  int quality,
  bool progressive,
) {
  final input = busardJpegliMalloc(rgba.length);
  final out = busardJpegliMalloc(16);
  if (input == nullptr || out == nullptr) {
    busardJpegliFree(input);
    busardJpegliFree(out);
    throw const JpegEncodeException(JpegEncodeError.encoderFailed, 'malloc');
  }
  final outData = out.cast<Pointer<Uint8>>();
  final outSize = (out + 8).cast<Uint64>();
  try {
    input.asTypedList(rgba.length).setAll(0, rgba);
    final rc = busardJpegliEncode(
      input,
      width,
      height,
      quality,
      progressive ? 1 : 0,
      outData,
      outSize,
    );
    if (rc != 0) {
      throw JpegEncodeException(JpegEncodeError.encoderFailed, 'code $rc');
    }
    final data = outData.value;
    try {
      return Uint8List.fromList(data.asTypedList(outSize.value));
    } finally {
      busardJpegliFree(data);
    }
  } finally {
    busardJpegliFree(input);
    busardJpegliFree(out);
  }
}
