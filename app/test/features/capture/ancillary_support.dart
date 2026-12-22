import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sauvbusard/app/app_config.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';

DecodedPhoto samplePhoto({int width = 300, int height = 200}) {
  final rgba = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      final sky = y < height * 0.45;
      rgba[i] = sky ? 120 + y : 140 + (x ~/ 12 % 2) * 30;
      rgba[i + 1] = sky ? 170 + y ~/ 2 : 120 + (y ~/ 12 % 2) * 20;
      rgba[i + 2] = sky ? 220 : 70;
      rgba[i + 3] = 255;
    }
  }
  return DecodedPhoto(rgba: rgba, width: width, height: height);
}

class ScreenHost {
  ScreenHost(this.tester);

  final WidgetTester tester;
  Object? result;
  bool popped = false;
  late GoRouter router;
}

Future<void> settle(WidgetTester tester, {int rounds = 12}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<ScreenHost> pumpAncillary(
  WidgetTester tester, {
  required Widget Function() screen,
  SbMode mode = SbMode.light,
  double scale = 1,
  Size size = const Size(412, 892),
}) async {
  LocaleSettings.setLocale(AppLocale.fr);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final host = ScreenHost(tester);
  host.router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () async {
                host.result = await context.push('/screen');
                host.popped = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
      GoRoute(path: '/screen', builder: (_, _) => screen()),
    ],
  );
  await tester.pumpWidget(
    TranslationProvider(
      child: ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(const AppConfig(fakeDevice: true)),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: themeFor(mode),
          routerConfig: host.router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: RepaintBoundary(key: const ValueKey('shot'), child: child!),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pump(const Duration(milliseconds: 400));
  await settle(tester);
  return host;
}

Finder qa(String key) => find.byKey(ValueKey<String>(key));
