import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/features/content_rules.dart';
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/nest_record.dart';
import 'package:sauvbusard/features/nests/nest_rules.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

Me _me(String id, {String role = 'observer', List<String> sectors = const [], bool mfa = false}) => Me(
      id: id,
      pseudonym: id,
      displayName: null,
      role: role,
      locale: 'fr',
      createdAt: null,
      coordinatorSectorIds: sectors,
      acceptedPrivacyPolicyVersion: '2026-12-01',
      consentRequired: false,
      mfaSession: mfa,
    );

NestRecord _nest({
  String status = 'suspected',
  String author = 'alice',
  String sector = 'north',
}) =>
    NestRecord({
      'id': 'n1',
      'species': 'pygargus',
      'status': status,
      'season_year': 2026,
      'author_id': author,
      'sector_id': sector,
      'lat': 48.7,
      'lon': 6.2,
    });

void main() {
  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));

  group('transitions', () {
    test('author follows the lifecycle graph', () {
      expect(
        allowedTransitions(_me('alice'), _nest()),
        ['located', 'failed'],
      );
      expect(
        allowedTransitions(_me('alice'), _nest(status: 'protected')),
        ['fledged', 'failed_protected'],
      );
      expect(allowedTransitions(_me('alice'), _nest(status: 'failed')), isEmpty);
      expect(
        allowedTransitions(_me('alice'), _nest(status: 'fledged_cleared')),
        isEmpty,
      );
    });

    test('sector responsible and admin may set any other status', () {
      final coordinator = _me('chloe', role: 'confirmed_observer', sectors: ['north']);
      expect(
        allowedTransitions(coordinator, _nest(author: 'bruno', status: 'protected')),
        containsAll(['failed', 'suspected', 'fledged_cleared']),
      );
      expect(
        allowedTransitions(coordinator, _nest(author: 'bruno', status: 'protected')),
        isNot(contains('protected')),
      );
      expect(
        allowedTransitions(_me('dan', role: 'admin', mfa: true), _nest(author: 'bruno')),
        hasLength(7),
      );
    });

    test('an admin edits anyone\'s nest only with a 2FA session', () {
      expect(canEditNest(_me('dan', role: 'admin', mfa: true), _nest(author: 'bruno')), isTrue);
      expect(canEditNest(_me('dan', role: 'admin'), _nest(author: 'bruno')), isFalse);
      expect(canEditAnyContent(_me('dan', role: 'admin', mfa: true)), isTrue);
      expect(canEditAnyContent(_me('dan', role: 'admin')), isFalse);
      expect(canEditAnyContent(_me('chloe', role: 'confirmed_observer', sectors: ['north'], mfa: true)), isFalse);
      expect(canEditAnyContent(_me('emma', role: 'data_manager', mfa: true)), isTrue);
      expect(canEditAnyContent(null), isFalse);
    });

    test('a content manager needs the 2FA session to edit foreign nests', () {
      final nest = _nest(author: 'bruno');
      expect(canEditNest(_me('emma', role: 'data_manager', mfa: true), nest), isTrue);
      expect(canEditNest(_me('emma', role: 'data_manager'), nest), isFalse);
      expect(canEditNest(_me('dan', role: 'admin'), nest), isFalse);
    });

    test('a legacy coordinator keeps only its sector rights', () {
      expect(canEditNest(_me('old', role: 'coordinator', mfa: true), _nest(author: 'bruno')), isFalse);
      expect(canEditNest(_me('old', role: 'coordinator', sectors: ['north'], mfa: true), _nest(author: 'bruno')), isTrue);
    });

    test('sector rights need no 2FA but never apply to an observer', () {
      final nest = _nest(author: 'bruno');
      expect(canEditNest(_me('emma', role: 'data_manager', sectors: ['north']), nest), isTrue);
      expect(canEditNest(_me('obs', sectors: ['north']), nest), isFalse);
    });

    test('other users have no transition nor edit, the author has', () {
      expect(allowedTransitions(_me('alice'), _nest(author: 'bruno')), isEmpty);
      expect(canEditNest(_me('alice'), _nest(author: 'bruno')), isFalse);
      final outside = _me('chloe', role: 'confirmed_observer', sectors: ['south']);
      expect(canEditNest(outside, _nest(author: 'bruno')), isFalse);
      expect(canEditNest(_me('alice'), _nest()), isTrue);
      expect(canEditNest(null, _nest()), isFalse);
    });
  });

  group('draft', () {
    NestDraft draft() => NestDraft(id: 'n1', seasonYear: 2026)
      ..lat = 48.7
      ..lon = 6.2;

    test('valid by default with a position', () {
      expect(draft().errors(), isEmpty);
      expect(draft().warnings(), isEmpty);
    });

    test('position is required', () {
      expect(NestDraft(id: 'x', seasonYear: 2026).errors(), isNotEmpty);
    });

    test('invalid INSEE code and numbers are blocking', () {
      final d = draft()
        ..communeInsee = '5452'
        ..eggsCount = '-1'
        ..chicksMax = 'abc';
      expect(d.errors(), hasLength(3));
      d
        ..communeInsee = '2A004'
        ..eggsCount = '4'
        ..chicksMax = '3';
      expect(d.errors(), isEmpty);
    });

    test('moves are totalled and limited to six', () {
      final d = draft()..moves = ['15', '20'];
      expect(d.movesTotal, 35);
      d.moves = List.filled(7, '1');
      expect(d.errors(), isNotEmpty);
    });

    test('fledged total sums both columns with nulls as zero', () {
      final d = draft();
      expect(d.fledgedTotal, isNull);
      d.fledgedBeforeHarvest = '2';
      expect(d.fledgedTotal, 2);
      d.fledgedAfterHarvest = '1';
      expect(d.fledgedTotal, 3);
    });

    test('unusual values warn without blocking', () {
      final d = draft()..eggsCount = '12';
      expect(d.errors(), isEmpty);
      expect(d.warnings(), isNotEmpty);
      d
        ..eggsCount = '4'
        ..chicksMax = '5';
      expect(d.warnings(), hasLength(1));
    });

    test('round trip through a record keeps the editable fields', () {
      final record = NestRecord({
        ..._nest().json,
        'harvest_precision': 'before',
        'protection_moves': [15, 20],
        'eggs_count': 4,
        'farmer_contact': 'Agriculteur Fictif',
        'habitat': 'BLE',
      });
      final d = NestDraft.fromRecord(record);
      expect(d.harvestPrecision, 'before');
      expect(d.moves, ['15', '20']);
      expect(d.eggsCount, '4');
      expect(d.farmerContact, 'Agriculteur Fictif');
      expect(d.habitat, 'BLE');
      expect(d.hasLocation, isTrue);
    });
  });
}
