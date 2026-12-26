import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';

import '../../support/fake_adapter.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';

const adminUser = Me(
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

const totpSecret = 'JBSWY3DPEHPK3PXP';
const otpauthUri =
    'otpauth://totp/SauvBusard:obs_alice?secret=$totpSecret&issuer=SauvBusard&algorithm=SHA1&digits=6&period=30';
const recoveryCodes = [
  'aaaa-bbbb-cccc',
  'dddd-eeee-ffff',
  'gggg-hhhh-iiii',
  'jjjj-kkkk-llll',
  'mmmm-nnnn-oooo',
  'pppp-qqqq-rrrr',
  'ssss-tttt-uuuu',
  'vvvv-wwww-xxxx',
  'yyyy-zzzz-2222',
  'a2a2-b3b3-c4c4',
];

Map<String, Object?> problem(int status, String code) => {
  'type': 'about:blank',
  'title': code,
  'status': status,
  'code': code,
};

class FakeServer {
  FakeServer({this.user = testUser});

  Me user;
  bool totp = false;
  int remaining = 10;
  List<Map<String, Object?>> events = [];
  List<Map<String, Object?>> blocks = [];
  List<Map<String, Object?>> reports = [];
  String? reportsCursor;
  String password = 'Busard-QA-2026!';
  String goodCode = '123456';
  bool pseudonymTaken = false;
  bool emailTaken = false;
  bool lastAdmin = false;
  bool offline = false;
  Map<String, Object?> reference = {};
  final List<String> log = [];

  SessionSignedIn session() => SessionSignedIn(
    user.copyWith(totpEnabled: totp, recoveryCodesRemaining: remaining),
  );

  Map<String, Object?> meJson() =>
      user.copyWith(totpEnabled: totp, recoveryCodesRemaining: remaining).toJson();

  Future<({int status, Object? body})> handle(dynamic options) async {
    final method = options.method as String;
    final path = (options.uri as Uri).path.replaceFirst('/api/v1', '');
    final data = options.data;
    log.add('$method $path');
    if (offline) {
      throw DioException.connectionError(requestOptions: options as RequestOptions, reason: 'offline');
    }
    switch ((method, path)) {
      case ('GET', '/reference'):
        return (status: 200, body: reference);
      case ('GET', '/me'):
        return (status: 200, body: meJson());
      case ('PATCH', '/me'):
        final patch = data as Map;
        if (pseudonymTaken) return (status: 409, body: problem(409, 'pseudonym_taken'));
        if (emailTaken && patch.containsKey('email')) {
          return (status: 409, body: problem(409, 'email_taken'));
        }
        user = Me.fromJson({...user.toJson(), ...patch.cast<String, dynamic>()});
        return (status: 200, body: meJson());
      case ('POST', '/me/2fa/setup'):
        if ((data as Map)['password'] != password) {
          return (status: 401, body: problem(401, 'invalid_credentials'));
        }
        return (status: 200, body: {'secret': totpSecret, 'otpauth_uri': otpauthUri});
      case ('POST', '/me/2fa/enable'):
        if ((data as Map)['code'] != goodCode) {
          return (status: 401, body: problem(401, 'mfa_invalid'));
        }
        totp = true;
        remaining = 10;
        return (status: 200, body: {'recovery_codes': recoveryCodes});
      case ('POST', '/me/2fa/disable'):
        final d = data as Map;
        if (d['password'] != password) {
          return (status: 401, body: problem(401, 'invalid_credentials'));
        }
        if (d['code'] != goodCode) return (status: 401, body: problem(401, 'mfa_invalid'));
        totp = false;
        return (status: 204, body: null);
      case ('POST', '/me/recovery-codes'):
        final d = data as Map;
        if (d['password'] != password) {
          return (status: 401, body: problem(401, 'invalid_credentials'));
        }
        if (totp && d['code'] != goodCode) {
          return (status: 401, body: problem(401, 'mfa_invalid'));
        }
        remaining = 10;
        return (status: 200, body: {'recovery_codes': recoveryCodes});
      case ('GET', '/me/security-events'):
        return (status: 200, body: events);
      case ('GET', '/me/reports'):
        final cursor = (options.uri as Uri).queryParameters['cursor'];
        return (
          status: 200,
          body: {
            'items': cursor == null ? reports : <Object?>[],
            'next_cursor': cursor == null ? reportsCursor : null,
          },
        );
      case ('GET', '/me/blocks'):
        return (status: 200, body: blocks);
      case ('DELETE', '/me'):
        final d = data as Map;
        if (d['password'] != password) {
          return (status: 401, body: problem(401, 'invalid_credentials'));
        }
        if (totp && d['code'] != goodCode) {
          return (status: 401, body: problem(401, 'mfa_invalid'));
        }
        if (lastAdmin) return (status: 422, body: problem(422, 'validation'));
        if (d['immediate'] == true) return (status: 204, body: null);
        return (
          status: 202,
          body: {'deletion_due_at': '2027-01-18T10:00:00Z', 'mode': d['observations']},
        );
    }
    if (method == 'DELETE' && path.startsWith('/me/blocks/')) {
      final id = path.split('/').last;
      blocks.removeWhere((b) => b['user_id'] == id);
      return (status: 204, body: null);
    }
    return (status: 200, body: {});
  }
}

Future<void> tallScreen(WidgetTester tester, {double height = 1800}) async {
  await tester.binding.setSurfaceSize(Size(420, height));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    find.descendant(of: qa(key), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

Future<void> tapQa(WidgetTester tester, String key) async {
  await tester.ensureVisible(qa(key));
  await tester.pump();
  await tester.tap(qa(key));
  await settle(tester);
}

FakeHandler handlerOf(FakeServer server) => (options) => server.handle(options);
