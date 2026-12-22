import 'package:go_router/go_router.dart';

import '../../core/ui/offline_strip.dart';
import 'capture_screen.dart';
import 'location_picker_screen.dart';
import 'media/capture_media.dart';
import 'photo_editor_screen.dart';
import 'video_trim_screen.dart';

List<RouteBase> captureRoutes() => [
  GoRoute(
    path: '/capture',
    builder: (_, state) => OfflineStrip(
      child: CaptureScreen(
        repeatLast: state.uri.queryParameters['repeat'] == '1',
      ),
    ),
  ),
  GoRoute(
    path: '/location-picker',
    builder: (_, state) => OfflineStrip(
      child: LocationPickerScreen(args: state.extra as LocationPickerArgs?),
    ),
  ),
  GoRoute(
    path: '/photo-editor',
    builder: (_, state) => PhotoEditorScreen(source: state.extra! as DecodedPhoto),
  ),
  GoRoute(
    path: '/video-trim',
    builder: (_, state) =>
        VideoTrimScreen(args: state.extra! as VideoTrimArgs),
  ),
];
