import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/features/nests/nest_lifecycle.dart';
import 'package:sauvbusard/features/nests/nest_record.dart';

Me _me({String role = 'observer', List<String> sectors = const []}) => Me(
  id: 'me',
  email: 'a@example.test',
  pseudonym: 'obs_alice',
  displayName: null,
  role: role,
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: sectors,
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

NestRecord _nest({
  String author = 'me',
  String precision = 'exact',
  String? contact = 'Agriculteur Fictif',
  String? sector,
}) => NestRecord({
  'id': 'n1',
  'author_id': author,
  'location_precision': precision,
  'farmer_contact': contact,
  'sector_id': sector,
  'lat': 48.0,
  'lon': 6.0,
});

void main() {
  final now = DateTime.utc(2026, 6, 15);

  group('needsAction', () {
    test('final statuses never need action', () {
      expect(
        needsAction(status: 'failed', now: now, since: DateTime.utc(2026, 1, 1)),
        isFalse,
      );
      expect(
        needsAction(
          status: 'fledged_cleared',
          now: now,
          since: DateTime.utc(2026, 1, 1),
        ),
        isFalse,
      );
    });

    test('located and marked wait for a human action', () {
      expect(needsAction(status: 'located', now: now), isTrue);
      expect(needsAction(status: 'marked', now: now), isTrue);
    });

    test('a visit older than a week triggers the filter, a recent one does not', () {
      expect(
        needsAction(
          status: 'protected',
          now: now,
          lastVisit: DateTime.utc(2026, 6, 5),
        ),
        isTrue,
      );
      expect(
        needsAction(
          status: 'protected',
          now: now,
          lastVisit: DateTime.utc(2026, 6, 12),
        ),
        isFalse,
      );
    });

    test('without a visit the status date is the reference', () {
      expect(
        needsAction(status: 'suspected', now: now, since: DateTime.utc(2026, 6, 1)),
        isTrue,
      );
      expect(
        needsAction(status: 'suspected', now: now, since: DateTime.utc(2026, 6, 14)),
        isFalse,
      );
    });
  });

  test('filters split active, to do, done and all', () {
    expect(matchesFilter(NestFilter.active, 'protected', false), isTrue);
    expect(matchesFilter(NestFilter.active, 'failed', false), isFalse);
    expect(matchesFilter(NestFilter.todo, 'protected', false), isFalse);
    expect(matchesFilter(NestFilter.todo, 'located', true), isTrue);
    expect(matchesFilter(NestFilter.done, 'fledged_cleared', false), isTrue);
    expect(matchesFilter(NestFilter.done, 'suspected', false), isFalse);
    expect(matchesFilter(NestFilter.all, 'failed', false), isTrue);
  });

  group('naturalTransition', () {
    test('follows the normal path when allowed', () {
      expect(naturalTransition('suspected', ['located', 'failed']), 'located');
      expect(naturalTransition('marked', ['protected', 'fledged', 'failed']), 'protected');
      expect(naturalTransition('fledged', ['fledged_cleared']), 'fledged_cleared');
    });

    test('is null when the next step is not allowed or the nest is final', () {
      expect(naturalTransition('protected', ['failed_protected']), isNull);
      expect(naturalTransition('fledged_cleared', const []), isNull);
      expect(naturalTransition('failed_protected', ['failed']), 'failed');
    });
  });

  test('status dates keep the first time a status was reached', () {
    final history = [
      StatusEvent(id: '1', from: null, to: 'suspected', changedAt: DateTime.utc(2026, 6, 1)),
      StatusEvent(id: '2', from: 'suspected', to: 'located', changedAt: DateTime.utc(2026, 6, 5)),
      StatusEvent(id: '3', from: 'located', to: 'suspected', changedAt: DateTime.utc(2026, 6, 6)),
    ];
    expect(reachedDates(history)['suspected'], DateTime.utc(2026, 6, 1));
    expect(statusSince(history, 'suspected'), DateTime.utc(2026, 6, 6));
  });

  group('farmer contact visibility', () {
    test('the author sees the contact of an exact nest', () {
      expect(canSeeFarmerContact(_me(), _nest()), isTrue);
    });

    test('another observer never sees it', () {
      expect(canSeeFarmerContact(_me(), _nest(author: 'other')), isFalse);
    });

    test('a coordinator sees it only in their own sector', () {
      final nest = _nest(author: 'other', sector: 's1');
      expect(canSeeFarmerContact(_me(role: 'coordinator', sectors: ['s1']), nest), isTrue);
      expect(canSeeFarmerContact(_me(role: 'coordinator', sectors: ['s2']), nest), isFalse);
    });

    test('a blurred nest never exposes it, even to its author', () {
      expect(canSeeFarmerContact(_me(), _nest(precision: 'blurred')), isFalse);
    });

    test('no contact, no visibility; signed out sees nothing', () {
      expect(canSeeFarmerContact(_me(), _nest(contact: null)), isFalse);
      expect(canSeeFarmerContact(null, _nest()), isFalse);
    });
  });
}
