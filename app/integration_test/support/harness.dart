import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:dio/dio.dart' show DioException, Interceptor, RequestInterceptorHandler, RequestOptions;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:crypto/crypto.dart' show Hmac, sha1, sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sauvbusard/app/app.dart';
import 'package:sauvbusard/bootstrap.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/connectivity_service.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/device/file_saver.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/offline_http_client.dart';
import 'package:sauvbusard/core/device/photo_source.dart';
import 'package:drift/native.dart' show NativeDatabase;
import 'package:path_provider/path_provider.dart' show getTemporaryDirectory;
import 'package:sauvbusard/core/db/database.dart' show AppDatabase;
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart' show SyncPhase, syncPhaseProvider;
import 'package:sauvbusard/core/ui/ui.dart' show SbPressable;
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart' show onboardingPromptsProvider;
import 'qa_step.dart';
import 'package:sauvbusard/core/device/providers.dart';

const qaPassword = 'Busard-QA-2026!';
const _definedApiUrl = String.fromEnvironment(
  'BUSARD_API_URL',
  defaultValue: 'http://127.0.0.1:8787',
);

String get _apiUrl {
  final runtime = Platform.environment['QA_API_URL'];
  return runtime != null && runtime.isNotEmpty ? runtime : _definedApiUrl;
}

IntegrationTestWidgetsFlutterBinding initBinding() =>
    IntegrationTestWidgetsFlutterBinding.ensureInitialized();

Finder byQa(String key) => find.byKey(ValueKey<String>(key));

Finder byQaPrefix(String prefix) => find.byWidgetPredicate((w) {
  final k = w.key;
  return k is ValueKey<String> && k.value.startsWith(prefix);
});

String qaKeyOf(Finder finder) =>
    ((finder.evaluate().first.widget.key) as ValueKey<String>).value;

List<Override> _prompts(bool tutorial) =>
    tutorial ? const [] : [onboardingPromptsProvider.overrideWithValue(false)];

Future<void> launchApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
  Size logicalSize = const Size(412, 892),
  bool tutorial = false,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(tester.view.reset);
  qaCaptureFrameworkErrors();
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures();
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final env = AppConfig.fromEnvironment();
  final config = AppConfig(
    apiBaseUrl: _apiUrl,
    fakeDevice: env.fakeDevice,
    qaMode: false,
    qaArtifactsDir: env.qaArtifactsDir,
  );
  await runBusard(config: config, overrides: [..._prompts(tutorial), ...overrides]);
  await tester.pump(const Duration(milliseconds: 200));
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(BusardApp)));

T readProvider<T>(WidgetTester tester, ProviderListenable<T> provider) =>
    containerOf(tester).read(provider);

FakeLocationService fakeLocation(WidgetTester tester) =>
    readProvider(tester, locationServiceProvider) as FakeLocationService;

FakeConnectivity fakeConnectivity(WidgetTester tester) =>
    readProvider(tester, connectivityProvider) as FakeConnectivity;

OfflineHttpClient httpClient(WidgetTester tester) =>
    readProvider(tester, offlineHttpClientProvider);

FixedClock fixedClock(WidgetTester tester) =>
    readProvider(tester, clockProvider) as FixedClock;

RecordingExternalNavigator externalNavigator(WidgetTester tester) =>
    readProvider(tester, externalNavigatorProvider)
        as RecordingExternalNavigator;

FakeFileSaver fileSaver(WidgetTester tester) =>
    readProvider(tester, fileSaverProvider) as FakeFileSaver;

FakePhotoSource photoSource(WidgetTester tester) =>
    readProvider(tester, photoSourceProvider) as FakePhotoSource;

Future<String?> refreshTokenOf(WidgetTester tester) async {
  final token = await tester.runAsync(
    () => readProvider(tester, tokenStoreProvider).readRefreshToken(),
  );
  return token;
}

void tick(WidgetTester tester) => fixedClock(tester).advance(const Duration(minutes: 1));

Future<void> setOnline(WidgetTester tester, bool online) async {
  fakeConnectivity(tester).setOnline(online);
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> goBack(WidgetTester tester) async {
  final leading = find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> && (k.value == 'shell.back' || k.value == 'shell.close');
  });
  await waitFor(tester, leading);
  await tester.tap(leading.last);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> settle(
  WidgetTester tester, [
  Duration duration = const Duration(milliseconds: 600),
]) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

String textIn(WidgetTester tester, String key) {
  final texts = find.descendant(
    of: byQa(key),
    matching: find.byWidgetPredicate((w) => w is Text || w is SelectableText),
  );
  return texts
      .evaluate()
      .map((e) => switch (e.widget) {
            final Text w => w.data ?? w.textSpan?.toPlainText() ?? '',
            final SelectableText w => w.data ?? w.textSpan?.toPlainText() ?? '',
            _ => '',
          })
      .where((t) => t.isNotEmpty)
      .join(' ');
}

String fieldValue(WidgetTester tester, String key) {
  final editable = find.descendant(
    of: byQa(key),
    matching: find.byType(EditableText),
  );
  return tester.widget<EditableText>(editable.first).controller.text;
}

EditableText editableOf(WidgetTester tester, String key) => tester.widget<EditableText>(
  find.descendant(of: byQa(key), matching: find.byType(EditableText)).first,
);

void expectAutofill(WidgetTester tester, String key, List<String> hints, {TextInputType? keyboard}) {
  final editable = editableOf(tester, key);
  expect(editable.autofillHints, hints, reason: key);
  if (keyboard != null) expect(editable.keyboardType, keyboard, reason: key);
  expect(find.ancestor(of: byQa(key), matching: find.byType(AutofillGroup)), findsWidgets, reason: key);
}

Future<bool> enabled(WidgetTester tester, String key) async {
  await revealQa(tester, key);
  return isEnabled(tester, key);
}

bool isEnabled(WidgetTester tester, String key) {
  final root = byQa(key);
  final pressables = find.descendant(
    of: root,
    matching: find.byType(SbPressable),
    matchRoot: true,
  );
  if (pressables.evaluate().isNotEmpty) {
    return tester.widget<SbPressable>(pressables.first).onTap != null;
  }
  final buttons = find.descendant(
    of: root,
    matching: find.byWidgetPredicate(
      (w) => w is ButtonStyleButton || w is IconButton || w is FloatingActionButton,
    ),
    matchRoot: true,
  );
  final w = tester.widget(buttons.first);
  if (w is ButtonStyleButton) return w.onPressed != null;
  if (w is IconButton) return w.onPressed != null;
  if (w is FloatingActionButton) return w.onPressed != null;
  return false;
}

Future<void> expectTextIn(
  WidgetTester tester,
  String key,
  Matcher matcher, {
  Duration? timeout,
}) async {
  timeout ??= qaWait();
  await revealQa(tester, key);
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final current = textIn(tester, key);
    if (matcher.matches(current, <dynamic, dynamic>{})) return;
    if (DateTime.now().isAfter(deadline)) {
      expect(current, matcher, reason: key);
      return;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> expectAbsent(WidgetTester tester, String key) async {
  await tester.pump(const Duration(milliseconds: 200));
  expect(byQa(key), findsNothing, reason: '$key doit être absent');
}

Future<void> expectPending(WidgetTester tester, int count, {Duration? timeout}) async {
  timeout ??= qaWait();
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final shown = byQa('shell.sync_badge').evaluate().isEmpty
        ? 0
        : int.tryParse(textIn(tester, 'shell.sync_badge').replaceAll(RegExp(r'\D'), '')) ?? 0;
    // The badge alone lags the outbox (stream not yet rebuilt, shell offstage during a pop)
    // and reaches 0 before photos and videos are sent: require the queue and the sync loop too.
    final queued = (await tester.runAsync(() => readProvider(tester, outboxDaoProvider).pending()))!.length;
    final settled = count > 0 || readProvider(tester, syncPhaseProvider) != SyncPhase.syncing;
    if (shown == count && queued == count && settled) return;
    if (DateTime.now().isAfter(deadline)) {
      expect(
        (shown, queued, settled),
        (count, count, true),
        reason: 'shell.sync_badge, outbox, synchro terminée ${await syncDiagnostics(tester)}',
      );
      return;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> waitSyncNotRunning(WidgetTester tester) async {
  final deadline = DateTime.now().add(qaWait());
  while (readProvider(tester, syncPhaseProvider) == SyncPhase.syncing) {
    if (DateTime.now().isAfter(deadline)) fail('la synchro ne se termine pas : ${await syncDiagnostics(tester)}');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> expectSyncFailed(WidgetTester tester) async {
  final deadline = DateTime.now().add(qaWait());
  while (readProvider(tester, syncPhaseProvider).name != 'failed') {
    if (DateTime.now().isAfter(deadline)) fail('la synchro devait échouer : ${await syncDiagnostics(tester)}');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<String> syncDiagnostics(WidgetTester tester) async {
  final pending = await tester.runAsync(() => readProvider(tester, outboxDaoProvider).pending());
  final phase = readProvider(tester, syncPhaseProvider);
  final online = await tester.runAsync(() => readProvider(tester, connectivityProvider).isOnline());
  final entries = [for (final p in pending ?? const []) '${p.entity}:${p.entityId}'];
  return 'phase=$phase online=$online httpOffline=${httpClient(tester).offline} outbox=$entries';
}

int pendingCount(WidgetTester tester) => byQa('shell.sync_badge').evaluate().isEmpty
    ? 0
    : int.tryParse(textIn(tester, 'shell.sync_badge').replaceAll(RegExp(r'\D'), '')) ?? 0;

Future<void> chooseOption(
  WidgetTester tester,
  String group,
  String code, {
  bool more = false,
  bool viaSheet = false,
}) async {
  final option = '$group.option.$code';
  if (viaSheet) {
    await tapQa(tester, group);
    await tapQa(tester, option);
    await waitGone(tester, byQa(option));
    return;
  }
  if (more && byQa(option).evaluate().isEmpty) await tapQa(tester, '$group.more');
  await tapQa(tester, option);
}

bool? _toggled(WidgetTester tester, String key) {
  final root = byQa(key);
  final sw = find.descendant(of: root, matching: find.byType(Switch), matchRoot: true);
  if (sw.evaluate().isNotEmpty) return tester.widget<Switch>(sw.first).value;
  final box = find.descendant(of: root, matching: find.byType(Checkbox), matchRoot: true);
  if (box.evaluate().isNotEmpty) return tester.widget<Checkbox>(box.first).value;
  final pressables = find.descendant(of: root, matching: find.byType(SbPressable), matchRoot: true);
  if (pressables.evaluate().isNotEmpty) {
    final p = tester.widget<SbPressable>(pressables.first);
    return p.toggled ?? p.selected;
  }
  return null;
}

bool isActive(WidgetTester tester, String key) {
  final p = find.descendant(of: byQa(key), matching: find.byType(SbPressable), matchRoot: true);
  final w = tester.widget<SbPressable>(p.first);
  return w.selected ?? w.toggled ?? false;
}

bool switchValue(WidgetTester tester, String key) {
  final v = _toggled(tester, key);
  if (v == null) throw TestFailure('$key n\'est pas un interrupteur');
  return v;
}

Future<void> setSwitch(WidgetTester tester, String key, bool value) async {
  await revealQa(tester, key);
  if (switchValue(tester, key) != value) {
    await tapQa(tester, key);
    final deadline = DateTime.now().add(qaWait());
    while (switchValue(tester, key) != value) {
      if (DateTime.now().isAfter(deadline)) {
        throw TestFailure('$key reste à ${!value}');
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

Future<void> expectToast(
  WidgetTester tester,
  String key,
  Matcher matcher, {
  Duration? timeout,
}) async {
  timeout ??= qaWait();
  await waitFor(tester, byQa(key), timeout: timeout);
  await expectTextIn(tester, key, matcher, timeout: timeout);
}

Future<void> tapToastAction(WidgetTester tester, String actionKey) async {
  await waitFor(tester, byQa(actionKey));
  await tester.tap(byQa(actionKey));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> waitToastGone(WidgetTester tester) async {
  if (find.byType(SnackBar).evaluate().isEmpty) return;
  dismissToast(tester);
  await waitGone(tester, find.byType(SnackBar), timeout: const Duration(seconds: 5));
}

Future<void> waitQueuedToast(WidgetTester tester, String key) async {
  final deadline = DateTime.now().add(qaWait());
  while (byQa(key).evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) fail('toast $key jamais affiché');
    if (find.byType(SnackBar).evaluate().isNotEmpty) {
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .removeCurrentSnackBar();
    }
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void dismissToast(WidgetTester tester) {
  final messenger = tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first);
  messenger.clearSnackBars();
}

Future<void> logoutViaSettings(WidgetTester tester) async {
  for (var i = 0; i < 4 && byQa('shell.nav.settings').evaluate().isEmpty; i++) {
    if (byQa('shell.back').evaluate().isEmpty) break;
    await goBack(tester);
  }
  await tapQa(tester, 'shell.nav.settings');
  await tapQa(tester, 'settings.logout');
  await waitFor(tester, byQa('auth.login.screen'));
}

Future<void> loginFromLoginScreen(
  WidgetTester tester,
  String pseudonym, {
  String password = qaPassword,
}) async {
  await waitFor(tester, byQa('auth.login.screen'));
  await enterQa(tester, 'auth.login.email', pseudonym);
  await enterQa(tester, 'auth.login.password', password);
  await tapQa(tester, 'auth.login.submit');
}

Future<Set<String>> localObservationIds(WidgetTester tester) async {
  // A pull running at the snapshot (the one that follows a login) would add server rows to the diff.
  await waitSyncNotRunning(tester);
  return _observationIds(tester);
}

Future<Set<String>> _observationIds(WidgetTester tester) async {
  final rows = await tester.runAsync(
    () => readProvider(tester, observationsDaoProvider).watchLive().first,
  );
  return {for (final o in rows!) o.id};
}

Future<String> localVideoStates(WidgetTester tester) async {
  final db = readProvider(tester, appDatabaseProvider);
  final rows = await tester.runAsync(() => db.select(db.videosLocal).get());
  return rows!
      .map((v) => '${v.id.substring(0, 8)} reçu=${v.receivedBytes}/${v.bytes} prêt=${v.readyAt != null} erreur=${v.syncError}')
      .join('; ');
}

Future<void> expectVideosSent(WidgetTester tester) async {
  final db = readProvider(tester, appDatabaseProvider);
  final deadline = DateTime.now().add(const Duration(seconds: 40));
  while (true) {
    final rows = await tester.runAsync(() => db.select(db.videosLocal).get());
    final pending = rows!.where((v) => v.readyAt == null && v.deletedAt == null && v.syncError == null);
    if (pending.isEmpty) return;
    if (DateTime.now().isAfter(deadline)) fail('vidéos non envoyées : ${await localVideoStates(tester)}');
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<String> newObservationId(WidgetTester tester, Set<String> before) async {
  final deadline = DateTime.now().add(qaWait());
  while (true) {
    final created = (await _observationIds(tester)).difference(before);
    if (created.length == 1) return created.single;
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Aucune nouvelle observation locale (${created.length})');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<Map<String, dynamic>> observationOnServer(
  WidgetTester tester,
  QaApi api,
  String id, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    try {
      final body = await api.get(tester, '/api/v1/observations/$id');
      return body as Map<String, dynamic>;
    } on TestFailure {
      if (DateTime.now().isAfter(deadline)) rethrow;
    }
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<String> quickCapture(WidgetTester tester) async {
  final before = await localObservationIds(tester);
  if (find.byType(SnackBar).evaluate().isNotEmpty) await waitToastGone(tester);
  await tapQa(tester, 'capture.fab');
  await waitFor(tester, byQa('capture.location.summary'));
  await tapQa(tester, 'capture.save');
  await waitFor(tester, byQa('capture.saved'));
  return newObservationId(tester, before);
}

MapCamera mapCamera(WidgetTester tester) =>
    MapCamera.of(tester.element(find.byType(TileLayer).first));

Future<void> zoomMap(WidgetTester tester, double levels) async {
  final center = tester.getCenter(byQa('map.view'));
  final pointer = TestPointer(1, PointerDeviceKind.mouse);
  await tester.sendEventToBinding(pointer.hover(center));
  await tester.sendEventToBinding(pointer.scroll(Offset(0, -200 * levels)));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> focusMap(WidgetTester tester, LatLng target, double zoom) async {
  final controller = tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!;
  controller.move(target, zoom);
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> selectMarkerOnMap(
  WidgetTester tester,
  String id,
  LatLng at, {
  double zoom = 15,
}) async {
  await tapQa(tester, 'shell.nav.map');
  await waitFor(tester, byQa('map.view'));
  await focusMap(tester, at, zoom);
  final direct = byQa('map.marker.$id').hitTestable();
  final grouped = find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> &&
        (k.value.startsWith('map.marker.stack.') || k.value.startsWith('map.marker.cell.'));
  }).hitTestable();
  final deadline = DateTime.now().add(qaWait());
  while (direct.evaluate().isEmpty && grouped.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Marqueur de $id introuvable sur la carte');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (direct.evaluate().isNotEmpty) {
    await tester.tap(direct);
  } else {
    await tester.tap(grouped.first);
    await waitFor(tester, byQa('map.stack.sheet'));
    await tapQa(tester, 'map.stack.item.$id');
  }
  await waitFor(tester, byQa('map.popup'));
}

Future<void> openObservationFromMap(
  WidgetTester tester,
  String id,
  LatLng at, {
  double zoom = 15,
}) async {
  await selectMarkerOnMap(tester, id, at, zoom: zoom);
  await tapQa(tester, 'map.popup.open');
  await waitFor(tester, byQa('obs_detail.screen'));
}

Future<void> pickDate(WidgetTester tester, String key, String ddMmYyyy) async {
  await tapQa(tester, key);
  await waitFor(tester, find.byType(DatePickerDialog));
  final field = find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.byType(TextField),
  );
  if (field.evaluate().isEmpty) {
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.byIcon(Icons.edit_outlined),
      ),
    );
    await waitFor(tester, field);
  }
  await tester.enterText(field.first, ddMmYyyy);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.text('OK'));
  await waitGone(tester, find.byType(DatePickerDialog));
}

List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n') {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows;
}

Map<String, dynamic> loadExpected() {
  final file = File('${Directory.current.path}/../qa/seed/expected.json');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

String sharedFilesDir() => '${qaArtifactsDir()}/files';

Future<File> waitSharedFile(WidgetTester tester, String name) async {
  final file = File('${sharedFilesDir()}/$name');
  final deadline = DateTime.now().add(qaWait());
  while (!file.existsSync() || file.lengthSync() == 0) {
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Fichier partagé absent ou vide : ${file.path}');
    }
    await tester.pump(const Duration(milliseconds: 150));
  }
  return file;
}

String uniqueRun() => DateTime.now().millisecondsSinceEpoch.toRadixString(36);

({int width, int height, bool exif}) jpegInfo(List<int> bytes) {
  var i = 2;
  var width = 0;
  var height = 0;
  var exif = false;
  while (i + 4 < bytes.length) {
    if (bytes[i] != 0xFF) {
      i++;
      continue;
    }
    final marker = bytes[i + 1];
    if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      i += 2;
      continue;
    }
    final length = (bytes[i + 2] << 8) | bytes[i + 3];
    if (marker == 0xE1 &&
        length >= 8 &&
        String.fromCharCodes(bytes.sublist(i + 4, i + 8)) == 'Exif') {
      exif = true;
    }
    if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
      height = (bytes[i + 5] << 8) | bytes[i + 6];
      width = (bytes[i + 7] << 8) | bytes[i + 8];
      break;
    }
    i += 2 + length;
  }
  return (width: width, height: height, exif: exif);
}

Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration? timeout,
}) async {
  timeout ??= qaWait();
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timeout after ${timeout.inSeconds}s waiting for $finder');
}

Future<void> waitGone(
  WidgetTester tester,
  Finder finder, {
  Duration? timeout,
}) async {
  timeout ??= qaWait();
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
  }
  throw TestFailure(
    'Timeout after ${timeout.inSeconds}s waiting for $finder to disappear',
  );
}

Finder _mainScrollable(WidgetTester tester) {
  Finder? best;
  var bestArea = 0.0;
  for (final element in find.byType(Scrollable).evaluate()) {
    final state = (element as StatefulElement).state as ScrollableState;
    final direction = state.axisDirection;
    if (direction != AxisDirection.down && direction != AxisDirection.up) continue;
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final area = box.size.width * box.size.height;
    if (area > bestArea) {
      bestArea = area;
      best = find.byElementPredicate((e) => identical(e, element));
    }
  }
  return best ?? find.byType(Scrollable).first;
}

Future<void> revealMedia(WidgetTester tester, String key) async {
  if (byQa(key).evaluate().isEmpty && byQa('obs_detail.photos').evaluate().isEmpty) {
    await revealQa(tester, 'obs_detail.photos');
  }
  for (var i = 0; i < 6 && byQa(key).evaluate().isEmpty && byQa('obs_detail.photos').evaluate().isNotEmpty; i++) {
    await tester.drag(byQa('obs_detail.photos'), const Offset(-300, 0));
    await tester.pump(const Duration(milliseconds: 500));
  }
  await waitFor(tester, byQa(key));
}

Future<void> revealQa(WidgetTester tester, String key) async {
  final finder = byQa(key);
  final probe = DateTime.now().add(const Duration(milliseconds: 800));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(probe)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (finder.evaluate().isEmpty) {
    for (final dy in [-320.0, 320.0]) {
      for (var i = 0; i < 30 && finder.evaluate().isEmpty; i++) {
        await tester.drag(_mainScrollable(tester), Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 80));
      }
      if (finder.evaluate().isNotEmpty) break;
    }
  }
  try {
    await waitFor(tester, finder);
  } on TestFailure catch (e) {
    final keys = <String>{
      for (final w in byQaPrefix('').evaluate().map((e) => e.widget))
        if (w.key is ValueKey<String>) (w.key! as ValueKey<String>).value,
    };
    throw TestFailure('${e.message}\nclés visibles : ${keys.take(60).join(', ')}');
  }
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 100));
}

bool _isToastKey(String key) =>
    key.endsWith('.undo') || key.startsWith('capture.saved') || key.endsWith('.toast');

Future<void> tapQa(WidgetTester tester, String key) async {
  if (!_isToastKey(key) && find.byType(SnackBar).evaluate().isNotEmpty) {
    dismissToast(tester);
    await tester.pump(const Duration(milliseconds: 400));
  }
  for (var attempt = 0;; attempt++) {
    try {
      await revealQa(tester, key);
      await tester.ensureVisible(byQa(key));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(byQa(key));
      break;
    } on Object {
      if (attempt >= 2) rethrow;
      await tester.pump(const Duration(milliseconds: 300));
    }
  }
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> enterQa(WidgetTester tester, String key, String text) async {
  await revealQa(tester, key);
  await tester.tap(byQa(key));
  await tester.pump(const Duration(milliseconds: 200));
  await tester.enterText(byQa(key), text);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> loginAs(
  WidgetTester tester,
  String pseudonym, {
  String password = qaPassword,
}) async {
  await loginFromLoginScreen(tester, pseudonym, password: password);
  final secret = qaTotpSecrets[pseudonym];
  if (secret != null) {
    await waitFor(tester, byQa('auth.mfa.screen'));
    await enterQa(tester, 'auth.mfa.code', await nextTotp(tester, secret));
  }
  await waitFor(tester, byQa('shell.nav.map'));
  await expectTextIn(
    tester,
    'map.count',
    matches(RegExp(r'Observations : \d{3}')),
    timeout: const Duration(seconds: 25),
  );
}

const qaTotpSecrets = {
  'admin_dan': 'QABUSARDQAFAKE2FAQABUSARDQAFAKE2',
  'gest_emma': 'QABUSARDQAGESTIONQABUSARDQAFAKE2',
};
const _base32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
final Map<String, int> _lastTotpStep = {};

String totpAt(String secret, int step) {
  var bits = '';
  for (final ch in secret.split('')) {
    bits += _base32.indexOf(ch).toRadixString(2).padLeft(5, '0');
  }
  final key = <int>[
    for (var i = 0; i + 8 <= bits.length; i += 8) int.parse(bits.substring(i, i + 8), radix: 2),
  ];
  final counter = ByteData(8)..setUint64(0, step);
  final hash = Hmac(sha1, key).convert(counter.buffer.asUint8List()).bytes;
  final o = hash.last & 0xf;
  final n = ((hash[o] & 0x7f) << 24) |
      (hash[o + 1] << 16) |
      (hash[o + 2] << 8) |
      hash[o + 3];
  return (n % 1000000).toString().padLeft(6, '0');
}

Future<String> nextTotp(WidgetTester tester, String secret) async {
  while (true) {
    final current = DateTime.now().millisecondsSinceEpoch ~/ 30000;
    final last = _lastTotpStep[secret] ?? 0;
    final step = last + 1 > current ? last + 1 : current;
    if (step <= current + 1) {
      _lastTotpStep[secret] = step;
      return totpAt(secret, step);
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump();
  }
}

class QaResponse {
  QaResponse(this.status, this.headers, this.bytes);

  final int status;
  final Map<String, String> headers;
  final Uint8List bytes;

  Object? get json => bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
  Map<String, dynamic> get map => json as Map<String, dynamic>;
  String? get code => json is Map ? (json as Map)['code'] as String? : null;
}

String fixturesDir() => '${Directory.current.path}/../qa/media/generated';

Uint8List fixtureBytes(String name) => File('${fixturesDir()}/$name').readAsBytesSync();

class QaApi {
  QaApi({String? baseUrl}) : baseUrl = baseUrl ?? _apiUrl;

  final String baseUrl;
  String? _token;

  Future<T> _real<T>(WidgetTester tester, Future<T> Function() body) async {
    Object? failure;
    StackTrace? trace;
    final result = await tester.runAsync(() async {
      try {
        return await body();
      } catch (e, st) {
        failure = e;
        trace = st;
        return null;
      }
    });
    if (failure != null) Error.throwWithStackTrace(failure!, trace!);
    return result as T;
  }

  Future<void> login(
    WidgetTester tester,
    String pseudonym, {
    String password = qaPassword,
    String? totpSecret,
  }) async {
    var body = await post(tester, '/api/v1/auth/login', {
      'login': pseudonym,
      'password': password,
    }, authenticated: false) as Map<String, dynamic>;
    if (body['mfa_required'] == true) {
      final secret = totpSecret ?? qaTotpSecrets[pseudonym];
      if (secret == null) throw TestFailure('2FA requise pour $pseudonym');
      body = await post(tester, '/api/v1/auth/login/mfa', {
        'mfa_token': body['mfa_token'],
        'code': await nextTotp(tester, secret),
      }, authenticated: false) as Map<String, dynamic>;
    }
    _token = body['access_token'] as String;
    _refresh = body['refresh_token'] as String?;
    _login = pseudonym;
    _password = password;
    me = body['user'] as Map<String, dynamic>?;
  }

  Map<String, dynamic>? me;
  String? _refresh;
  String? get refreshToken => _refresh;
  String? _login;
  String _password = qaPassword;

  Future<bool> _renew(WidgetTester tester) async {
    if (_refresh != null) {
      final (status, bytes) = await _real(
        tester,
        () => _send('POST', '/api/v1/auth/refresh', json: {'refresh_token': _refresh}, authenticated: false),
      );
      if (status == 200) {
        final body = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        _token = body['access_token'] as String;
        _refresh = body['refresh_token'] as String?;
        return true;
      }
    }
    if (_login == null) return false;
    await login(tester, _login!, password: _password);
    return true;
  }

  Future<(int, List<int>)> _send(
    String method,
    String path, {
    Object? json,
    bool authenticated = true,
    Map<String, String>? headers,
  }) async {
    final client = HttpClient();
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      if (authenticated && _token != null) {
        request.headers.set('authorization', 'Bearer $_token');
      }
      headers?.forEach(request.headers.set);
      if (json != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(json)));
      }
      final response = await request.close();
      final bytes = await response.fold<List<int>>(
        <int>[],
        (a, b) => a..addAll(b),
      );
      return (response.statusCode, bytes);
    } finally {
      client.close(force: true);
    }
  }

  Future<Object?> _json(
    WidgetTester tester,
    String method,
    String path, {
    Object? json,
    bool authenticated = true,
  }) async {
    var (status, bytes) = await _real(
      tester,
      () => _send(method, path, json: json, authenticated: authenticated),
    );
    if (status == 401 && authenticated && await _renew(tester)) {
      (status, bytes) = await _real(
        tester,
        () => _send(method, path, json: json, authenticated: authenticated),
      );
    }
    if (status >= 400) {
      throw TestFailure('$method $path -> $status ${utf8.decode(bytes)}');
    }
    return bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
  }

  Future<(int, Object?)> raw(
    WidgetTester tester,
    String method,
    String path, {
    Object? json,
    bool authenticated = true,
    Map<String, String>? headers,
  }) async {
    var (status, bytes) = await _real(
      tester,
      () => _send(method, path, json: json, authenticated: authenticated, headers: headers),
    );
    if (status == 401 && authenticated && await _renew(tester)) {
      (status, bytes) = await _real(
        tester,
        () => _send(method, path, json: json, authenticated: authenticated, headers: headers),
      );
    }
    Object? body;
    if (bytes.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(bytes));
      } catch (_) {
        body = null;
      }
    }
    return (status, body);
  }

  Future<QaResponse> send(
    WidgetTester tester,
    String method,
    String path, {
    List<int>? body,
    String? contentType,
    Map<String, String>? headers,
    bool authenticated = true,
  }) async {
    Future<QaResponse> once() => _real(tester, () async {
      final client = HttpClient();
      try {
        final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
        if (authenticated && _token != null) {
          request.headers.set('authorization', 'Bearer $_token');
        }
        headers?.forEach(request.headers.set);
        if (contentType != null) request.headers.set('content-type', contentType);
        if (body != null) request.add(body);
        final response = await request.close();
        final bytes = await response.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
        final responseHeaders = <String, String>{};
        response.headers.forEach((name, values) => responseHeaders[name] = values.join(','));
        return QaResponse(response.statusCode, responseHeaders, Uint8List.fromList(bytes));
      } finally {
        client.close(force: true);
      }
    });
    var response = await once();
    if (response.status == 401 && authenticated && await _renew(tester)) {
      response = await once();
    }
    return response;
  }

  Future<QaResponse> multipart(
    WidgetTester tester,
    String path, {
    required Map<String, String> fields,
    required Map<String, List<int>> files,
    String method = 'POST',
  }) {
    const boundary = 'qa-boundary-7d1f3c';
    final out = BytesBuilder();
    fields.forEach((name, value) {
      out.add(utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n'));
    });
    files.forEach((name, bytes) {
      out.add(utf8.encode(
        '--$boundary\r\nContent-Disposition: form-data; name="$name"; filename="$name.bin"\r\nContent-Type: application/octet-stream\r\n\r\n',
      ));
      out.add(bytes);
      out.add(utf8.encode('\r\n'));
    });
    out.add(utf8.encode('--$boundary--\r\n'));
    return send(tester, method, path, body: out.toBytes(), contentType: 'multipart/form-data; boundary=$boundary');
  }

  Future<Object?> get(WidgetTester tester, String path) =>
      _json(tester, 'GET', path);

  Future<Object?> post(
    WidgetTester tester,
    String path,
    Object json, {
    bool authenticated = true,
  }) => _json(tester, 'POST', path, json: json, authenticated: authenticated);

  Future<Object?> put(WidgetTester tester, String path, Object json) =>
      _json(tester, 'PUT', path, json: json);

  Future<Object?> delete(WidgetTester tester, String path) =>
      _json(tester, 'DELETE', path);

  Future<int> status(WidgetTester tester, String path) async {
    final (code, _) = await _real(tester, () => _send('GET', path));
    return code;
  }

  Future<Uint8List> getBytes(WidgetTester tester, String path) async {
    var (status, bytes) = await _real(tester, () => _send('GET', path));
    if (status == 401 && await _renew(tester)) {
      (status, bytes) = await _real(tester, () => _send('GET', path));
    }
    if (status >= 400) throw TestFailure('GET $path -> $status');
    return Uint8List.fromList(bytes);
  }
}

QaApi? _adminApi;

Future<QaApi> adminApi(WidgetTester tester) async {
  final cached = _adminApi;
  if (cached != null) return cached;
  final api = QaApi();
  await api.login(tester, 'admin_dan');
  return _adminApi = api;
}

Future<String> userIdOf(WidgetTester tester, String pseudonym) async {
  final admin = await adminApi(tester);
  final page = await admin.get(
    tester,
    '/api/v1/admin/users?q=${Uri.encodeQueryComponent(pseudonym)}&limit=50',
  ) as Map<String, dynamic>;
  final rows = page['items'] as List<dynamic>;
  final row = rows.cast<Map<String, dynamic>>().firstWhere(
    (u) => u['pseudonym'] == pseudonym,
    orElse: () => throw TestFailure('Compte $pseudonym introuvable'),
  );
  return row['id'] as String;
}

Future<void> setAccountStatus(
  WidgetTester tester,
  String pseudonym,
  String status, {
  String? reason,
}) async {
  final admin = await adminApi(tester);
  final id = await userIdOf(tester, pseudonym);
  await admin.put(tester, '/api/v1/admin/users/$id/status', {
    'status': status,
    'reason': ?reason,
  });
}

Future<void> approveAccount(WidgetTester tester, String pseudonym) =>
    setAccountStatus(tester, pseudonym, 'active');

Future<LatLng> pointOnServer(WidgetTester tester, String pseudonym, String path) async {
  final api = QaApi();
  await api.login(tester, pseudonym);
  final body = await api.get(tester, path) as Map<String, dynamic>;
  return LatLng((body['lat'] as num).toDouble(), (body['lon'] as num).toDouble());
}

Map<String, String> loadIds() {
  final file = File('${Directory.current.path}/../qa/seed/ids.json');
  final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return raw.map((k, v) => MapEntry(k, v as String));
}

String uuid4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int from, int to) => b.sublist(from, to).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h(0, 4)}-${h(4, 6)}-${h(6, 8)}-${h(8, 10)}-${h(10, 16)}';
}

Uint8List clipBytes(String name) => File('${Directory.current.path}/assets/qa/$name').readAsBytesSync();

extension QaCardApi on QaApi {
  Future<QaResponse> uploadCard(WidgetTester tester, {String image = 'harrier_1.jpg'}) => multipart(
    tester,
    '/api/v1/me/membership-card',
    method: 'PUT',
    fields: const {},
    files: {'file': clipBytes(image)},
  );
}

extension QaVideoApi on QaApi {
  Future<QaResponse> createVideo(
    WidgetTester tester, {
    required String id,
    String? observationId,
    String? nestId,
    required Uint8List file,
    int? declaredBytes,
    String? checksum,
  }) => multipart(
    tester,
    '/api/v1/videos',
    fields: {
      'id': id,
      'observation_id': ?observationId,
      'nest_id': ?nestId,
      'bytes': '${declaredBytes ?? file.length}',
      'sha256': checksum ?? sha256.convert(file).toString(),
    },
    files: {
      'poster': fixtureBytes('poster.jpg'),
      'poster_thumb': fixtureBytes('poster_thumb.jpg'),
    },
  );

  Future<QaResponse> putVideoChunk(
    WidgetTester tester,
    String id,
    Uint8List file,
    int start, {
    int chunk = 1048576,
    int? total,
  }) {
    final end = (start + chunk) > file.length ? file.length : start + chunk;
    return send(
      tester,
      'PUT',
      '/api/v1/videos/$id/content',
      body: file.sublist(start, end),
      contentType: 'application/octet-stream',
      headers: {'content-range': 'bytes $start-${end - 1}/${total ?? file.length}'},
    );
  }

  Future<QaResponse> uploadVideo(
    WidgetTester tester, {
    String? id,
    String? observationId,
    String? nestId,
    required Uint8List file,
    String? checksum,
  }) async {
    final videoId = id ?? uuid4();
    final created = await createVideo(
      tester,
      id: videoId,
      observationId: observationId,
      nestId: nestId,
      file: file,
      checksum: checksum,
    );
    if (created.status != 201 && created.status != 200) return created;
    var response = created;
    var offset = created.map['received_bytes'] as int;
    while (offset < file.length) {
      response = await putVideoChunk(tester, videoId, file, offset);
      if (response.status != 200) return response;
      offset = response.map['received_bytes'] as int;
      if (response.map['status'] == 'ready') break;
    }
    return response;
  }
}

class VideoChunkGate extends Interceptor {
  VideoChunkGate({this.cutOnRequest});

  final int? cutOnRequest;
  final List<int> starts = [];
  bool cutting = false;
  int _count = 0;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.method == 'PUT' && options.uri.path.endsWith('/content')) {
      _count++;
      if (cutOnRequest != null && _count == cutOnRequest) cutting = true;
      if (cutting) {
        handler.reject(DioException.connectionError(requestOptions: options, reason: 'qa'));
        return;
      }
      final range = options.headers.entries
          .firstWhere((e) => e.key.toLowerCase() == 'content-range')
          .value;
      starts.add(int.parse(RegExp(r'bytes (\d+)-').firstMatch('$range')!.group(1)!));
    }
    handler.next(options);
  }
}

VideoChunkGate installChunkGate(WidgetTester tester, {int? cutOnRequest}) {
  final gate = VideoChunkGate(cutOnRequest: cutOnRequest);
  readProvider(tester, dioProvider).interceptors.insert(0, gate);
  return gate;
}

Map<String, String> qaIdentity(String pseudonym) => {
  'first_name': 'Prénom',
  'last_name': 'Fictif',
  'email': '${pseudonym.toLowerCase()}@example.test',
};

Future<void> enterIdentity(WidgetTester tester, String pseudonym) async {
  final identity = qaIdentity(pseudonym);
  await enterQa(tester, 'auth.register.first_name', identity['first_name']!);
  await enterQa(tester, 'auth.register.last_name', identity['last_name']!);
  await enterQa(tester, 'auth.register.email', identity['email']!);
}

Future<QaApi> createAccount(WidgetTester tester, String pseudonym, {bool approve = true}) async {
  final anonymous = QaApi();
  final reference = await anonymous.raw(tester, 'GET', '/api/v1/reference', authenticated: false);
  final ref = reference.$2 as Map<String, dynamic>;
  final (status, body) = await anonymous.raw(
    tester,
    'POST',
    '/api/v1/auth/register',
    authenticated: false,
    json: {
      'pseudonym': pseudonym,
      'password': qaPassword,
      ...qaIdentity(pseudonym),
      'accepted_privacy_policy_version': ref['privacy_policy_version'],
      'accepted_terms_version': ref['terms_version'],
    },
  );
  if (status != 201) throw TestFailure('inscription $pseudonym : $status $body');
  final card = QaApi();
  await card.login(tester, pseudonym);
  final sent = await card.uploadCard(tester);
  if (sent.status != 200) throw TestFailure('carte $pseudonym : ${sent.status} ${utf8.decode(sent.bytes)}');
  if (approve) await approveAccount(tester, pseudonym);
  final api = QaApi();
  await api.login(tester, pseudonym);
  return api;
}

Future<String> createObservationApi(
  WidgetTester tester,
  QaApi api, {
  double lat = 48.67,
  double lon = 5.9,
  String species = 'pygargus',
}) async {
  final id = uuid4();
  final now = DateTime.now().toUtc().subtract(const Duration(minutes: 10)).toIso8601String();
  final (status, body) = await api.raw(tester, 'POST', '/api/v1/observations', json: {
    'id': id,
    'created_at': now,
    'updated_at': now,
    'observed_at': now,
    'lat': lat,
    'lon': lon,
    'location_source': 'map',
    'species': species,
    'sex': 'unknown',
    'breeding_index': 1,
    'tag_status': 'undefined',
    'melanistic': false,
    'count': 1,
    'notes': '',
  });
  if (status != 201 && status != 200) throw TestFailure('création API : $status $body');
  return id;
}

Future<void> relaunchApp(WidgetTester tester, {bool tutorial = false}) async {
  final c = containerOf(tester);
  final overrides = <Override>[
    ..._prompts(tutorial),
    tokenStoreProvider.overrideWithValue(c.read(tokenStoreProvider)),
    connectivityProvider.overrideWithValue(c.read(connectivityProvider)),
    offlineHttpClientProvider.overrideWithValue(c.read(offlineHttpClientProvider)),
  ];
  final env = AppConfig.fromEnvironment();
  final tempDir = await tester.runAsync(getTemporaryDirectory);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 200));
  final files = tempDir!
      .listSync()
      .whereType<File>()
      .where((f) => RegExp(r'busard_qa_.*\.db$').hasMatch(f.path))
      .toList()
    ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  overrides.add(appDatabaseProvider.overrideWithValue(AppDatabase(NativeDatabase(files.first))));
  await runBusard(
    config: AppConfig(
      apiBaseUrl: _apiUrl,
      fakeDevice: env.fakeDevice,
      qaMode: false,
      qaArtifactsDir: env.qaArtifactsDir,
    ),
    overrides: overrides,
  );
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> openSecurity(WidgetTester tester) async {
  await tapQa(tester, 'shell.nav.settings');
  await tapQa(tester, 'settings.security');
  await waitFor(tester, byQa('settings.security.screen'));
}

List<String> listedRecoveryCodes(WidgetTester tester) =>
    RegExp(r'[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4}').allMatches(textIn(tester, 'auth.recovery_codes.list')).map((m) => m.group(0)!).toList();
