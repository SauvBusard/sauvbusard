import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sauvbusard/bootstrap.dart';

const qaPassword = 'Busard-QA-2026!';
const _apiUrl = String.fromEnvironment(
  'BUSARD_API_URL',
  defaultValue: 'http://127.0.0.1:8787',
);
const waitTimeout = Duration(seconds: 10);

IntegrationTestWidgetsFlutterBinding initBinding() =>
    IntegrationTestWidgetsFlutterBinding.ensureInitialized();

Finder byQa(String key) => find.byKey(ValueKey<String>(key));

Future<void> launchApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
}) async {
  await runBusard(config: AppConfig.fromEnvironment(), overrides: overrides);
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = waitTimeout,
}) async {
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
  Duration timeout = waitTimeout,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
  }
  throw TestFailure(
    'Timeout after ${timeout.inSeconds}s waiting for $finder to disappear',
  );
}

Future<void> tapQa(WidgetTester tester, String key) async {
  await waitFor(tester, byQa(key));
  await tester.tap(byQa(key));
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> enterQa(WidgetTester tester, String key, String text) async {
  await waitFor(tester, byQa(key));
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
  }

  Future<(int, List<int>)> _send(
    String method,
    String path, {
    Object? json,
    bool authenticated = true,
  }) async {
    final client = HttpClient();
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      if (authenticated && _token != null)
        request.headers.set('authorization', 'Bearer $_token');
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
    final (status, bytes) = await _real(
      tester,
      () => _send(method, path, json: json, authenticated: authenticated),
    );
    if (status >= 400)
      throw TestFailure('$method $path -> $status ${utf8.decode(bytes)}');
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

  Future<Uint8List> getBytes(WidgetTester tester, String path) async {
    final (status, bytes) = await _real(tester, () => _send('GET', path));
    if (status >= 400) throw TestFailure('GET $path -> $status');
    return Uint8List.fromList(bytes);
  }
}

Map<String, String> loadIds() {
  final file = File('${Directory.current.path}/../qa/seed/ids.json');
  final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return raw.map((k, v) => MapEntry(k, v as String));
}
