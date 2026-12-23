import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';

import 'auth_support.dart';

void main() {
  SessionState signedIn({
    String status = 'active',
    bool terms = false,
    bool consent = false,
    DateTime? deletion,
  }) => SessionSignedIn(
    userFrom(
      status: status,
      termsRequired: terms,
      consentRequired: consent,
      deletionDueAt: deletion,
    ),
  );

  test('signed out visitors only reach the public pages', () {
    const out = SessionSignedOut();
    for (final path in ['/login', '/login/mfa', '/register', '/recover', '/privacy', '/rules']) {
      expect(redirectFor(out, path), isNull, reason: path);
    }
    for (final path in ['/map', '/stats', '/pending', '/terms', '/consent', '/settings', '/deletion']) {
      expect(redirectFor(out, path), '/login', reason: path);
    }
  });

  test('restoring goes through the splash', () {
    expect(redirectFor(const SessionRestoring(), '/map'), '/splash');
    expect(redirectFor(const SessionRestoring(), '/splash'), isNull);
  });

  test('blocked accounts only see their screen, the policy and the rules', () {
    const blocked = SessionBlocked(AccountStatus.suspended);
    expect(redirectFor(blocked, '/account-blocked'), isNull);
    expect(redirectFor(blocked, '/privacy'), isNull);
    expect(redirectFor(blocked, '/rules'), isNull);
    expect(redirectFor(blocked, '/map'), '/account-blocked');
    expect(redirectFor(blocked, '/stats'), '/account-blocked');
    expect(redirectFor(blocked, '/login'), '/account-blocked');
  });

  test('pending accounts are held on the waiting screen', () {
    final s = signedIn(status: 'pending');
    expect(redirectFor(s, '/pending'), isNull);
    expect(redirectFor(s, '/mine'), isNull);
    expect(redirectFor(s, '/capture'), isNull);
    expect(redirectFor(s, '/photo-editor'), isNull);
    expect(redirectFor(s, '/location-picker'), isNull);
    expect(redirectFor(s, '/video-trim'), isNull);
    expect(redirectFor(s, '/rules'), isNull);
    expect(redirectFor(s, '/settings'), isNull);
    expect(redirectFor(s, '/map'), '/pending');
    expect(redirectFor(s, '/stats'), '/pending');
    expect(redirectFor(s, '/nests'), '/pending');
    expect(redirectFor(s, '/login'), '/pending');
  });

  test('required rules and consent come before everything else', () {
    final terms = signedIn(terms: true);
    expect(redirectFor(terms, '/terms'), isNull);
    expect(redirectFor(terms, '/rules'), isNull);
    expect(redirectFor(terms, '/map'), '/terms');
    final consent = signedIn(consent: true, terms: true);
    expect(redirectFor(consent, '/consent'), isNull);
    expect(redirectFor(consent, '/privacy'), isNull);
    expect(redirectFor(consent, '/terms'), '/consent');
  });

  test('recovery codes block navigation until confirmed', () {
    final s = signedIn(status: 'pending');
    expect(redirectFor(s, '/recovery-codes', recoveryCodesPending: true), isNull);
    expect(redirectFor(s, '/pending', recoveryCodesPending: true), '/recovery-codes');
    expect(redirectFor(signedIn(), '/map', recoveryCodesPending: true), '/recovery-codes');
    expect(redirectFor(signedIn(), '/recovery-codes'), '/map');
  });

  test('a scheduled deletion pins the account to its screen', () {
    final s = signedIn(deletion: DateTime(2026, 7, 13));
    expect(redirectFor(s, '/deletion'), isNull);
    expect(redirectFor(s, '/privacy'), isNull);
    expect(redirectFor(s, '/map'), '/deletion');
  });

  test('active accounts leave the entry screens', () {
    final s = signedIn();
    for (final path in ['/login', '/login/mfa', '/register', '/recover', '/splash', '/consent', '/terms', '/deletion', '/account-blocked']) {
      expect(redirectFor(s, path), '/map', reason: path);
    }
    expect(redirectFor(s, '/map'), isNull);
    expect(redirectFor(s, '/rules'), isNull);
    expect(redirectFor(s, '/pending'), isNull);
  });

  test('admin routes are reserved to administrators', () {
    final observer = signedIn();
    for (final path in ['/admin', '/admin/validations', '/admin/users', '/admin/users/abc', '/admin/users/abc/card']) {
      expect(redirectFor(observer, path), '/map', reason: path);
    }
    final admin = SessionSignedIn(Me.fromJson({...userFrom().toJson(), 'role': 'admin'}));
    for (final path in ['/admin', '/admin/validations', '/admin/users/abc']) {
      expect(redirectFor(admin, path), isNull, reason: path);
    }
    expect(redirectFor(const SessionSignedOut(), '/admin/validations'), '/login');
  });
}
