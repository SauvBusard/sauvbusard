import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/file_saver.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';
import 'package:sauvbusard/features/auth/recovery_codes_view.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/feature_app.dart';
import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';

void main() {
  late AppDatabase db;
  String? clipboard;

  setUp(() {
    db = memoryDatabase();
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
            return null;
          }
          if (call.method == 'Clipboard.getData') return {'text': clipboard};
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    return db.close();
  });

  FeatureApp pendingApp() => FeatureApp(
    db,
    routes({'GET /me': (_) => ok(userJson(status: 'pending'))}),
    session: SessionSignedIn(userFrom(status: 'pending')),
  );

  Future<FeatureApp> openCodes(WidgetTester tester) async {
    await bigSurface(tester);
    final a = pendingApp();
    await a.open(tester, '/pending');
    a.container(tester).read(pendingRecoveryCodesProvider.notifier).show(codes10);
    await settle(tester);
    return a;
  }

  testWidgets('router forces the codes screen until they are confirmed', (tester) async {
    final a = await openCodes(tester);
    expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
    expect(qa(AuthKeys.recoveryCodesList), findsOneWidget);
    for (final code in codes10) {
      expect(find.text(code), findsOneWidget);
    }
    expect(enabled(AuthKeys.recoveryCodesContinue), isFalse);
    await press(tester, AuthKeys.recoveryCodesContinue);
    expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
    await press(tester, AuthKeys.recoveryCodesConfirm);
    expect(enabled(AuthKeys.recoveryCodesContinue), isTrue);
    await press(tester, AuthKeys.recoveryCodesContinue);
    expect(a.container(tester).read(pendingRecoveryCodesProvider), isNull);
    expect(qa(AuthKeys.recoveryCodesScreen), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('copy puts the codes on the clipboard and clears it after a minute', (tester) async {
    await openCodes(tester);
    await press(tester, AuthKeys.recoveryCodesCopy);
    expect(clipboard, codes10.join('\n'));
    expect(find.textContaining('vidé dans 1 minute'), findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(clipboard, '');
    await disposeApp(tester);
  });

  testWidgets('the clipboard is left alone when it holds something else', (tester) async {
    await openCodes(tester);
    await press(tester, AuthKeys.recoveryCodesCopy);
    clipboard = 'autre chose';
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(clipboard, 'autre chose');
    await disposeApp(tester);
  });

  testWidgets('leaving the screen cancels the clipboard timer', (tester) async {
    final a = await openCodes(tester);
    await press(tester, AuthKeys.recoveryCodesCopy);
    await tester.pump(const Duration(seconds: 5));
    await press(tester, AuthKeys.recoveryCodesConfirm);
    await press(tester, AuthKeys.recoveryCodesContinue);
    expect(a.container(tester).read(pendingRecoveryCodesProvider), isNull);
    await tester.pump(const Duration(seconds: 61));
    expect(clipboard, codes10.join('\n'));
    await disposeApp(tester);
  });

  testWidgets('share saves a text file with the codes', (tester) async {
    final a = await openCodes(tester);
    await press(tester, AuthKeys.recoveryCodesShare);
    final sharer = a.container(tester).read(fileSaverProvider) as FakeFileSaver;
    expect(sharer.saved, ['sauvbusard-codes-de-secours.txt']);
    await disposeApp(tester);
  });

  testWidgets('share cancelled shows nothing, failure offers a retry', (tester) async {
    final a = await openCodes(tester);
    final saver = a.container(tester).read(fileSaverProvider) as FakeFileSaver;
    saver.cancel = true;
    await press(tester, AuthKeys.recoveryCodesShare);
    expect(saver.saved, isEmpty);
    expect(qa('file.saved'), findsNothing);
    expect(qa('file.save_failed'), findsNothing);
    saver
      ..cancel = false
      ..failure = StateError('disk');
    await press(tester, AuthKeys.recoveryCodesShare);
    expect(qa('file.save_failed'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the reusable view takes a custom label and callback', (tester) async {
    LocaleSettings.setLocale(AppLocale.fr);
    var done = 0;
    await pumpHarness(
      tester,
      SizedBox(
        height: 1400,
        child: RecoveryCodesView(
          codes: codes10,
          doneLabel: 'Terminer',
          onDone: () => done++,
        ),
      ),
    );
    expect(find.text('Terminer'), findsOneWidget);
    await tester.tap(qa(AuthKeys.recoveryCodesConfirm));
    await tester.pump();
    await tester.tap(qa(AuthKeys.recoveryCodesContinue));
    await tester.pump();
    expect(done, 1);
  });
}
