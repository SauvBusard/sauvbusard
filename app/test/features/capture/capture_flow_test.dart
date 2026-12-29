import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';

Finder _qa(String key) => find.byKey(ValueKey<String>(key));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 892);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _Taps {
  _Taps(this.tester);

  final WidgetTester tester;
  int count = 0;

  Future<void> tap(String key) async {
    final finder = _qa(key);
    expect(finder, findsOneWidget, reason: key);
    final rect = tester.getRect(finder);
    expect(rect.top, greaterThanOrEqualTo(0), reason: '$key above the screen');
    expect(rect.bottom, lessThanOrEqualTo(892), reason: '$key below the fold');
    count++;
    await tester.tap(finder);
    await _settle(tester);
  }

  double get scrolled {
    final scrollables = find.descendant(
      of: _qa(CaptureKeys.screen),
      matching: find.byType(Scrollable),
    );
    return tester.state<ScrollableState>(scrollables.first).position.pixels;
  }
}

void main() {
  late AppDatabase db;

  setUpAll(loadBundledFonts);
  setUp(() => db = memoryDatabase());

  testWidgets('the most common capture takes four taps and no scrolling', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    final taps = _Taps(tester);

    await taps.tap(CaptureKeys.fab);
    expect(_qa(CaptureKeys.screen), findsOneWidget);
    expect(_qa(CaptureKeys.repeatLast), findsNothing);
    await taps.tap('${CaptureKeys.species}.option.pygargus');
    await taps.tap('${CaptureKeys.sex}.option.male');
    expect(taps.scrolled, 0);
    await taps.tap(CaptureKeys.save);

    expect(taps.count, 4);
    expect(_qa(CaptureKeys.saved), findsOneWidget);
    final rows = await tester.runAsync(() => db.observationsDao.live());
    expect(rows, hasLength(1));
    final row = rows!.single;
    expect(
      (row.species, row.sex, row.breedingIndex, row.count),
      ('pygargus', 'male', 1, 1),
    );
    expect(row.sensitive, isFalse);
    expect(_qa('map.marker.${row.id}'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('untouched values read as defaults until the first tap', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    Finder badge(String option, Key key) =>
        find.descendant(of: _qa(option), matching: find.byKey(key));
    expect(
      find.textContaining('(par défaut)', findRichText: true),
      findsAtLeastNWidgets(3),
    );
    expect(
      badge('${CaptureKeys.species}.option.unknown', sbDefaultBadgeKey),
      findsOneWidget,
    );
    expect(
      badge('${CaptureKeys.sex}.option.unknown', sbDefaultBadgeKey),
      findsOneWidget,
    );
    expect(
      badge('${CaptureKeys.tagStatus}.option.undefined', sbDefaultBadgeKey),
      findsOneWidget,
    );

    await tester.tap(_qa('${CaptureKeys.species}.option.unknown'));
    await _settle(tester);
    expect(
      badge('${CaptureKeys.species}.option.unknown', sbSelectedBadgeKey),
      findsOneWidget,
    );
    expect(
      badge('${CaptureKeys.species}.option.unknown', sbDefaultBadgeKey),
      findsNothing,
    );
    expect(
      badge('${CaptureKeys.sex}.option.unknown', sbDefaultBadgeKey),
      findsOneWidget,
    );

    await tester.tap(_qa(CaptureKeys.save));
    await _settle(tester);
    expect(_qa(CaptureKeys.saved), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('saving gives a medium haptic and a selection click per choice', (
    tester,
  ) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    final taps = _Taps(tester);

    await taps.tap(CaptureKeys.fab);
    await taps.tap('${CaptureKeys.species}.option.pygargus');
    await taps.tap('${CaptureKeys.sex}.option.male');
    expect(haptics, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
    ]);
    await taps.tap(CaptureKeys.save);

    expect(haptics.last, 'HapticFeedbackType.mediumImpact');
    await _dispose(tester);
  });

  testWidgets('every section fits at text scale 2.0 without overflow', (
    tester,
  ) async {
    await _phone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    await tester.ensureVisible(_qa(CaptureKeys.speciesMore));
    await tester.tap(_qa(CaptureKeys.speciesMore));
    await tester.ensureVisible(_qa(CaptureKeys.behaviour));
    await tester.tap(_qa(CaptureKeys.behaviour));
    await _settle(tester);
    await tester.tap(_qa('${CaptureKeys.behaviour}.option.5'));
    await _settle(tester);
    await tester.ensureVisible(_qa('${CaptureKeys.tagStatus}.option.read'));
    await tester.tap(_qa('${CaptureKeys.tagStatus}.option.read'));
    await _settle(tester);
    await tester.ensureVisible(_qa(CaptureKeys.photoAdd));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(_qa(CaptureKeys.save)).bottom,
      lessThanOrEqualTo(892),
    );
    await _dispose(tester);
  });

  testWidgets(
    'a different breeding index needs six taps, still without scrolling',
    (tester) async {
      await _phone(tester);
      await tester.pumpWidget(testApp(db));
      await _settle(tester);
      final taps = _Taps(tester);

      await taps.tap(CaptureKeys.fab);
      await taps.tap('${CaptureKeys.species}.option.pygargus');
      await taps.tap('${CaptureKeys.sex}.option.male');
      await taps.tap(CaptureKeys.behaviour);
      await taps.tap('${CaptureKeys.behaviour}.option.5');
      expect(_qa(CaptureKeys.behaviourSheet), findsNothing);
      expect(_qa(CaptureKeys.nestLikelyHint), findsOneWidget);
      expect(taps.scrolled, 0);
      await taps.tap(CaptureKeys.save);

      expect(taps.count, 6);
      final rows = await tester.runAsync(() => db.observationsDao.live());
      expect((rows!.single.breedingIndex, rows.single.sensitive), (5, true));
      await _dispose(tester);
    },
  );

  testWidgets('repeating the last observation takes three taps', (
    tester,
  ) async {
    await db.kvDao.setPref(prefLastSpecies, 'cyaneus');
    await db.kvDao.setPref(prefLastSex, 'female');
    await db.kvDao.setPref(prefLastBehaviour, '4');
    await _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    final taps = _Taps(tester);

    await taps.tap(CaptureKeys.fab);
    expect(
      find.textContaining(
        'Comme la dernière fois : Saint-Martin · Femelle · 4',
      ),
      findsOneWidget,
    );
    await taps.tap(CaptureKeys.repeatLast);
    expect(taps.scrolled, 0);
    await taps.tap(CaptureKeys.save);

    expect(taps.count, 3);
    final rows = await tester.runAsync(() => db.observationsDao.live());
    final row = rows!.single;
    expect(
      (row.species, row.sex, row.breedingIndex, row.tagStatus, row.count),
      ('cyaneus', 'female', 4, 'undefined', 1),
    );
    await _dispose(tester);
  });

  testWidgets('the form shows the local time and today as a relative day', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(
      testApp(
        db,
        overrides: [
          clockProvider.overrideWithValue(
            FixedClock(DateTime(2026, 6, 15, 10)),
          ),
        ],
      ),
    );
    await _settle(tester);
    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    final chip = find.descendant(
      of: _qa(CaptureKeys.datetime),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(chip.first).data, 'Auj. 10:00');
    await _dispose(tester);
  });

  testWidgets('every field of the form is saved and the toast confirms', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);

    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    expect(find.text('\u00B1\u00A08\u00A0m \u00B7 GPS'), findsOneWidget);
    expect(_qa(CaptureKeys.nestLikelyHint), findsNothing);
    expect(
      find.textContaining(
        'Vu en période de nidification · indice 1',
        findRichText: true,
      ),
      findsOneWidget,
    );

    expect(_qa('${CaptureKeys.species}.option.macrourus'), findsNothing);
    await tester.tap(_qa(CaptureKeys.speciesMore));
    await _settle(tester);
    await tester.tap(_qa('${CaptureKeys.species}.option.macrourus'));
    await _settle(tester);
    expect(
      find.textContaining('Busard pâle', findRichText: true),
      findsOneWidget,
    );

    await tester.ensureVisible(_qa(CaptureKeys.behaviour));
    await tester.tap(_qa(CaptureKeys.behaviour));
    await _settle(tester);
    await tester.tap(_qa('${CaptureKeys.behaviour}.option.5'));
    await _settle(tester);
    expect(_qa(CaptureKeys.nestLikelyHint), findsOneWidget);

    await tester.ensureVisible(_qa('${CaptureKeys.tagStatus}.option.read'));
    await tester.tap(_qa('${CaptureKeys.tagStatus}.option.read'));
    await _settle(tester);
    await tester.enterText(_qa(CaptureKeys.wingTagCode), 'r12');
    await tester.pump();
    expect(find.text('R12'), findsOneWidget);

    await tester.ensureVisible(_qa(CaptureKeys.countInc));
    await tester.tap(_qa(CaptureKeys.countInc));
    await tester.tap(_qa(CaptureKeys.countInc));
    await tester.pump();
    expect(
      find.descendant(of: _qa(CaptureKeys.count), matching: find.text('3')),
      findsOneWidget,
    );
    await tester.ensureVisible(_qa(CaptureKeys.melanistic));
    await tester.tap(_qa(CaptureKeys.melanistic));
    await tester.pump();

    await tester.tap(_qa(CaptureKeys.save));
    await _settle(tester);

    expect(_qa(CaptureKeys.saved), findsOneWidget);
    expect(_qa(CaptureKeys.savedView), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(_qa(CaptureKeys.saved), findsNothing);
    final rows = await tester.runAsync(() => db.observationsDao.live());
    final row = rows!.single;
    expect(
      (row.species, row.count, row.wingTagCode, row.melanistic),
      ('macrourus', 3, 'R12', true),
    );
    expect(_qa('map.marker.${row.id}'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets(
    'the behaviour sheet lists each meaning grouped and picks an index',
    (tester) async {
      await _phone(tester);
      await tester.pumpWidget(testApp(db));
      await _settle(tester);
      await tester.tap(_qa(CaptureKeys.fab));
      await _settle(tester);

      await tester.tap(_qa(CaptureKeys.behaviour));
      await _settle(tester);
      expect(_qa(CaptureKeys.behaviourSheet), findsOneWidget);
      expect(find.text('Comportement observé'), findsOneWidget);
      for (final hidden in [6, 7, 8]) {
        expect(_qa('${CaptureKeys.behaviour}.option.$hidden'), findsNothing);
      }
      await tester.ensureVisible(_qa('${CaptureKeys.behaviour}.option.4'));
      await tester.tap(_qa('${CaptureKeys.behaviour}.option.4'));
      await _settle(tester);

      expect(
        find.textContaining('Construction du nid · indice 4', findRichText: true),
        findsOneWidget,
      );
      expect(_qa(CaptureKeys.nestLikelyHint), findsOneWidget);
      await _dispose(tester);
    },
  );

  testWidgets(
    'the nest entry opens the nest form without losing the observation',
    (tester) async {
      await _phone(tester);
      await tester.pumpWidget(testApp(db));
      await _settle(tester);
      await tester.tap(_qa(CaptureKeys.fab));
      await _settle(tester);

      await tester.ensureVisible(_qa(CaptureKeys.createNest));
      expect(find.text('Vous avez trouvé un nid ?'), findsOneWidget);
      expect(
        tester
            .getSize(
              find.descendant(
                of: _qa(CaptureKeys.createNest),
                matching: find.text('Créer une fiche de nid'),
              ),
            )
            .height,
        lessThan(24),
      );
      await tester.tap(_qa(CaptureKeys.createNest));
      await _settle(tester);
      expect(_qa('nest_form.screen'), findsOneWidget);

      Navigator.of(tester.element(_qa('nest_form.screen'))).pop();
      await _settle(tester);
      expect(_qa(CaptureKeys.screen), findsOneWidget);
      expect(await tester.runAsync(() => db.observationsDao.live()), isEmpty);
      await _dispose(tester);
    },
  );

  testWidgets('without a position saving is disabled and the reason is shown', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(
      testApp(
        db,
        overrides: [
          locationServiceProvider.overrideWithValue(
            FakeLocationService(permission: LocationPermissionState.denied),
          ),
        ],
      ),
    );
    await _settle(tester);
    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    expect(_qa(CaptureKeys.gpsDenied), findsOneWidget);
    expect(find.text('Choisissez la position'), findsOneWidget);
    await tester.tap(_qa(CaptureKeys.save), warnIfMissed: false);
    await _settle(tester);
    expect(await tester.runAsync(() => db.observationsDao.live()), isEmpty);
    await _dispose(tester);
  });

  testWidgets('signed out users land on the login screen', (tester) async {
    await tester.pumpWidget(testApp(db, session: const SessionSignedOut()));
    await _settle(tester);

    expect(_qa('auth.login.screen'), findsOneWidget);
    await _dispose(tester);
  });
}
