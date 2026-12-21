import 'dart:typed_data';

import 'package:go_router/go_router.dart';

import 'capture_screen.dart';
import 'location_picker_screen.dart';
import 'photo_editor_screen.dart';

List<RouteBase> captureRoutes() => [
      GoRoute(path: '/capture', builder: (_, _) => const CaptureScreen()),
      GoRoute(
        path: '/location-picker',
        builder: (_, state) =>
            LocationPickerScreen(args: state.extra as LocationPickerArgs?),
      ),
      GoRoute(
        path: '/photo-editor',
        builder: (_, state) =>
            PhotoEditorScreen(source: state.extra! as Uint8List),
      ),
    ];
