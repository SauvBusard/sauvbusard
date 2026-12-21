import 'package:material_ui/material_ui.dart' show ButtonStyleButton, Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';

import '../../support/test_app.dart';

Finder _qa(String key) => find.byKey(ValueKey<String>(key));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());

  testWidgets('capture form saves an observation that shows on the map and in the list',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testApp(db));
    await _settle(tester);

    expect(_qa('shell.nav.map'), findsOneWidget);
    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    expect(_qa(CaptureKeys.locationSummary), findsOneWidget);
    expect(find.text('48.68000, 5.89000 ± 8 m'), findsOneWidget);
    expect(find.text('Busard indéterminé'), findsOneWidget);
    expect(find.text('1 – Milieu favorable'), findsOneWidget);
    expect(_qa(CaptureKeys.sensitiveHint), findsNothing);

    await tester.tap(_qa(CaptureKeys.species));
    await _settle(tester);
    await tester.tap(_qa('${CaptureKeys.species}.option.pygargus'));
    await _settle(tester);
    expect(find.text('Busard cendré'), findsOneWidget);

    await tester.tap(_qa(CaptureKeys.behaviour));
    await _settle(tester);
    await tester.tap(_qa('${CaptureKeys.behaviour}.option.5'));
    await _settle(tester);
    expect(_qa(CaptureKeys.sensitiveHint), findsOneWidget);

    await tester.tap(_qa(CaptureKeys.tagStatus));
    await _settle(tester);
    await tester.tap(_qa('${CaptureKeys.tagStatus}.option.read'));
    await _settle(tester);
    expect(_qa(CaptureKeys.wingTagCode), findsOneWidget);
    await tester.enterText(_qa(CaptureKeys.wingTagCode), 'r12');
    await tester.pump();
    expect(find.text('R12'), findsOneWidget);

    await tester.tap(_qa(CaptureKeys.countInc));
    await tester.tap(_qa(CaptureKeys.countInc));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);

    await tester.dragUntilVisible(
      _qa(CaptureKeys.save),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await tester.tap(_qa(CaptureKeys.save));
    await _settle(tester);

    expect(_qa(CaptureKeys.saved), findsOneWidget);
    final rows = await tester.runAsync(() => db.observationsDao.live());
    expect(rows, hasLength(1));
    expect(rows!.single.species, 'pygargus');
    expect(rows.single.count, 3);
    expect(rows.single.wingTagCode, 'R12');
    expect(_qa('map.marker.${rows.single.id}'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_sync_outlined), findsOneWidget);
    expect(find.text('1'), findsWidgets);

    await tester.tap(_qa('shell.nav.mine'));
    await _settle(tester);
    expect(_qa('mine.item.${rows.single.id}'), findsOneWidget);
    expect(find.textContaining('Busard cendré'), findsOneWidget);
    await _dispose(tester);

  });

  testWidgets('invalid count disables saving and shows the validation message',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    await tester.tap(_qa(CaptureKeys.fab));
    await _settle(tester);

    await tester.enterText(_qa(CaptureKeys.count), '0');
    await tester.pump();

    expect(find.text('Au moins 1'), findsOneWidget);
    await tester.dragUntilVisible(
      _qa(CaptureKeys.save),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    final save = tester.widget<ButtonStyleButton>(
      find.descendant(
        of: _qa(CaptureKeys.save),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(save.onPressed, isNull);
    await _dispose(tester);

  });

  testWidgets('signed out users land on the login screen', (tester) async {
    await tester.pumpWidget(testApp(db, session: const SessionSignedOut()));
    await _settle(tester);

    expect(_qa('auth.login.screen'), findsOneWidget);
    await _dispose(tester);

  });
}
