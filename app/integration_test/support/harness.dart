import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sauvbusard/app/app.dart';
import 'package:sauvbusard/bootstrap.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/connectivity_service.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/device/file_sharer.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/offline_http_client.dart';
import 'package:sauvbusard/core/device/photo_source.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'qa_step.dart';
import 'package:sauvbusard/core/device/providers.dart';

const qaPassword = 'Busard-QA-2026!';
const _apiUrl = String.fromEnvironment(
  'BUSARD_API_URL',
  defaultValue: 'http://127.0.0.1:8787',
);
const waitTimeout = Duration(seconds: 10);

IntegrationTestWidgetsFlutterBinding initBinding() =>
    IntegrationTestWidgetsFlutterBinding.ensureInitialized();

Finder byQa(String key) => find.byKey(ValueKey<String>(key));

Finder byQaPrefix(String prefix) => find.byWidgetPredicate((w) {
  final k = w.key;
  return k is ValueKey<String> && k.value.startsWith(prefix);
});

String qaKeyOf(Finder finder) =>
    ((finder.evaluate().first.widget.key) as ValueKey<String>).value;

Future<void> launchApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
  Size logicalSize = const Size(412, 892),
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(tester.view.reset);
  final env = AppConfig.fromEnvironment();
  final config = AppConfig(
    apiBaseUrl: env.apiBaseUrl,
    fakeDevice: env.fakeDevice,
    qaMode: false,
    qaArtifactsDir: env.qaArtifactsDir,
  );
  await runBusard(config: config, overrides: overrides);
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

FakeFileSharer fileSharer(WidgetTester tester) =>
    readProvider(tester, fileSharerProvider) as FakeFileSharer;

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
  await waitFor(tester, find.byType(BackButton));
  await tester.tap(find.byType(BackButton).last);
  await tester.pump(const Duration(milliseconds: 300));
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
  final texts = find.descendant(of: byQa(key), matching: find.byType(Text));
  return texts
      .evaluate()
      .map((e) => (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '')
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

Future<bool> enabled(WidgetTester tester, String key) async {
  await revealQa(tester, key);
  return isEnabled(tester, key);
}

bool isEnabled(WidgetTester tester, String key) {
  final buttons = find.descendant(
    of: byQa(key),
    matching: find.byWidgetPredicate(
      (w) => w is ButtonStyleButton || w is IconButton || w is FloatingActionButton,
    ),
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

Future<void> chooseOption(
  WidgetTester tester,
  String field,
  String option,
) async {
  await tapQa(tester, field);
  await tapQa(tester, option);
  await waitGone(tester, byQa(option));
}

Future<void> setSwitch(WidgetTester tester, String key, bool value) async {
  await revealQa(tester, key);
  final tile = find.descendant(
    of: byQa(key),
    matching: find.byWidgetPredicate((w) => w is SwitchListTile || w is CheckboxListTile),
  );
  final w = tester.widget(tile.first);
  final current = w is SwitchListTile ? w.value : (w as CheckboxListTile).value;
  if (current != value) await tapQa(tester, key);
}

bool switchValue(WidgetTester tester, String key) {
  final tile = find.descendant(
    of: byQa(key),
    matching: find.byWidgetPredicate((w) => w is SwitchListTile || w is CheckboxListTile),
  );
  final w = tester.widget(tile.first);
  return w is SwitchListTile ? w.value : (w as CheckboxListTile).value ?? false;
}

Future<void> logoutViaSettings(WidgetTester tester) async {
  await tapQa(tester, 'shell.nav.settings');
  await tapQa(tester, 'settings.logout');
  await waitFor(tester, byQa('auth.login.screen'));
}

Future<void> loginFromLoginScreen(
  WidgetTester tester,
  String email, {
  String password = qaPassword,
}) async {
  await waitFor(tester, byQa('auth.login.screen'));
  await enterQa(tester, 'auth.login.email', email);
  await enterQa(tester, 'auth.login.password', password);
  await tapQa(tester, 'auth.login.submit');
}

Future<Set<String>> localObservationIds(WidgetTester tester) async {
  final rows = await tester.runAsync(
    () => readProvider(tester, observationsDaoProvider).watchLive().first,
  );
  return {for (final o in rows!) o.id};
}

Future<String> newObservationId(WidgetTester tester, Set<String> before) async {
  final deadline = DateTime.now().add(qaWait());
  while (true) {
    final created = (await localObservationIds(tester)).difference(before);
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
  await waitFor(tester, byQa('map.marker.$id'));
  await tester.tap(byQa('map.marker.$id'));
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
  await waitFor(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> tapQa(WidgetTester tester, String key) async {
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
  String email, {
  String password = qaPassword,
}) async {
  await waitFor(tester, byQa('auth.login.screen'));
  await enterQa(tester, 'auth.login.email', email);
  await enterQa(tester, 'auth.login.password', password);
  await tapQa(tester, 'auth.login.submit');
  await waitFor(tester, byQa('shell.nav.map'));
  await expectTextIn(
    tester,
    'map.count',
    matches(RegExp(r'Observations : \d{3}')),
    timeout: const Duration(seconds: 25),
  );
}

class QaApi {
  QaApi({String? baseUrl}) : baseUrl = baseUrl ?? _apiUrl;

  final String baseUrl;
  String? _token;

  Future<T> _real<T>(WidgetTester tester, Future<T> Function() body) async {
    final result = await tester.runAsync(body);
    return result as T;
  }

  Future<void> login(
    WidgetTester tester,
    String email, {
    String password = qaPassword,
  }) async {
    final body = await post(tester, '/api/v1/auth/login', {
      'email': email,
      'password': password,
    }, authenticated: false);
    _token = (body as Map<String, dynamic>)['access_token'] as String;
    _email = email;
    _password = password;
  }

  String? _email;
  String _password = qaPassword;

  Future<(int, List<int>)> _send(
    String method,
    String path, {
    Object? json,
    bool authenticated = true,
  }) async {
    final client = HttpClient();
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      if (authenticated && _token != null) {
        request.headers.set('authorization', 'Bearer $_token');
      }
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
    if (status == 401 && authenticated && _email != null) {
      await login(tester, _email!, password: _password);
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
    if (status == 401 && _email != null) {
      await login(tester, _email!, password: _password);
      (status, bytes) = await _real(tester, () => _send('GET', path));
    }
    if (status >= 400) throw TestFailure('GET $path -> $status');
    return Uint8List.fromList(bytes);
  }
}

Future<LatLng> pointOnServer(WidgetTester tester, String email, String path) async {
  final api = QaApi();
  await api.login(tester, email);
  final body = await api.get(tester, path) as Map<String, dynamic>;
  return LatLng((body['lat'] as num).toDouble(), (body['lon'] as num).toDouble());
}

Map<String, String> loadIds() {
  final file = File('${Directory.current.path}/../qa/seed/ids.json');
  final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return raw.map((k, v) => MapEntry(k, v as String));
}
