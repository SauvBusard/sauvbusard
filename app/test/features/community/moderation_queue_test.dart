import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/features/community/moderation.dart';

import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

const _bruno = '018f3333-0000-7000-8000-000000000001';

ProviderContainer _container(AppDatabase db, FakeHandler handler, FakeAdapter adapter) {
  final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
  final container = ProviderContainer(
    overrides: [...testOverrides(db), dioProvider.overrideWithValue(dio)],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _pump() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  test('offline reports and blocks survive a restart and are sent afterwards', () async {
    final offline = FakeAdapter(
      (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError),
    );
    final first = _container(db, (o) async => (status: 200, body: null), offline);
    final notifier = first.read(blocksProvider.notifier);
    expect(
      await notifier.report(target: ReportTarget.user, targetId: _bruno, reason: 'spam'),
      ReportOutcome.queued,
    );
    expect(await notifier.block(_bruno, 'obs_bruno'), BlockOutcome.queued);
    final stored = await first.read(kvDaoProvider).pref(pendingModerationPref);
    expect(stored, isNotNull);
    expect(stored, contains('"spam"'));
    first.dispose();

    final online = FakeAdapter((o) async => (status: 200, body: o.path.endsWith('/me/blocks') ? [] : {}));
    final second = _container(db, (o) async => (status: 200, body: {}), online);
    second.read(blocksProvider);
    await _pump();

    expect(online.requests.where((r) => r.method == 'POST' && r.path.endsWith('/reports')), hasLength(1));
    expect(online.requests.where((r) => r.method == 'PUT' && r.path.endsWith('/me/blocks/$_bruno')), hasLength(1));
    expect(await second.read(kvDaoProvider).pref(pendingModerationPref), isNull);
  });

  test('the persisted queue is bounded', () async {
    final offline = FakeAdapter(
      (o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError),
    );
    final container = _container(db, (o) async => (status: 200, body: null), offline);
    final notifier = container.read(blocksProvider.notifier);
    for (var i = 0; i < 60; i++) {
      await notifier.report(target: ReportTarget.user, targetId: '$i', reason: 'spam');
    }
    final stored = await container.read(kvDaoProvider).pref(pendingModerationPref);
    expect('"target_id"'.allMatches(stored!).length, 50);
  });

  test('a retried report keeps its client id and is delivered once', () async {
    var reachable = false;
    final adapter = FakeAdapter((o) async {
      if (!reachable) {
        throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
      }
      return (status: 200, body: o.path.endsWith('/me/blocks') ? [] : {});
    });
    final container = _container(db, (o) async => (status: 200, body: null), adapter);
    final notifier = container.read(blocksProvider.notifier);
    expect(
      await notifier.report(target: ReportTarget.photo, targetId: _bruno, reason: 'spam'),
      ReportOutcome.queued,
    );
    await notifier.flush();
    reachable = true;
    await Future.wait([notifier.flush(), notifier.flush(), notifier.flush()]);
    await notifier.flush();

    final posts = adapter.requests.where((r) => r.method == 'POST' && r.path.endsWith('/reports'));
    final ids = {for (final r in posts) (r.data as Map)['id']};
    expect(ids, hasLength(1));
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-7').hasMatch(ids.single as String), isTrue);
    expect(posts.length, 4);
    expect(await container.read(kvDaoProvider).pref(pendingModerationPref), isNull);
  });

  test('a flush requested while another one is failing offline is not lost', () async {
    var mode = 'offline';
    var delivered = 0;
    final gate = Completer<void>();
    final adapter = FakeAdapter((o) async {
      if (mode != 'online') {
        if (mode == 'gated') await gate.future;
        throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
      }
      if (o.method == 'POST' && o.path.endsWith('/reports')) delivered++;
      return (status: 200, body: o.path.endsWith('/me/blocks') ? [] : {});
    });
    final container = _container(db, (o) async => (status: 200, body: null), adapter);
    final notifier = container.read(blocksProvider.notifier);
    await _pump();
    expect(
      await notifier.report(target: ReportTarget.photo, targetId: _bruno, reason: 'spam'),
      ReportOutcome.queued,
    );
    mode = 'gated';
    final first = notifier.flush();
    await _pump();
    mode = 'online';
    await notifier.flush();
    gate.complete();
    await first;
    await _pump();

    expect(delivered, 1);
    expect(await container.read(kvDaoProvider).pref(pendingModerationPref), isNull);
  });
}
