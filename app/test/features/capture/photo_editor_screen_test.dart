import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/capture/photo_editor_screen.dart';

import '../../core/ui/ui_test_support.dart';
import 'ancillary_support.dart';

Widget Function() _screen() =>
    () => PhotoEditorScreen(source: samplePhoto());

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('rotation applies to pixels on validation', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    expect(qa(CaptureKeys.editorPreview), findsOneWidget);
    await tester.tap(qa(CaptureKeys.editorRotate));
    await tester.pump();
    await tester.tap(qa(CaptureKeys.editorDoneBar));
    await settle(tester);
    expect(host.popped, isTrue);
    final photo = host.result! as DecodedPhoto;
    expect((photo.width, photo.height), (200, 300));
  });

  testWidgets('untouched photo is returned as is', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    await tester.tap(qa(CaptureKeys.editorDone));
    await settle(tester);
    final photo = host.result! as DecodedPhoto;
    expect((photo.width, photo.height), (300, 200));
  });

  testWidgets('crop shrinks the image and can be cancelled', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    await tester.tap(qa(CaptureKeys.editorCrop));
    await settle(tester);
    expect(qa(CaptureKeys.editorCropCancel), findsOneWidget);
    await tester.tap(qa(CaptureKeys.editorCropCancel));
    await tester.pump();
    expect(qa(CaptureKeys.editorCropCancel), findsNothing);
    await tester.tap(qa(CaptureKeys.editorCrop));
    await settle(tester);
    await tester.tap(qa(CaptureKeys.editorCrop));
    await settle(tester);
    await tester.tap(qa(CaptureKeys.editorDoneBar));
    await settle(tester);
    final photo = host.result! as DecodedPhoto;
    expect(photo.width * photo.height, lessThan(300 * 200));
  });

  testWidgets('brightness slider appears with its tool and brightens', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    expect(qa(CaptureKeys.editorBrightness), findsNothing);
    await tester.tap(qa(CaptureKeys.editorBrightnessTool));
    await tester.pump();
    final slider = qa(CaptureKeys.editorBrightness);
    expect(slider, findsOneWidget);
    await tester.drag(slider, Offset(0.3 * tester.getSize(slider).width, 0));
    await tester.pump();
    expect(find.text('0 %'), findsNothing);
    final before = samplePhoto();
    await tester.tap(qa(CaptureKeys.editorDoneBar));
    await settle(tester);
    final after = host.result! as DecodedPhoto;
    var sumBefore = 0;
    var sumAfter = 0;
    for (var i = 0; i < before.rgba.length; i += 4) {
      sumBefore += before.rgba[i + 1];
      sumAfter += after.rgba[i + 1];
    }
    expect(sumAfter, greaterThan(sumBefore));
  });

  testWidgets('cancel returns nothing', (tester) async {
    final host = await pumpAncillary(tester, screen: _screen());
    await tester.tap(qa(CaptureKeys.editorCancel));
    await settle(tester);
    expect(host.popped, isTrue);
    expect(host.result, isNull);
  });

  testWidgets('text scale 2.0 does not overflow', (tester) async {
    await pumpAncillary(tester, screen: _screen(), scale: 2);
    await tester.tap(qa(CaptureKeys.editorBrightnessTool));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final mode in SbMode.values) {
    for (final scale in [1.0, if (mode == SbMode.light) 2.0]) {
      final name = 'editor_${mode.name}_x${scale.toStringAsFixed(0)}';
      testWidgets('golden $name', (tester) async {
        await pumpAncillary(tester, screen: _screen(), mode: mode, scale: scale);
        await tester.tap(qa(CaptureKeys.editorBrightnessTool));
        await tester.pump();
        await expectLater(
          find.byKey(const ValueKey('shot')),
          matchesGoldenFile('goldens/$name.png'),
        );
      }, skip: !Platform.isLinux);
    }
  }

  testWidgets('golden editor crop', (tester) async {
    await pumpAncillary(tester, screen: _screen());
    await tester.tap(qa(CaptureKeys.editorCrop));
    await settle(tester);
    await expectLater(
      find.byKey(const ValueKey('shot')),
      matchesGoldenFile('goldens/editor_crop_light_x1.png'),
    );
  }, skip: !Platform.isLinux);
}
