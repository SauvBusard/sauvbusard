import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';

import '../../features/auth/auth_support.dart';
import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

const _obsId = '018f1111-0000-7000-8000-0000000000aa';
final _t0 = DateTime.utc(2026, 12, 22, 8);

void main() {
  test('a policy version bump holds sync until consent, then queued observations go out', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    await db.into(db.observations).insert(
          ObservationsCompanion(
            id: const Value(_obsId),
            authorId: const Value('user-1'),
            createdAt: Value(_t0),
            updatedAt: Value(_t0),
            observedAt: Value(_t0),
            lat: const Value(48.68),
            lon: const Value(5.89),
            locationSource: const Value('gps'),
            species: const Value('pygargus'),
            sex: const Value('male'),
            breedingIndex: const Value(2),
            tagStatus: const Value('undefined'),
            melanistic: const Value(false),
            count: const Value(1),
            notes: const Value(''),
          ),
        );
    await db.into(db.outbox).insert(
          OutboxCompanion.insert(
            entity: 'observation',
            entityId: _obsId,
            queuedAt: _t0,
          ),
        );

    var accepted = false;
    String? sentVersion;
    final adapter = FakeAdapter((o) async {
      switch (o.path) {
        case '/reference':
          return ok({...referenceJson(), 'privacy_policy_version': '2026-12-23'});
        case '/me/consents':
          accepted = true;
          sentVersion = (o.data as Map<String, dynamic>)['privacy_policy_version'] as String;
          return ok({});
        case '/me':
          return ok({
            ...userJson(),
            'accepted_privacy_policy_version': accepted ? '2026-12-23' : '2026-12-22',
            'consent_required': !accepted,
          });
        case '/sync/push':
          return ok({'results': <Object>[]});
        case '/sync/pull':
          return ok({
            'observations': <Object>[],
            'nests': <Object>[],
            'nest_visits': <Object>[],
            'nest_chicks': <Object>[],
            'next_cursor': 'c1',
            'has_more': false,
          });
      }
      return problem(404, 'not_found');
    });
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(
          db,
          session: SessionSignedIn(userFrom(consentRequired: true)),
        ),
        dioProvider.overrideWithValue(
          buildDio('http://test/api/v1')..httpClientAdapter = adapter,
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(redirectFor(container.read(sessionProvider), '/map'), '/consent');
    expect(redirectFor(container.read(sessionProvider), '/stats'), '/consent');

    await container.read(syncServiceProvider).syncNow();
    expect(adapter.requests.where((r) => r.path.startsWith('/sync/')), isEmpty);
    expect(await db.outboxDao.count(), 1);

    await container.read(sessionProvider.notifier).acceptConsent();

    expect(sentVersion, '2026-12-23');
    final session = container.read(sessionProvider) as SessionSignedIn;
    expect(session.consentRequired, isFalse);
    expect(session.user.acceptedPrivacyPolicyVersion, '2026-12-23');
    expect(await db.outboxDao.count(), 1);
    expect(await db.select(db.observations).get(), hasLength(1));
    expect(redirectFor(session, '/map'), isNull);

    await container.read(syncServiceProvider).syncNow();
    expect(
      adapter.requests.where((r) => r.path == '/sync/push'),
      hasLength(1),
    );
  });
}
