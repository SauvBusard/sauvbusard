import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/location_picker_screen.dart';
import 'package:sauvbusard/features/feedback/feedback_launch.dart';

import '../../core/ui/ui_test_support.dart';
import '../capture/ancillary_support.dart';

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('la capture masque la carte et les coordonnées puis rétablit l\'écran', (tester) async {
    await pumpAncillary(
      tester,
      screen: () => RepaintBoundary(
        key: feedbackBoundaryKey,
        child: const LocationPickerScreen(
          args: LocationPickerArgs(initial: LatLng(48.68, 5.89)),
        ),
      ),
    );
    expect(find.text('48.68000, 5.89000'), findsOneWidget);
    expect(find.text('carte masquée'), findsNothing);

    final capture = captureScreen();
    await tester.pump();
    expect(PrivacyCapture.active, isTrue);
    expect(find.text('carte masquée'), findsOneWidget);
    expect(find.text('48.68000, 5.89000'), findsNothing);
    final map = tester.getRect(qa(CaptureKeys.pickerMap));
    final mask = tester.getRect(find.byType(PrivacyMask).first);
    expect(mask.contains(map.topLeft) && mask.contains(map.bottomRight - const Offset(1, 1)), isTrue);
    if (Platform.isLinux) {
      await expectLater(
        find.byKey(feedbackBoundaryKey),
        matchesGoldenFile('goldens/feedback_masked_capture_x1.png'),
      );
    }

    final photo = await tester.runAsync(() => capture);
    expect(photo, isNotNull);
    await tester.pump();
    expect(PrivacyCapture.active, isFalse);
    expect(find.text('carte masquée'), findsNothing);
    expect(find.text('48.68000, 5.89000'), findsOneWidget);
  });
}
