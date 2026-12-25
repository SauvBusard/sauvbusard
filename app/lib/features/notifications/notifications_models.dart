import 'package:flutter/foundation.dart';

@immutable
class NotificationPreferences {
  const NotificationPreferences({this.registrations, required this.messages});

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) => NotificationPreferences(
    registrations: json['registrations'] as bool?,
    messages: json['messages'] as bool? ?? true,
  );

  final bool? registrations;
  final bool messages;

  NotificationPreferences copyWith({bool? registrations, bool? messages}) => NotificationPreferences(
    registrations: this.registrations == null ? null : registrations ?? this.registrations,
    messages: messages ?? this.messages,
  );
}

@immutable
class MemberNotification {
  const MemberNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  factory MemberNotification.fromJson(Map<String, dynamic> json) => MemberNotification(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
}

@immutable
class AdminNotification {
  const AdminNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    required this.grades,
    required this.authorPseudonym,
    required this.createdAt,
    required this.status,
    required this.targetedAccounts,
    required this.devicesTargeted,
    required this.devicesDelivered,
    required this.devicesFailed,
  });

  factory AdminNotification.fromJson(Map<String, dynamic> json) => AdminNotification(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    audience: json['audience'] as String? ?? 'all',
    grades: [for (final g in (json['grades'] as List<dynamic>? ?? const [])) g as String],
    authorPseudonym: json['author_pseudonym'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    status: json['status'] as String? ?? 'sent',
    targetedAccounts: (json['targeted_accounts'] as num?)?.toInt() ?? 0,
    devicesTargeted: (json['devices_targeted'] as num?)?.toInt() ?? 0,
    devicesDelivered: (json['devices_delivered'] as num?)?.toInt() ?? 0,
    devicesFailed: (json['devices_failed'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String title;
  final String body;
  final String audience;
  final List<String> grades;
  final String? authorPseudonym;
  final DateTime createdAt;
  final String status;
  final int targetedAccounts;
  final int devicesTargeted;
  final int devicesDelivered;
  final int devicesFailed;
}

@immutable
class AdminNotificationPage {
  const AdminNotificationPage({required this.items, required this.nextCursor});

  factory AdminNotificationPage.fromJson(Map<String, dynamic> json) => AdminNotificationPage(
    items: [
      for (final i in (json['items'] as List<dynamic>? ?? const []))
        AdminNotification.fromJson(i as Map<String, dynamic>),
    ],
    nextCursor: json['next_cursor'] as String?,
  );

  final List<AdminNotification> items;
  final String? nextCursor;
}

@immutable
class NotificationPreview {
  const NotificationPreview({required this.targetedAccounts, required this.devicesTargeted});

  factory NotificationPreview.fromJson(Map<String, dynamic> json) => NotificationPreview(
    targetedAccounts: (json['targeted_accounts'] as num?)?.toInt() ?? 0,
    devicesTargeted: (json['devices_targeted'] as num?)?.toInt() ?? 0,
  );

  final int targetedAccounts;
  final int devicesTargeted;
}
