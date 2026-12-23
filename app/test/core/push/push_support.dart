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

class PushServer {
  final Map<String, Map<String, Object?>> devices = {};
  final List<String> log = [];
  int _next = 0;
  ({int status, String code})? failPost;

  Future<({int status, Object? body})> handle(RequestOptions options) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    log.add('${options.method} $path');
    if (options.method == 'GET' && path == '/me') {
      return (status: 200, body: adminUser.toJson());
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
    return (status: 204, body: null);
  }
}
