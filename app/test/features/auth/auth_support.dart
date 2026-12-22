import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import '../../support/fake_adapter.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';

typedef Reply = ({int status, Object? body});
typedef RouteFn = Reply Function(RequestOptions options);

Reply ok(Object? body) => (status: 200, body: body);

Reply problem(int status, String code, {String? detail}) => (
  status: status,
  body: {
    'status': status,
    'code': code,
    'title': code,
    'detail': ?detail,
  },
);

Map<String, dynamic> cardJson({
  String state = 'missing',
  String? submittedAt,
  String? resubmitReason,
  String? verifiedAt,
}) => {
  'state': state,
  'submitted_at': submittedAt,
  'resubmit_reason': resubmitReason,
  'requested_at': null,
  'verified_at': verifiedAt,
};

Map<String, dynamic> referenceJson({
  bool registrationOpen = true,
  bool cardRequired = false,
}) => {
  'membership_card': {
    'required': cardRequired,
    'max_bytes': 1572864,
    'max_long_side': 2048,
    'min_short_side': 64,
    'resubmit_reasons': [],
  },
  'privacy_policy_version': '2026-12-01',
  'terms_version': '2026-12-21',
  'registration_open': registrationOpen,
  'data_controller': 'Association fictive',
  'privacy_contact_email': 'privacy@example.test',
};

Map<String, dynamic> userJson({
  String status = 'active',
  String? statusReason,
  bool totp = false,
  bool termsRequired = false,
  String? deletionDueAt,
  Map<String, dynamic>? card,
}) => {
  ...testUser.toJson(),
  'membership_card': ?card,
  'status': status,
  'status_reason': statusReason,
  'totp_enabled': totp,
  'terms_required': termsRequired,
  'deletion_due_at': deletionDueAt,
};

Map<String, dynamic> tokenJson({Map<String, dynamic>? user, List<String>? codes}) => {
  'access_token': 'access-token-value',
  'refresh_token': 'refresh-token-value',
  'expires_in': 900,
  'user': user ?? userJson(),
  'recovery_codes': ?codes,
};

FakeHandler routes(Map<String, RouteFn> table, {Map<String, dynamic>? reference}) {
  return (options) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    final key = '${options.method} $path';
    if (key == 'GET /reference') return ok(reference ?? referenceJson());
    final route = table[key];
    if (route != null) return route(options);
    return problem(404, 'not_found');
  };
}

Finder field(String key) =>
    find.descendant(of: qa(key), matching: find.byType(EditableText));

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(field(key), text);
  await tester.pump();
}

Future<void> press(WidgetTester tester, String key) async {
  await tester.ensureVisible(qa(key));
  await tester.pump();
  await tester.tap(qa(key));
  await settle(tester);
}

Future<void> bigSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(412, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

const codes10 = [
  'abcd-efgh-ijkm',
  'bcde-fghi-jkmn',
  'cdef-ghij-kmnp',
  'defg-hijk-mnpq',
  'efgh-ijkm-npqr',
  'fghi-jkmn-pqrs',
  'ghij-kmnp-qrst',
  'hijk-mnpq-rstu',
  'ijkm-npqr-stuv',
  'jkmn-pqrs-tuvw',
];

Me meFrom(Map<String, dynamic> json) => Me.fromJson(json);

FakeAdapter adapterOf(FeatureApp app) => app.adapter;

bool enabled(String key) {
  final button = find.ancestor(of: qa(key), matching: find.byType(SbButton));
  return (button.evaluate().single.widget as SbButton).onPressed != null;
}

Me userFrom({
  String status = 'active',
  String? statusReason,
  bool totp = false,
  bool termsRequired = false,
  bool consentRequired = false,
  DateTime? deletionDueAt,
}) => Me(
  id: testUser.id,
  pseudonym: testUser.pseudonym,
  displayName: null,
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: const [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: consentRequired,
  status: AccountStatus.parse(status),
  statusReason: statusReason,
  totpEnabled: totp,
  termsRequired: termsRequired,
  deletionDueAt: deletionDueAt,
);
