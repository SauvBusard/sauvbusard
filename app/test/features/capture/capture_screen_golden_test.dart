import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/connectivity_service.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_controller.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/capture_screen.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';

class _NeverLocation extends FakeLocationService {
  @override
  Future<GeoFix?> current() => Completer<GeoFix?>().future;
}

Uint8List _jpeg(int seed) {
  final image = img.Image(width: 96, height: 96);
  for (final p in image) {
    p
      ..r = 90 + seed * 40 + (p.x ~/ 12) * 4
      ..g = 130 + (p.y ~/ 12) * 6
      ..b = 190 - seed * 30;
  }
  return img.encodeJpg(image, quality: 80);
}

Future<void> _settle(WidgetTester tester, {int rounds = 12}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _golden(
  WidgetTester tester,
  AppDatabase db,
  String name, {
  SbMode mode = SbMode.light,
  double scale = 1,
  List<Override> overrides = const [],
  Future<void> Function(ProviderContainer container)? setup,
  bool scrollToEnd = false,
  bool sheet = false,
}) async {
  await loadBundledFonts();
  LocaleSettings.setLocale(AppLocale.fr);
  tester.view.physicalSize = const Size(412, 892);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    TranslationProvider(
      child: ProviderScope(
        overrides: [
          ...testOverrides(db),
          clockProvider.overrideWithValue(
            FixedClock(DateTime(2026, 6, 15, 10)),
          ),
          ...overrides,
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(412, 892),
            textScaler: TextScaler.linear(scale),
          ),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: themeFor(mode),
            home: RepaintBoundary(key: key, child: const CaptureScreen()),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  if (setup != null) {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CaptureScreen)),
    );
    await tester.runAsync(() => setup(container));
    await _settle(tester);
  }
  if (scrollToEnd) {
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (sheet) {
    await tester.tap(find.byKey(const ValueKey<String>(CaptureKeys.behaviour)));
    await _settle(tester);
  }
  expect(tester.takeException(), isNull);
  await expectLater(
    sheet ? find.byType(MaterialApp) : find.byKey(key),
    matchesGoldenFile('goldens/capture_$name.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());

  final skip = !Platform.isLinux;

  CaptureFormController controllerOf(ProviderContainer c) =>
      c.read(captureFormProvider(null).notifier);

  for (final mode in SbMode.values) {
    testWidgets('golden behaviour sheet ${mode.name}', (tester) async {
      await _golden(
        tester,
        db,
        'behaviour_sheet_${mode.name}',
        mode: mode,
        sheet: true,
      );
    }, skip: skip);
    for (final scale in [1.0, 2.0]) {
      final suffix = '${mode.name}_x${scale.toStringAsFixed(0)}';
      testWidgets('golden default $suffix', (tester) async {
        await _golden(tester, db, 'default_$suffix', mode: mode, scale: scale);
      }, skip: skip);
    }
    testWidgets('golden complete ${mode.name}', (tester) async {
      await _golden(
        tester,
        db,
        'complete_${mode.name}',
        mode: mode,
        setup: (c) async {
          final controller = controllerOf(c)
            ..setSpecies('pygargus')
            ..setSex('male')
            ..setBreeding(5)
            ..setTagStatus('read')
            ..setWingTag('R12')
            ..setRing('FRP-0001')
            ..setCountText('3')
            ..setNotes('Chasse au-dessus du colza')
            ..setMelanistic(true);
          await controller.addPhoto(
            EncodedPhoto(
              bytes: _jpeg(1),
              thumb: _jpeg(1),
              width: 96,
              height: 96,
            ),
          );
          await controller.addPhoto(
            EncodedPhoto(
              bytes: _jpeg(2),
              thumb: _jpeg(2),
              width: 96,
              height: 96,
            ),
          );
        },
      );
    }, skip: skip);
    testWidgets('golden details ${mode.name}', (tester) async {
      await _golden(
        tester,
        db,
        'details_${mode.name}',
        mode: mode,
        scrollToEnd: true,
        setup: (c) async {
          final controller = controllerOf(c)
            ..setTagStatus('read')
            ..setWingTag('R12')
            ..setRing('FRP-0001')
            ..setCountText('3')
            ..setNotes('Chasse au-dessus du colza');
          await controller.addPhoto(
            EncodedPhoto(
              bytes: _jpeg(1),
              thumb: _jpeg(1),
              width: 96,
              height: 96,
            ),
          );
          await controller.addPhoto(
            EncodedPhoto(
              bytes: _jpeg(2),
              thumb: _jpeg(2),
              width: 96,
              height: 96,
            ),
          );
        },
      );
    }, skip: skip);
  }

  testWidgets('golden details x2', (tester) async {
    await _golden(tester, db, 'details_light_x2', scale: 2, scrollToEnd: true);
  }, skip: skip);

  testWidgets('golden repeat last', (tester) async {
    await db.kvDao.setPref(prefLastSpecies, 'cyaneus');
    await db.kvDao.setPref(prefLastSex, 'female');
    await db.kvDao.setPref(prefLastBehaviour, '4');
    await _golden(tester, db, 'repeat_last_light');
  }, skip: skip);

  testWidgets('golden locating', (tester) async {
    await _golden(
      tester,
      db,
      'locating_light',
      overrides: [locationServiceProvider.overrideWithValue(_NeverLocation())],
    );
  }, skip: skip);

  testWidgets('golden gps denied', (tester) async {
    await _golden(
      tester,
      db,
      'gps_denied_light',
      overrides: [
        locationServiceProvider.overrideWithValue(
          FakeLocationService(permission: LocationPermissionState.denied),
        ),
      ],
    );
  }, skip: skip);

  testWidgets('golden low accuracy', (tester) async {
    await _golden(
      tester,
      db,
      'low_accuracy_light',
      overrides: [
        locationServiceProvider.overrideWithValue(
          FakeLocationService(
            position: const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 120),
          ),
        ),
      ],
    );
  }, skip: skip);

  testWidgets('golden offline', (tester) async {
    await _golden(
      tester,
      db,
      'offline_light',
      overrides: [
        connectivityProvider.overrideWithValue(FakeConnectivity(online: false)),
      ],
    );
  }, skip: skip);

  testWidgets('golden invalid date', (tester) async {
    await _golden(
      tester,
      db,
      'invalid_light',
      setup: (c) async =>
          controllerOf(c).setObservedAt(DateTime(2026, 7, 1, 10)),
    );
  }, skip: skip);
}
