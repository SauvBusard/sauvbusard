import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/video_trim_screen.dart';

import '../../core/ui/ui_test_support.dart';
import 'ancillary_support.dart';

Widget Function() _screen({int durationMs = 45000}) =>
    () => VideoTrimScreen(
      args: VideoTrimArgs(path: 'harrier_clip_45s.mp4', durationMs: durationMs),
    );

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('starts at 0 and confirms the window start', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    expect(qa(CaptureKeys.trimScreen), findsOneWidget);
    expect(qa(CaptureKeys.trimStrip), findsOneWidget);
    expect(find.textContaining('0:30'), findsWidgets);
    await tester.tap(qa(CaptureKeys.trimConfirm));
    await settle(tester);
    expect(host.result, 0);
  });

  testWidgets('dragging the window moves the start within range', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    await tester.drag(qa(CaptureKeys.trimWindow), const Offset(150, 0));
    await tester.pump();
    await tester.tap(qa(CaptureKeys.trimConfirm));
    await settle(tester);
    final start = host.result! as int;
    expect(start, inInclusiveRange(1000, 15000));
  });

  testWidgets('dragging far right clamps to duration minus window', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    await tester.drag(qa(CaptureKeys.trimWindow), const Offset(2000, 0));
    await tester.pump();
    await tester.tap(qa(CaptureKeys.trimConfirm));
    await settle(tester);
    expect(host.result, 15000);
  });

  testWidgets('semantic increase moves by one second', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    final handle = tester.ensureSemantics();
    tester.semantics.increase(find.semantics.byLabel(RegExp('Passage conservé de 0:00')));
    await tester.pump();
    await tester.tap(qa(CaptureKeys.trimConfirm));
    await settle(tester);
    expect(host.result, 1000);
    handle.dispose();
  });

  testWidgets('cancel returns nothing', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    await tester.tap(qa(CaptureKeys.trimCancel));
    await settle(tester);
    expect(host.popped, isTrue);
    expect(host.result, isNull);
  });

  testWidgets('text scale 2.0 does not overflow', (tester) async {
    await pumpAncillary(tester, screen: _screen(), scale: 2);
    expect(tester.takeException(), isNull);
  });

  for (final mode in SbMode.values) {
    for (final scale in [1.0, if (mode == SbMode.light) 2.0]) {
      final name = 'trim_${mode.name}_x${scale.toStringAsFixed(0)}';
      testWidgets('golden $name', (tester) async {
        await pumpAncillary(tester, screen: _screen(), mode: mode, scale: scale);
        await tester.drag(qa(CaptureKeys.trimWindow), const Offset(60, 0));
        await tester.pump();
        await expectLater(
          find.byKey(const ValueKey('shot')),
          matchesGoldenFile('goldens/$name.png'),
        );
      }, skip: !Platform.isLinux);
    }
  }
}
