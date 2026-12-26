import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';

import '../../support/feature_app.dart';
import '../settings/settings_support.dart' show problem;

const adminMfa = Me(
  id: '018f0000-0000-7000-8000-0000000000ad',
  pseudonym: 'admin_dan',
  displayName: null,
  role: 'admin',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
  totpEnabled: true,
  mfaSession: true,
);

const adminNoMfa = Me(
  id: '018f0000-0000-7000-8000-0000000000ad',
  pseudonym: 'admin_dan',
  displayName: null,
  role: 'admin',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

Map<String, Object?> cardOf(String state, {bool stored = true, String? verifiedBy}) => {
  'state': state,
  'submitted_at': state == 'missing' ? null : '2026-12-20T09:00:00Z',
  'resubmit_reason': state == 'requested' ? 'unreadable' : null,
  'requested_at': state == 'requested' ? '2026-12-21T09:00:00Z' : null,
  'verified_at': state == 'verified' ? '2026-12-21T09:00:00Z' : null,
  'verified_by_pseudonym': verifiedBy,
  'file_stored': stored,
};

Map<String, Object?> userOf(
  String id,
  String pseudonym, {
  String status = 'pending',
  String role = 'observer',
  String card = 'submitted',
  String? note,
  String? reason,
  bool stored = true,
  String? firstName,
  String? lastName,
  String? email,
  String? resubmittedAt,
}) => {
  'id': id,
  'pseudonym': pseudonym,
  'display_name': null,
  'first_name': firstName,
  'last_name': lastName,
  'email': email,
  'resubmitted_at': resubmittedAt,
  'role': role,
  'status': status,
  'status_reason': reason,
  'registration_note': note,
  'created_at': '2026-12-10T09:00:00Z',
  'status_changed_at': null,
  'last_seen_at': '2026-12-22T09:00:00Z',
  'last_sync_at': null,
  'observation_count': 3,
  'nest_count': 1,
  'media_bytes': 0,
  'totp_enabled': false,
  'coordinator_sector_ids': <String>[],
  'deletion_due_at': null,
  'membership_card': cardOf(card, stored: stored && card != 'missing', verifiedBy: card == 'verified' ? 'admin_dan' : null),
};

final cardBytes = Uint8List.fromList(const [
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4,
  0x89, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0xf0,
  0x1f, 0x00, 0x05, 0x00, 0x01, 0xff, 0x89, 0x99, 0x3d, 0x1d, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
  0x4e, 0x44, 0xae, 0x42, 0x60, 0x82,
]);

class AdminServer {
  AdminServer() {
    users = [
      userOf(
        'u-pending-1',
        'obs_attente',
        note: 'Bénévole fictif du groupe local',
        firstName: 'Alice',
        lastName: 'Fictive',
        email: 'alice@example.test',
        resubmittedAt: '2026-12-21T09:00:00Z',
      ),
      userOf('u-pending-2', 'obs_sans_carte', card: 'missing'),
      userOf('u-active', 'obs_alice', status: 'active', card: 'verified'),
      userOf('u-suspended', 'obs_suspendu', status: 'suspended', reason: 'Test'),
      userOf('u-coord', 'coord_chloe', status: 'active', role: 'confirmed_observer', card: 'not_required'),
    ];
  }

  late List<Map<String, Object?>> users;
  final List<String> log = [];
  final List<Object?> bodies = [];
  bool offline = false;
  bool mfaRefused = false;
  bool cardRequired = true;
  String? failStatus;
  String? nextCursor;

  Map<String, Object?>? find(String id) =>
      users.cast<Map<String, Object?>?>().firstWhere((u) => u!['id'] == id, orElse: () => null);

  Future<({int status, Object? body})> handle(RequestOptions options) async {
    final method = options.method;
    final path = options.uri.path.replaceFirst('/api/v1', '');
    log.add('$method $path');
    bodies.add(options.data);
    if (offline) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    if (path.startsWith('/admin') && mfaRefused) {
      return (status: 403, body: problem(403, 'mfa_enrolment_required'));
    }
    final q = options.uri.queryParameters;
    if (method == 'GET' && path == '/reference') {
      return (status: 200, body: {'membership_card': {'required': cardRequired}});
    }
    if (method == 'GET' && path == '/admin/summary') {
      return (
        status: 200,
        body: {'pending_count': users.where((u) => u['status'] == 'pending').length},
      );
    }
    if (method == 'GET' && path == '/admin/users') {
      var rows = users.where((u) {
        if (q['status'] != null && u['status'] != q['status']) return false;
        final search = q['q']?.toLowerCase();
        if (search != null && !(u['pseudonym'] as String).contains(search)) return false;
        return true;
      }).toList();
      if (q['cursor'] != null) rows = <Map<String, Object?>>[];
      return (status: 200, body: {'items': rows, 'next_cursor': q['cursor'] == null ? nextCursor : null});
    }
    final match = RegExp(r'^/admin/users/([^/]+)(/.*)?$').firstMatch(path);
    if (match != null) {
      final id = match.group(1)!;
      final tail = match.group(2) ?? '';
      final user = find(id);
      if (user == null) return (status: 404, body: problem(404, 'not_found'));
      switch ((method, tail)) {
        case ('GET', ''):
          return (status: 200, body: user);
        case ('GET', '/membership-card'):
          return user['membership_card'] is Map && (user['membership_card'] as Map)['file_stored'] == true
              ? (status: 200, body: cardBytes)
              : (status: 404, body: problem(404, 'not_found'));
        case ('PUT', '/status'):
          if (failStatus != null) return (status: 409, body: problem(409, failStatus!));
          final data = options.data as Map;
          user['status'] = data['status'];
          user['status_reason'] = data['reason'];
          if (data['role'] != null) user['role'] = data['role'];
          return (status: 200, body: user);
        case ('PUT', '/role'):
          final data = options.data as Map;
          user['role'] = data['role'];
          user['coordinator_sector_ids'] = data['role'] == 'observer' ? <String>[] : data['sector_ids'];
          return (status: 204, body: null);
        case ('POST', '/membership-card/verify'):
          user['membership_card'] = cardOf('verified', verifiedBy: 'admin_dan');
          return (status: 200, body: user);
      }
    }
    if (method == 'GET' && path == '/sectors') {
      return (
        status: 200,
        body: {
          'type': 'FeatureCollection',
          'features': [
            {'id': 's-nord', 'properties': {'name': 'Secteur Nord'}},
            {'id': 's-sud', 'properties': {'name': 'Secteur Sud'}},
          ],
        },
      );
    }
    return (status: 200, body: {});
  }

  int count(String call) => log.where((l) => l == call).length;
}

Future<void> tall(WidgetTester tester, {double width = 412, double height = 1800}) async {
  await tester.binding.setSurfaceSize(Size(width, height));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(qa(key));
  await tester.pump();
  await tester.tap(qa(key));
  await settle(tester);
}
