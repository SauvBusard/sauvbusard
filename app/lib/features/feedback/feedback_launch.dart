import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/db/app_prefs.dart';
import '../../core/ui/privacy_capture.dart';
import '../capture/media/capture_media.dart';
import 'sanitize.dart';

final feedbackBoundaryKey = GlobalKey(debugLabel: 'feedback_boundary');

class FeedbackLaunch {
  const FeedbackLaunch({this.screenshot, this.route = ''});

  final DecodedPhoto? screenshot;
  final String route;
}

class FeedbackLaunchNotifier extends Notifier<FeedbackLaunch> {
  @override
  FeedbackLaunch build() => const FeedbackLaunch();

  void set(FeedbackLaunch value) => state = value;
}

final feedbackLaunchProvider =
    NotifierProvider<FeedbackLaunchNotifier, FeedbackLaunch>(FeedbackLaunchNotifier.new);

typedef FeedbackPhotoEncoder = Future<Uint8List> Function(DecodedPhoto photo);

Future<Uint8List> encodeFeedbackPhoto(DecodedPhoto photo) async {
  final full = await resizePhoto(photo, mediaSpec.photoMaxLongSide);
  return encodeJpegWithin(
    full.rgba,
    full.width,
    full.height,
    maxBytes: mediaSpec.photoMaxBytes,
  );
}

final feedbackPhotoEncoderProvider = Provider<FeedbackPhotoEncoder>(
  (ref) => encodeFeedbackPhoto,
);

bool _rebuildBoundary() {
  final root = feedbackBoundaryKey.currentContext;
  if (root is! Element) return false;
  rebuildAllElements(root);
  return true;
}

Future<DecodedPhoto?> captureScreen() async {
  PrivacyCapture.active = true;
  try {
    if (!_rebuildBoundary()) return null;
    await WidgetsBinding.instance.endOfFrame;
    return await _captureBoundary();
  } finally {
    PrivacyCapture.active = false;
    _rebuildBoundary();
  }
}

Future<DecodedPhoto?> _captureBoundary() async {
  final boundary = feedbackBoundaryKey.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary || !boundary.hasSize) return null;
  final size = boundary.size;
  final long = math.max(size.width, size.height);
  if (long <= 0) return null;
  final view = ui.PlatformDispatcher.instance.implicitView;
  final ratio = math.min(view?.devicePixelRatio ?? 1.0, mediaSpec.photoMaxLongSide / long);
  final image = await boundary.toImage(pixelRatio: ratio);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final photo = DecodedPhoto(
    rgba: data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
  );
  image.dispose();
  return photo;
}

Future<void> openFeedback(BuildContext context, WidgetRef ref) async {
  var route = '';
  try {
    route = ref.read(routerProvider).routerDelegate.currentConfiguration.fullPath;
  } on Object {
    route = '';
  }
  DecodedPhoto? shot;
  try {
    shot = await captureScreen();
  } on Object {
    shot = null;
  }
  ref.read(feedbackLaunchProvider.notifier).set(FeedbackLaunch(screenshot: shot, route: route));
  if (context.mounted) await context.push('/settings/feedback');
}

bool feedbackEnabled(Map<String, dynamic>? reference) =>
    reference?['feedback_enabled'] == true;

const _maxContextChars = 120;

String _deviceClass(Size logical) {
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows)) {
    return 'desktop';
  }
  return logical.shortestSide >= 600 ? 'tablet' : 'phone';
}

Map<String, String> buildFeedbackContext({
  required Size logicalSize,
  required double pixelRatio,
  required String locale,
  required AppPrefsState prefs,
  required bool online,
  required String route,
  Iterable<String> names = const [],
}) {
  final raw = <String, String>{
    'app_version': const String.fromEnvironment('FLUTTER_BUILD_NAME', defaultValue: 'dev'),
    'build': const String.fromEnvironment('FLUTTER_BUILD_NUMBER', defaultValue: '0'),
    'platform': kIsWeb ? 'web' : Platform.operatingSystem,
    'os_version': kIsWeb ? 'web' : Platform.operatingSystemVersion,
    'device_class': _deviceClass(logicalSize),
    'screen':
        '${logicalSize.width.round()}x${logicalSize.height.round()} dpr ${pixelRatio.toStringAsFixed(1)}',
    'locale': locale,
    'theme': prefs.themeMode,
    'sun_mode': prefs.sunMode ? 'on' : 'off',
    'network': online ? 'online' : 'offline',
    'route': route,
  };
  return {
    for (final e in raw.entries)
      e.key: String.fromCharCodes(
        sanitizeLine(e.value, names: names).runes.take(_maxContextChars),
      ),
  };
}
