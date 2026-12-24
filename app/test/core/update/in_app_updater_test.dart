import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/update/in_app_updater.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

class _FakeUpdater implements InAppUpdater {
  _FakeUpdater({this.ready = false, this.error = false});

  final bool ready;
  final bool error;
  int downloads = 0;
  int completions = 0;

  @override
  Future<bool> download() async {
    downloads++;
    if (error) throw StateError('not installed from Play');
    return ready;
  }

  @override
  Future<void> complete() async => completions++;
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<_FakeUpdater> open(WidgetTester tester, _FakeUpdater updater) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(
      db,
      (options) async => (status: 200, body: <String, Object?>{}),
      extra: [inAppUpdaterProvider.overrideWithValue(updater)],
    );
    await app.open(tester, '/mine');
    return updater;
  }

  testWidgets('no update: nothing is shown', (tester) async {
    final updater = await open(tester, _FakeUpdater());
    expect(updater.downloads, 1);
    expect(qa(ShellKeys.updateReady), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('downloaded update: notice shown, restart completes it', (tester) async {
    final updater = await open(tester, _FakeUpdater(ready: true));
    expect(qa(ShellKeys.updateReady), findsOneWidget);
    expect(find.text('Mise à jour prête'), findsOneWidget);
    await tester.tap(qa(ShellKeys.updateRestart));
    await settle(tester);
    expect(updater.completions, 1);
    await disposeApp(tester);
  });

  testWidgets('later hides the notice', (tester) async {
    await open(tester, _FakeUpdater(ready: true));
    await tester.tap(qa(ShellKeys.updateDismiss));
    await settle(tester);
    expect(qa(ShellKeys.updateReady), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('API error: nothing is shown', (tester) async {
    final updater = await open(tester, _FakeUpdater(error: true));
    expect(updater.downloads, 1);
    expect(qa(ShellKeys.updateReady), findsNothing);
    await disposeApp(tester);
  });
}
