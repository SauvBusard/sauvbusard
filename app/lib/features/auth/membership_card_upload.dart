import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/image_intake.dart';
import '../../core/device/photo_source.dart';
import '../../core/device/providers.dart';
import '../../i18n/strings.g.dart';

enum CardUploadPhase { idle, uploading, done, failed }

@immutable
class CardUploadState {
  const CardUploadState({
    this.phase = CardUploadPhase.idle,
    this.progress = 0,
    this.failure,
    this.jpeg,
  });

  final CardUploadPhase phase;
  final double progress;
  final Object? failure;
  final Uint8List? jpeg;

  int get percent => (progress * 100).floor().clamp(0, 100);
  bool get canRetry => phase == CardUploadPhase.failed && jpeg != null;
}

class CardUploadController extends Notifier<CardUploadState> {
  CancelToken? _token;

  @override
  CardUploadState build() {
    ref.watch(currentUserProvider.select((u) => u?.id));
    ref.onDispose(() {
      _token?.cancel();
      _token = null;
    });
    return const CardUploadState();
  }

  Future<void> send(Uint8List jpeg) async {
    if (state.phase == CardUploadPhase.uploading) return;
    final token = CancelToken();
    _token = token;
    state = CardUploadState(phase: CardUploadPhase.uploading, jpeg: jpeg);
    final session = ref.read(sessionProvider.notifier);
    try {
      final card = await ref.read(apiClientProvider).uploadMembershipCard(
        jpeg,
        cancelToken: token,
        onSendProgress: (sent, total) {
          if (total <= 0 || !ref.mounted || token.isCancelled) return;
          state = CardUploadState(
            phase: CardUploadPhase.uploading,
            progress: sent / total,
            jpeg: jpeg,
          );
        },
      );
      if (!ref.mounted || token.isCancelled) return;
      final user = ref.read(currentUserProvider);
      if (user != null) {
        session.updateUser(user.copyWith(membershipCard: card));
      }
      state = const CardUploadState(phase: CardUploadPhase.done);
      await session.refreshMe();
    } on Object catch (e) {
      if (!ref.mounted || token.isCancelled) return;
      state = CardUploadState(
        phase: CardUploadPhase.failed,
        failure: e,
        jpeg: jpeg,
      );
      if (e is ApiException && e.code == 'membership_card_not_expected') {
        await session.refreshMe();
      }
    }
  }

  Future<void> retry() async {
    final jpeg = state.jpeg;
    if (state.phase == CardUploadPhase.failed && jpeg != null) await send(jpeg);
  }

  void release() {
    if (!ref.mounted) return;
    final phase = state.phase;
    if (phase == CardUploadPhase.failed || phase == CardUploadPhase.done) {
      state = const CardUploadState();
    }
  }

  void reset() {
    _token?.cancel();
    _token = null;
    state = const CardUploadState();
  }
}

final cardUploadProvider =
    NotifierProvider<CardUploadController, CardUploadState>(
      CardUploadController.new,
    );

String cardUploadErrorMessage(Object? error) {
  final e = t.auth.card.errors;
  if (error is! ApiException) return e.generic;
  if (error.isNetwork) return e.network;
  switch (error.code) {
    case 'media_too_large':
    case 'payload_too_large':
      return e.too_large;
    case 'media_unsupported_format':
    case 'media_dimensions_exceeded':
    case 'media_orientation_not_applied':
    case 'validation':
      return e.refused;
    case 'membership_card_not_expected':
      return e.not_expected;
    case 'rate_limited':
      return e.rate_limited;
    case 'storage_full':
      return e.storage_full;
  }
  return (error.status ?? 0) >= 500 ? e.network : e.generic;
}

class TransientPhotoSource implements PhotoSource, LostPhotoRecovery {
  TransientPhotoSource({
    Future<XFile?> Function(PhotoOrigin origin)? pickFile,
    Future<Directory> Function()? temporaryDirectory,
    PhotoIntake? intake,
    ImagePicker? picker,
  }) : _pickFile = pickFile ?? ((origin) => _pickWithPicker(picker ?? ImagePicker(), origin)),
       _picker = picker,
       _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
       _intake = intake ?? PhotoIntake();

  final Future<XFile?> Function(PhotoOrigin origin) _pickFile;
  final Future<Directory> Function() _temporaryDirectory;
  final PhotoIntake _intake;
  final ImagePicker? _picker;

  static Future<XFile?> _pickWithPicker(ImagePicker picker, PhotoOrigin origin) =>
      picker.pickImage(
        source: origin == PhotoOrigin.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        requestFullMetadata: false,
      );

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) => pickAndNormalize(
    pickFile: _pickFile,
    intake: _intake,
    origin: origin,
    discard: _discard,
  );

  @override
  Future<PickedPhoto?> recoverLost() => recoverLostPhoto(
    picker: _picker ?? ImagePicker(),
    intake: _intake,
    discard: _discard,
  );

  Future<void> _discard(String path) async {
    if (kIsWeb) return;
    try {
      final temporary = (await _temporaryDirectory()).path;
      final file = File(path);
      if (path.startsWith('$temporary${Platform.pathSeparator}') &&
          await file.exists()) {
        await file.delete();
      }
    } on Object {
      return;
    }
  }
}

final cardPhotoSourceProvider = Provider<PhotoSource>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) {
    return ref.watch(photoSourceProvider);
  }
  return TransientPhotoSource(intake: ref.watch(photoIntakeProvider));
});
