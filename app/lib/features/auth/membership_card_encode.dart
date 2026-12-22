import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';

import '../capture/media/capture_media.dart';

Future<Uint8List> encodeMembershipCard(DecodedPhoto photo) async {
  if (Size2(photo.width, photo.height).shortSide < mediaSpec.photoMinShortSide) {
    throw const PhotoTooSmallException();
  }
  final full = await resizePhoto(photo, mediaSpec.photoMaxLongSide);
  return encodeJpegWithin(
    full.rgba,
    full.width,
    full.height,
    maxBytes: mediaSpec.photoMaxBytes,
  );
}
