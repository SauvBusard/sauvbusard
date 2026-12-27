import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import 'admin_models.dart';

class AdminRepository {
  AdminRepository(this._api);

  final ApiClient _api;

  Future<int> pendingCount() => _api.get(
    '/admin/summary',
    (d) => ((d as Map<String, dynamic>)['pending_count'] as num?)?.toInt() ?? 0,
  );

  Future<AdminUserPage> users({
    String? status,
    String? query,
    String? cursor,
    int limit = 50,
  }) => _api.get(
    '/admin/users',
    (d) => AdminUserPage.fromJson(d as Map<String, dynamic>),
    query: {
      'status': ?status,
      if (query != null && query.isNotEmpty) 'q': query,
      'cursor': ?cursor,
      'limit': limit,
    },
  );

  Future<AdminUser> user(String id) => _api.get(
    '/admin/users/$id',
    (d) => AdminUser.fromJson(d as Map<String, dynamic>),
  );

  Future<AdminUser> setStatus(String id, String status, {String? reason, String? role}) => _api.put(
    '/admin/users/$id/status',
    (d) => AdminUser.fromJson(d as Map<String, dynamic>),
    body: {'status': status, 'reason': (reason == null || reason.isEmpty) ? null : reason, 'role': ?role},
  );

  Future<AdminUser> verifyCard(String id) => _api.post(
    '/admin/users/$id/membership-card/verify',
    (d) => AdminUser.fromJson(d as Map<String, dynamic>),
  );

  Future<void> setRole(String id, {required String role, required List<String> sectorIds}) =>
      _api.put(
        '/admin/users/$id/role',
        (_) {},
        body: {'role': role, 'sector_ids': ?(role != 'observer' ? sectorIds : null)},
      );

  Future<List<AdminSector>> sectors() => _api.get('/sectors', (d) {
    final features = (d as Map<String, dynamic>)['features'] as List<dynamic>? ?? const [];
    return [
      for (final f in features)
        AdminSector(
          id: (f as Map<String, dynamic>)['id'] as String,
          name: ((f['properties'] as Map<String, dynamic>?)?['name'] as String?) ?? '',
        ),
    ];
  });

  Future<AdminReportPage> reports({String status = 'open', String? cursor, int limit = 50}) =>
      _api.get(
        '/admin/reports',
        (d) => AdminReportPage.fromJson(d as Map<String, dynamic>),
        query: {'status': status, 'cursor': ?cursor, 'limit': limit},
      );

  Future<AdminReportGroup> resolveReports(
    AdminReportGroup group, {
    required String decision,
    required String reason,
    String? note,
  }) => _api.post(
    '/admin/reports/resolve',
    (d) => AdminReportGroup.fromJson(d as Map<String, dynamic>),
    body: {
      'target_type': group.targetType,
      'target_id': group.targetId,
      'decision': decision,
      'reason': reason,
      'note': (note == null || note.isEmpty) ? null : note,
    },
  );

  Future<Uint8List> membershipCard(String id) =>
      _api.getMembershipCardBytes('/admin/users/$id/membership-card');
}

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(ref.watch(apiClientProvider)),
);

class AdminRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final adminRevisionProvider = NotifierProvider<AdminRevision, int>(AdminRevision.new);
