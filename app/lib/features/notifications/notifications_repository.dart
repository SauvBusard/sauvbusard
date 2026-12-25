import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import 'notifications_models.dart';

class NotificationsRepository {
  NotificationsRepository(this._api);

  final ApiClient _api;

  Future<NotificationPreferences> preferences() => _api.get(
    '/me/notification-preferences',
    (d) => NotificationPreferences.fromJson(d as Map<String, dynamic>),
  );

  Future<NotificationPreferences> setPreferences(Map<String, bool> patch) => _api.patch(
    '/me/notification-preferences',
    (d) => NotificationPreferences.fromJson(d as Map<String, dynamic>),
    body: patch,
  );

  Future<List<MemberNotification>> mine({int limit = 50}) => _api.get(
    '/me/notifications',
    (d) => [
      for (final i in ((d as Map<String, dynamic>)['items'] as List<dynamic>? ?? const []))
        MemberNotification.fromJson(i as Map<String, dynamic>),
    ],
    query: {'limit': limit},
  );

  Future<MemberNotification> one(String id) => _api.get(
    '/me/notifications/$id',
    (d) => MemberNotification.fromJson(d as Map<String, dynamic>),
  );

  Future<AdminNotificationPage> sent({String? cursor, int limit = 30}) => _api.get(
    '/admin/notifications',
    (d) => AdminNotificationPage.fromJson(d as Map<String, dynamic>),
    query: {'cursor': ?cursor, 'limit': limit},
  );

  Future<NotificationPreview> preview({required List<String> grades}) => _api.post(
    '/admin/notifications/preview',
    (d) => NotificationPreview.fromJson(d as Map<String, dynamic>),
    body: _audience(grades),
  );

  Future<AdminNotification> send({
    required String id,
    required String title,
    required String body,
    required List<String> grades,
  }) => _api.post(
    '/admin/notifications',
    (d) => AdminNotification.fromJson(d as Map<String, dynamic>),
    body: {'id': id, 'title': title, 'body': body, ..._audience(grades)},
  );

  Map<String, dynamic> _audience(List<String> grades) =>
      grades.isEmpty ? {'audience': 'all'} : {'audience': 'grades', 'grades': grades};
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(apiClientProvider)),
);
