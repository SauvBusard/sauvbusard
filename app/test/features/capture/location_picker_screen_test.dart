import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/location_picker_screen.dart';

import '../../core/ui/ui_test_support.dart';
import 'ancillary_support.dart';

Widget0 _screen(LatLng? initial) =>
    () => LocationPickerScreen(args: LocationPickerArgs(initial: initial));

typedef Widget0 = Widget Function();

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('shows coordinates and returns the centre on confirm', (tester) async {
    final host = await pumpAncillary(
      tester,
      screen: _screen(const LatLng(48.68, 5.89)),
    );
    expect(qa(CaptureKeys.pickerScreen), findsOneWidget);
    expect(qa(CaptureKeys.pickerMap), findsOneWidget);
    expect(qa(CaptureKeys.pickerRecenter), findsOneWidget);
    expect(find.text('48.68000, 5.89000'), findsOneWidget);
    expect(tester.getSize(qa(CaptureKeys.pickerRecenter)).shortestSide, 56);
    await tester.tap(qa(CaptureKeys.pickerConfirm));
    await settle(tester);
    expect(host.popped, isTrue);
    final point = host.result! as LatLng;
    expect(point.latitude, closeTo(48.68, 0.01));
    expect(point.longitude, closeTo(5.89, 0.01));
  });

  testWidgets('close returns nothing', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen(null));
    await tester.tap(qa(CaptureKeys.pickerCancel));
    await settle(tester);
    expect(host.popped, isTrue);
    expect(host.result, isNull);
  });

  testWidgets('text scale 2.0 does not overflow', (tester) async {
    await pumpAncillary(tester, screen: _screen(null), scale: 2);
    expect(tester.takeException(), isNull);
  });

  for (final mode in SbMode.values) {
    testWidgets('golden picker ${mode.name}', (tester) async {
      await pumpAncillary(
        tester,
        screen: _screen(const LatLng(48.68, 5.89)),
        mode: mode,
      );
      await expectLater(
        find.byKey(const ValueKey('shot')),
        matchesGoldenFile('goldens/picker_${mode.name}_x1.png'),
      );
    }, skip: !Platform.isLinux);
  }
}
