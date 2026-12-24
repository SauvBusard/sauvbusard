import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../../core/device/image_intake.dart';
import '../../core/device/photo_failure.dart';
import '../capture/media/capture_media.dart';
import '../capture/media/image_intake_text.dart';
import 'membership_card_encode.dart';
import 'membership_card_upload.dart';

Future<PhotoOrigin?> chooseCardSource(
  BuildContext context, {
  required String cameraKey,
  required String galleryKey,
  String? title,
}) {
  return showSbSheet<PhotoOrigin>(
    context: context,
    title: title ?? t.auth.card.sheet_title,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        sbQa(
          cameraKey,
          SbListRow(
            title: t.auth.card.camera,
            leading: const Icon(Icons.photo_camera_outlined),
            onTap: () => Navigator.of(sheet).pop(PhotoOrigin.camera),
          ),
        ),
        sbQa(
          galleryKey,
          SbListRow(
            title: t.auth.card.gallery,
            leading: const Icon(Icons.photo_library_outlined),
            onTap: () => Navigator.of(sheet).pop(PhotoOrigin.gallery),
          ),
        ),
      ],
    ),
  );
}

Future<DecodedPhoto?> pickCardPhoto(WidgetRef ref, PhotoOrigin origin) async {
  final picked = await photoStage(
    PhotoStage.pick,
    () => ref.read(cardPhotoSourceProvider).pick(origin),
  );
  if (picked == null) return null;
  return photoStage(PhotoStage.decode, () => decodePhoto(picked.bytes));
}

Future<Uint8List> prepareCardJpeg(DecodedPhoto photo) =>
    photoStage(PhotoStage.encode, () => encodeMembershipCard(photo));

Future<DecodedPhoto?> editCardPhoto(BuildContext context, DecodedPhoto photo) =>
    context.push<DecodedPhoto>('/photo-editor', extra: photo);

String cardPrepareErrorMessage(
  WidgetRef ref,
  Object error, {
  PhotoOrigin? origin,
  StackTrace? stack,
}) {
  final cause = error is PhotoStageError ? error.cause : error;
  if (cause is PhotoTooSmallException) return t.auth.register.card_too_small;
  final failure = recordImageFailure(ref, error, origin: origin, stack: stack);
  return photoFailureText(failure);
}

String cardReasonLabel(String? reason) => switch (reason) {
  'unreadable' => t.auth.card.reasons.unreadable,
  'invalid' => t.auth.card.reasons.invalid,
  'expired' => t.auth.card.reasons.expired,
  _ => t.auth.card.reasons.invalid,
};
