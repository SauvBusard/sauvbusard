import 'package:dio/dio.dart';
import 'package:sauvbusard/core/api/models.dart';

import '../../features/settings/settings_support.dart' show adminUser, problem;

export '../../features/settings/settings_support.dart' show adminUser;

const observerAdminId = Me(
  id: '018f0000-0000-7000-8000-0000000000ad',
  pseudonym: 'admin_dan',
  displayName: null,
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

const pendingMember = Me(
  id: '018f0000-0000-7000-8000-0000000000b1',
  pseudonym: 'obs_attente',
  displayName: null,
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
  status: AccountStatus.pending,
);

class PushServer {
  final Map<String, Map<String, Object?>> devices = {};
  final List<String> log = [];
  int _next = 0;
  ({int status, String code})? failPost;
  bool admin = true;
  Me me = adminUser;
  bool failPrefs = false;
  String testOutcome = 'delivered';
  String? testReason;
  bool testRateLimited = false;
  final Map<String, bool> prefs = {'registrations': true, 'messages': true};
  final List<Map<String, Object?>> inbox = [];
  final List<Map<String, Object?>> sent = [];
  final List<Map<String, Object?>> posted = [];
  ({int status, String code})? failSend;
  int previewAccounts = 12;
  int previewDevices = 7;

  Future<({int status, Object? body})> handle(RequestOptions options) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    log.add('${options.method} $path');
    if (options.method == 'GET' && path == '/me') {
      return (status: 200, body: me.toJson());
    }
    if (options.method == 'POST' && path == '/me/push-devices') {
      final fail = failPost;
      if (fail != null) return (status: fail.status, body: problem(fail.status, fail.code));
      final data = options.data as Map;
      final existing = devices.entries.where((e) => e.value['token'] == data['token']);
      final id = existing.isEmpty ? 'dev-${_next++}' : existing.first.key;
      devices[id] = {'platform': data['platform'], 'token': data['token']};
      return (
        status: existing.isEmpty ? 201 : 200,
        body: {
          'id': id,
          'platform': data['platform'],
          'created_at': '2026-12-23T10:00:00Z',
          'last_used_at': '2026-12-23T10:00:00Z',
        },
      );
    }
    if (options.method == 'DELETE' && path.startsWith('/me/push-devices/')) {
      final removed = devices.remove(path.split('/').last);
      return removed == null
          ? (status: 404, body: problem(404, 'not_found'))
          : (status: 204, body: null);
    }
    if (path == '/me/notification-preferences') {
      if (failPrefs) return (status: 503, body: problem(503, 'internal'));
      if (options.method == 'PATCH') {
        for (final e in (options.data as Map).entries) {
          prefs[e.key as String] = e.value as bool;
        }
      }
      return (status: 200, body: {if (admin) 'registrations': prefs['registrations'], 'messages': prefs['messages']});
    }
    if (options.method == 'POST' && path == '/me/push-devices/test') {
      if (testRateLimited) return (status: 429, body: problem(429, 'rate_limited'));
      if (devices.isEmpty) return (status: 409, body: problem(409, 'no_push_device'));
      return (
        status: 200,
        body: {
          'results': [
            for (final id in devices.keys)
              {'device_id': id, 'platform': 'fcm', 'outcome': testOutcome, 'reason': testReason},
          ],
        },
      );
    }
    if (options.method == 'GET' && path == '/me/notifications') {
      return (status: 200, body: {'items': inbox});
    }
    if (options.method == 'GET' && path.startsWith('/me/notifications/')) {
      final id = path.split('/').last;
      final found = inbox.where((m) => m['id'] == id);
      return found.isEmpty
          ? (status: 404, body: problem(404, 'not_found'))
          : (status: 200, body: found.first);
    }
    if (options.method == 'GET' && path == '/admin/notifications') {
      return (status: 200, body: {'items': sent, 'next_cursor': null});
    }
    if (options.method == 'POST' && path == '/admin/notifications/preview') {
      posted.add(Map<String, Object?>.from(options.data as Map));
      return (
        status: 200,
        body: {'targeted_accounts': previewAccounts, 'devices_targeted': previewDevices},
      );
    }
    if (options.method == 'POST' && path == '/admin/notifications') {
      final fail = failSend;
      final data = Map<String, Object?>.from(options.data as Map);
      posted.add(data);
      if (fail != null) return (status: fail.status, body: problem(fail.status, fail.code));
      final existing = sent.where((m) => m['id'] == data['id']);
      if (existing.isNotEmpty) return (status: 200, body: existing.first);
      final row = {
        'id': data['id'],
        'title': data['title'],
        'body': data['body'],
        'audience': data['audience'],
        'grades': data['grades'] ?? <String>[],
        'author_id': adminUser.id,
        'author_pseudonym': 'admin_dan',
        'created_at': '2026-12-25T09:00:00Z',
        'status': 'sending',
        'targeted_accounts': previewAccounts,
        'devices_targeted': previewDevices,
        'devices_delivered': 0,
        'devices_failed': 0,
        'completed_at': null,
      };
      sent.insert(0, row);
      return (status: 202, body: row);
    }
    return (status: 204, body: null);
  }
}
