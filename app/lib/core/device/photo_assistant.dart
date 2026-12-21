import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class PhotoAssessment {
  const PhotoAssessment({required this.blurScore, required this.blurry});

  final double blurScore;
  final bool blurry;
}

abstract class PhotoAssistant {
  Future<PhotoAssessment> assess(Uint8List imageBytes);
}

double laplacianVariance(Uint8List imageBytes) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) return double.infinity;
  final small = decoded.width >= decoded.height
      ? (decoded.width > 512 ? img.copyResize(decoded, width: 512) : decoded)
      : (decoded.height > 512 ? img.copyResize(decoded, height: 512) : decoded);
  final gray = img.grayscale(small);
  final w = gray.width;
  final h = gray.height;
  if (w < 3 || h < 3) return 0;
  double sum = 0;
  double sumSq = 0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final c = gray.getPixel(x, y).r.toDouble();
      final lap = gray.getPixel(x - 1, y).r +
          gray.getPixel(x + 1, y).r +
          gray.getPixel(x, y - 1).r +
          gray.getPixel(x, y + 1).r -
          4 * c;
      sum += lap;
      sumSq += lap * lap;
      n++;
    }
  }
  final mean = sum / n;
  return math.max(0, sumSq / n - mean * mean);
}

class RuleBasedAssistant implements PhotoAssistant {
  const RuleBasedAssistant({this.blurThreshold = 60});

  final double blurThreshold;

  @override
  Future<PhotoAssessment> assess(Uint8List imageBytes) async {
    final score = await compute(laplacianVariance, imageBytes);
    return PhotoAssessment(blurScore: score, blurry: score < blurThreshold);
  }
}
