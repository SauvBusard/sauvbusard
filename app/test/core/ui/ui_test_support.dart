import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/theme.dart';
import 'package:sauvbusard/core/ui/ui.dart';

const _fontFiles = {
  sbFontFamily: [
    'AtkinsonHyperlegibleNext-Regular.ttf',
    'AtkinsonHyperlegibleNext-Medium.ttf',
    'AtkinsonHyperlegibleNext-SemiBold.ttf',
    'AtkinsonHyperlegibleNext-Bold.ttf',
  ],
  sbMonoFamily: ['AtkinsonHyperlegibleMono-Medium.ttf'],
};

var _fontsLoaded = false;

Future<void> loadBundledFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  for (final entry in _fontFiles.entries) {
    final loader = FontLoader(entry.key);
    for (final file in entry.value) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
      await loader.load();
    }
  }
}

ThemeData themeFor(SbMode mode) => buildTheme(
      brightness: mode == SbMode.dark ? Brightness.dark : Brightness.light,
      sunMode: mode == SbMode.sun,
    );

Widget harness(
  Widget child, {
  SbMode mode = SbMode.light,
  double scale = 1,
  double width = 412,
  Key? boundaryKey,
  bool disableAnimations = false,
}) {
  final theme = themeFor(mode);
  final bg = SbTheme.of(mode).colors.background;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 900),
        textScaler: TextScaler.linear(scale),
        disableAnimations: disableAnimations,
      ),
      child: Scaffold(
        backgroundColor: bg,
        body: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: boundaryKey,
            child: Container(
              width: width,
              color: bg,
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> pumpHarness(
  WidgetTester tester,
  Widget child, {
  SbMode mode = SbMode.light,
  double scale = 1,
  Key? boundaryKey,
  bool disableAnimations = false,
}) async {
  tester.view.physicalSize = const Size(412, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    harness(
      child,
      mode: mode,
      scale: scale,
      boundaryKey: boundaryKey,
      disableAnimations: disableAnimations,
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

SbTheme sbOf(SbMode mode) => SbTheme.of(mode);
