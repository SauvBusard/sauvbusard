import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/features/history/history_screen.dart';
import 'package:sauvbusard/features/history/history_keys.dart';
import 'package:sauvbusard/features/observations/observations_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../observations/obs_test_support.dart';

const _obsId = '018f5555-0000-7000-8000-000000000001';
const _nestId = '018f5555-0000-7000-8000-000000000002';

Map<String, Object?> _version(
  int n, {
  required String kind,
  required String label,
  required String summary,
  String? actor = 'obs_alice',
  String via = 'app',
  String? reason,
  required DateTime at,
}) => {
  'entity_type': 'observation',
  'entity_id': _obsId,
  'version': n,
  'kind': kind,
  'label': label,
  'summary': summary,
  'created_at': at.toUtc().toIso8601String(),
  'actor_id': null,
  'actor_pseudonym': actor,
  'actor_role': 'observer',
  'via': via,
  'reason': reason,
  'reverted_to': null,
  'batch_id': null,
  'changes': <Object?>[],
};

Map<String, Object?> _list() => {
  'entity_type': 'observation',
  'entity_id': _obsId,
  'current_version': 3,
  'can_revert': false,
  'items': [
    _version(
      1,
      kind: 'initial',
      label: 'État initial',
      summary: '',
      actor: null,
      via: 'system',
      at: DateTime.utc(2026, 6, 14, 8),
    ),
    _version(
      3,
      kind: 'update',
      label: 'Modification',
      summary: 'Effectif : 1 → 3',
      via: 'web',
      reason: 'Erreur de saisie',
      at: DateTime.utc(2026, 6, 16, 9),
    ),
    _version(
      2,
      kind: 'update',
      label: 'Modification',
      summary: 'Indice : 2 → 3',
      actor: null,
      via: 'token',
      at: DateTime.utc(2026, 6, 15, 9),
    ),
  ],
};

class _Server {
  bool offline = false;
  int? failWith;
  final log = <String>[];

  Future<({int status, Object? body})> handle(RequestOptions options) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    log.add('${options.method} $path');
    if (path.endsWith('/versions')) {
      if (offline) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      }
      final status = failWith;
      if (status != null) {
        return (
          status: status,
          body: {
            'type': 'about:blank',
            'title': 'x',
            'status': status,
            'code': status == 403 ? 'forbidden' : 'internal',
          },
        );
      }
      return (status: 200, body: _list());
    }
    return (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
  }
}

void main() {
  test('history opens for its author, a sector responsible and data managers', () {
    Me as(String role, {List<String> sectors = const []}) => Me(
      id: testUser.id,
      pseudonym: testUser.pseudonym,
      displayName: null,
      role: role,
      locale: 'fr',
      createdAt: null,
      coordinatorSectorIds: sectors,
      acceptedPrivacyPolicyVersion: '2026-12-01',
      consentRequired: false,
    );
    const other = '018f0000-0000-7000-8000-0000000000ff';
    expect(canOpenHistory(as('observer'), testUser.id), isTrue);
    expect(canOpenHistory(as('confirmed_observer'), other), isFalse);
    expect(canOpenHistory(as('confirmed_observer', sectors: ['s-1']), other), isTrue);
    expect(canOpenHistory(as('data_manager'), other), isTrue);
    expect(canOpenHistory(as('admin'), other), isTrue);
    expect(canOpenHistory(null, other), isFalse);
  });

  late AppDatabase db;
  late _Server server;

  setUp(() {
    db = memoryDatabase();
    server = _Server();
  });
  tearDown(() => db.close());

  Future<FeatureApp> openHistory(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, server.handle);
    await app.open(tester, '/observations/$_obsId/history');
    return app;
  }

  testWidgets('lists the versions newest first with who, how and what', (
    tester,
  ) async {
    await openHistory(tester);

    expect(qa(HistoryKeys.screen), findsOneWidget);
    expect(server.log, contains('GET /observations/$_obsId/versions'));
    final tops = [
      for (final n in [3, 2, 1]) tester.getTopLeft(qa(HistoryKeys.item(n))).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(find.text('État initial'), findsOneWidget);
    expect(find.text('Effectif : 1 → 3'), findsOneWidget);
    expect(find.text('Motif : Erreur de saisie'), findsOneWidget);
    expect(find.textContaining('obs_alice · via le site · '), findsOneWidget);
    expect(find.textContaining('un membre · via un jeton · '), findsOneWidget);
    expect(find.textContaining('un membre · automatique · '), findsOneWidget);
    expect(find.textContaining('Revenir'), findsNothing);
    expect(find.textContaining('Restaurer'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('offline shows the message and retry reloads the list', (
    tester,
  ) async {
    server.offline = true;
    await openHistory(tester);

    expect(qa(HistoryKeys.offline), findsOneWidget);
    expect(find.text('Historique disponible en ligne seulement.'), findsOneWidget);
    expect(qa(HistoryKeys.item(1)), findsNothing);

    server.offline = false;
    await tester.tap(qa(HistoryKeys.retry));
    await settle(tester);
    expect(qa(HistoryKeys.offline), findsNothing);
    expect(qa(HistoryKeys.item(3)), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('403 shows a clear message without a version list', (tester) async {
    server.failWith = 403;
    await openHistory(tester);

    expect(qa(HistoryKeys.forbidden), findsOneWidget);
    expect(
      find.text("Vous n'avez pas accès à l'historique de cet élément."),
      findsOneWidget,
    );
    expect(qa(HistoryKeys.item(1)), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('a server error offers a retry', (tester) async {
    server.failWith = 500;
    await openHistory(tester);

    expect(qa(HistoryKeys.error), findsOneWidget);
    expect(qa(HistoryKeys.retry), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the entry point is hidden while the observation is unsent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await db.observationsDao.saveLocal(
      observationRow(_obsId),
      now: DateTime.utc(2026, 6, 15, 8),
    );
    final app = FeatureApp(db, server.handle);
    await app.open(tester, '/observations/$_obsId');
    expect(qa(ObservationsKeys.detailScreen), findsOneWidget);
    expect(qa(HistoryKeys.open), findsNothing);

    await db.outboxDao.remove(OutboxEntity.observation, _obsId);
    await settle(tester);
    expect(qa(HistoryKeys.open), findsOneWidget);

    await tester.tap(qa(HistoryKeys.open));
    await settle(tester);
    expect(qa(HistoryKeys.screen), findsOneWidget);
    expect(qa(HistoryKeys.item(2)), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('nest history uses the nests endpoint', (tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, server.handle);
    await app.open(tester, '/nests/$_nestId/history');
    expect(server.log, contains('GET /nests/$_nestId/versions'));
    expect(qa(HistoryKeys.item(1)), findsOneWidget);
    await disposeApp(tester);
  });
}
