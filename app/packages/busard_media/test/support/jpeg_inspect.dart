import 'dart:math' as math;
import 'dart:typed_data';

class JpegSegment {
  const JpegSegment(this.marker, this.payload);

  final int marker;
  final Uint8List payload;
}

class JpegFrame {
  const JpegFrame({
    required this.marker,
    required this.precision,
    required this.width,
    required this.height,
    required this.sampling,
  });

  final int marker;
  final int precision;
  final int width;
  final int height;
  final List<int> sampling;
}

List<JpegSegment> jpegHeaderSegments(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) {
    throw const FormatException('SOI absent');
  }
  final segments = <JpegSegment>[];
  var i = 2;
  while (i + 4 <= bytes.length) {
    if (bytes[i] != 0xFF) {
      throw FormatException('marqueur attendu à $i');
    }
    final marker = bytes[i + 1];
    final length = (bytes[i + 2] << 8) | bytes[i + 3];
    segments.add(
      JpegSegment(marker, Uint8List.sublistView(bytes, i + 4, i + 2 + length)),
    );
    if (marker == 0xDA) {
      break;
    }
    i += 2 + length;
  }
  return segments;
}

JpegFrame jpegFrame(Uint8List bytes) {
  final sof = jpegHeaderSegments(bytes).firstWhere(
    (s) =>
        s.marker >= 0xC0 &&
        s.marker <= 0xCF &&
        s.marker != 0xC4 &&
        s.marker != 0xC8 &&
        s.marker != 0xCC,
  );
  final p = sof.payload;
  final components = p[5];
  return JpegFrame(
    marker: sof.marker,
    precision: p[0],
    height: (p[1] << 8) | p[2],
    width: (p[3] << 8) | p[4],
    sampling: [for (var c = 0; c < components; c++) p[6 + c * 3 + 1]],
  );
}

Uint8List syntheticPhoto(int width, int height, {int seed = 1}) {
  final random = math.Random(seed);
  final rgba = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      final sky = y < height * 0.45;
      final n = random.nextInt(24) - 12;
      final stripe = ((x ~/ 7 + y ~/ 11) % 2) * 18;
      final r = sky ? 110 + y * 60 ~/ height : 150 + stripe + n;
      final g = sky ? 160 + y * 40 ~/ height : 120 + stripe ~/ 2 + n;
      final b = sky ? 220 - y * 30 ~/ height : 40 + n ~/ 2;
      final dx = x - width * 0.62;
      final dy = y - height * 0.38;
      final bird =
          dx * dx / (width * width * 0.004) +
              dy * dy / (height * height * 0.002) <
          1;
      rgba[i] = (bird ? 90 : r).clamp(0, 255);
      rgba[i + 1] = (bird ? 85 : g).clamp(0, 255);
      rgba[i + 2] = (bird ? 80 : b).clamp(0, 255);
      rgba[i + 3] = 255;
    }
  }
  return rgba;
}
