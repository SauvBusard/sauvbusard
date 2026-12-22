import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'jpeg_encoder.dart';

const isJpegli = false;

Future<Uint8List> encode(
  Uint8List rgba,
  int width,
  int height,
  int quality,
  bool progressive,
) async {
  final canvas = web.HTMLCanvasElement()
    ..width = width
    ..height = height;
  final context = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
  if (context == null) {
    throw const JpegEncodeException(JpegEncodeError.encoderFailed, 'canvas');
  }
  final pixels = Uint8ClampedList.view(
    rgba.buffer,
    rgba.offsetInBytes,
    rgba.length,
  );
  context.putImageData(web.ImageData(pixels.toJS, width, height.toJS), 0, 0);
  final completer = Completer<web.Blob?>();
  canvas.toBlob(
    ((web.Blob? blob) => completer.complete(blob)).toJS,
    'image/jpeg',
    (quality / 100).toJS,
  );
  final blob = await completer.future;
  if (blob == null) {
    throw const JpegEncodeException(JpegEncodeError.encoderFailed, 'toBlob');
  }
  final buffer = await blob.arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}
