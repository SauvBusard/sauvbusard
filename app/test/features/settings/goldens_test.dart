import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/push/push_controller.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/auth/recovery_codes_view.dart';
import 'package:sauvbusard/features/settings/about_screen.dart';
import 'package:sauvbusard/features/settings/blocked_screen.dart';
import 'package:sauvbusard/features/settings/delete_account_screen.dart';
import 'package:sauvbusard/features/settings/edit_profile_screen.dart';
import 'package:sauvbusard/features/notifications/notifications_models.dart';
import 'package:sauvbusard/features/notifications/notifications_repository.dart';
import 'package:sauvbusard/features/notifications/notifications_section.dart';
import 'package:sauvbusard/features/settings/security_journal_screen.dart';
import 'package:sauvbusard/features/settings/security_screen.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';
import 'package:sauvbusard/features/settings/settings_page.dart';
import 'package:sauvbusard/features/settings/settings_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/fake_adapter.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'settings_support.dart';

const _alice = Me(
  id: '018f0000-0000-7000-8000-000000000001',
  pseudonym: 'obs_alice',
  displayName: 'Alice F.',
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
  recoveryCodesRemaining: 6,
);

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

final _events = [
  SecurityEvent(
    kind: 'password_reset_by_admin',
    at: DateTime.utc(2026, 12, 18, 9, 41),
    byAdmin: true,
  ),
  SecurityEvent(
    kind: 'content_moderated',
    at: DateTime.utc(2026, 12, 12, 14, 5),
    byAdmin: true,
    reason: 'inappropriate',
  ),
  SecurityEvent(kind: 'mfa_enabled', at: DateTime.utc(2026, 12, 2, 18, 22), byAdmin: false),
  SecurityEvent(
    kind: 'recovery_codes_regenerated',
    at: DateTime.utc(2026, 12, 2, 18, 22),
    byAdmin: false,
  ),
  SecurityEvent(kind: 'registered', at: DateTime.utc(2026, 11, 20, 8, 0), byAdmin: false),
];

const _blocked = [
  BlockedUser(userId: 'u1', pseudonym: 'obs_bruno'),
  BlockedUser(userId: 'u2', pseudonym: 'chloe_coord'),
  BlockedUser(userId: 'u3', pseudonym: null),
];

typedef _Act = Future<void> Function(WidgetTester tester);

class _Case {
  const _Case(
    this.name,
    this.builder, {
    this.user = _alice,
    this.prefs,
    this.act,
    this.scale2 = false,
    this.modes = SbMode.values,
    this.height = 892,
    this.only2 = false,
    this.push,
  });

  final String name;
  final Widget Function() builder;
  final Me user;
  final AppPrefsState? prefs;
  final _Act? act;
  final bool scale2;
  final List<SbMode> modes;
  final double height;
  final bool only2;
  final PushState? push;
}

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FixedPrefsRepository extends NotificationsRepository {
  _FixedPrefsRepository() : super(_NoApi());

  @override
  Future<NotificationPreferences> preferences() async =>
      const NotificationPreferences(registrations: true, messages: false);
}

class _FixedPush extends PushController {
  _FixedPush(this.fixed);

  final PushState fixed;

  @override
  PushState build() => fixed;
}

Widget _pushRow() => _page(t.settings.title, const NotificationsSection());

class _FixedPrefs extends AppPrefs {
  _FixedPrefs(this.fixed);

  final AppPrefsState fixed;

  @override
  AppPrefsState build() => fixed;
}

Widget _page(String title, Widget child, {bool scrollable = true}) =>
    SettingsPage(title: title, scrollable: scrollable, child: child);

final _enrolSetup = TotpSetup(secret: totpSecret, otpauthUri: otpauthUri);

Widget _steps({TotpSetup? setup, String? error, String password = '', String code = ''}) {
  return _page(
    t.settings.security_screen.title,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MfaStatusCard(
          enabled: false,
          enrolling: true,
          onEnable: () {},
          onCancel: () {},
          onDisable: () {},
        ),
        const SizedBox(height: 16),
        MfaEnrolmentSteps(
          setup: setup,
          password: TextEditingController(text: password),
          code: TextEditingController(text: code),
          busy: false,
          error: error,
          onPasswordChanged: () {},
          onCodeChanged: () {},
          onSubmitPassword: () {},
          onSubmitCode: () {},
          onCopy: (_) {},
          onOpenApp: (_) {},
        ),
      ],
    ),
  );
}

Future<void> _immediateAct(WidgetTester tester) async {
  await tester.tap(qa(SettingsKeys.deleteModeDelete));
  await tester.pump();
  await tester.tap(qa(SettingsKeys.deleteImmediate));
  await tester.pump();
  await tester.enterText(
    find.descendant(of: qa(SettingsKeys.deletePassword), matching: find.byType(EditableText)),
    'motdepasse',
  );
  await tester.pump(const Duration(milliseconds: 400));
}

final _cases = <_Case>[
  _Case('full_moi', () => const SettingsScreen(), height: 1900),
  _Case('full_moi_admin', () => const SettingsScreen(), user: adminUser.copyWith(totpEnabled: true), height: 1900),
  _Case('full_moi_big', () => const SettingsScreen(), height: 4200, modes: [SbMode.light], only2: true),
  _Case('full_enrol_step2', () => _steps(setup: _enrolSetup), height: 1700),
  _Case('full_delete_2fa', () => const DeleteAccountScreen(), user: _alice.copyWith(totpEnabled: true), height: 1500),
  _Case('full_delete_immediate', () => const DeleteAccountScreen(), height: 1500, act: _immediateAct),
  _Case('moi', () => const SettingsScreen(), scale2: true),
  _Case('moi_admin', () => const SettingsScreen(), user: adminUser.copyWith(totpEnabled: true)),
  _Case(
    'moi_dark_choice',
    () => const SettingsScreen(),
    prefs: const AppPrefsState(themeMode: 'dark', rememberLast: false),
    modes: [SbMode.dark],
  ),
  _Case(
    'moi_sun_on',
    () => const SettingsScreen(),
    prefs: const AppPrefsState(sunMode: true),
    modes: [SbMode.sun],
  ),
  _Case('edit_profile', () => const EditProfileScreen()),
  _Case(
    'edit_profile_error',
    () => const EditProfileScreen(),
    act: (tester) async {
      await tester.enterText(
        find.descendant(
          of: qa(SettingsKeys.editProfilePseudonym),
          matching: find.byType(EditableText),
        ),
        'ab',
      );
      await tester.tap(qa(SettingsKeys.editProfileSave));
      await tester.pump(const Duration(milliseconds: 400));
    },
  ),
  _Case(
    'security_off',
    () => _page(
      t.settings.security_screen.title,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MfaStatusCard(
            enabled: false,
            enrolling: false,
            onEnable: () {},
            onCancel: () {},
            onDisable: () {},
          ),
          const SizedBox(height: 24),
          RecoveryCodesCard(remaining: 6, onRegenerate: () {}),
        ],
      ),
    ),
    scale2: true,
  ),
  _Case(
    'security_on',
    () => _page(
      t.settings.security_screen.title,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MfaStatusCard(
            enabled: true,
            enrolling: false,
            onEnable: () {},
            onCancel: () {},
            onDisable: () {},
          ),
          const SizedBox(height: 24),
          RecoveryCodesCard(remaining: 1, onRegenerate: () {}),
        ],
      ),
    ),
  ),
  _Case('security_screen_off', () => const SecurityScreen(), scale2: true),
  _Case('enrol_step1', () => _steps(password: 'motdepasse')),
  _Case('enrol_step1_error', () => _steps(error: t.settings.security_screen.errors.invalid_credentials)),
  _Case('enrol_step2', () => _steps(setup: _enrolSetup), scale2: true),
  _Case(
    'enrol_step3_error',
    () => _steps(
      setup: _enrolSetup,
      code: '123456',
      error: t.settings.security_screen.errors.mfa_invalid,
    ),
  ),
  _Case(
    'recovery_regenerated',
    () => _page(
      t.settings.security_screen.recovery_screen_title,
      RecoveryCodesView(codes: recoveryCodes, onDone: () {}, doneLabel: t.settings.security_screen.recovery_done),
      scrollable: false,
    ),
  ),
  _Case(
    'journal',
    () => _page(
      t.settings.journal.title,
      SecurityJournalBody(events: AsyncData(_events), onRetry: () {}),
    ),
    scale2: true,
  ),
  _Case(
    'journal_loading',
    () => _page(
      t.settings.journal.title,
      SecurityJournalBody(
        events: const AsyncLoading(),
        onRetry: () {},
        skeletonDelay: Duration.zero,
      ),
    ),
    modes: [SbMode.light],
  ),
  _Case(
    'journal_empty',
    () => _page(
      t.settings.journal.title,
      SecurityJournalBody(events: const AsyncData([]), onRetry: () {}),
    ),
    modes: [SbMode.light],
  ),
  _Case(
    'journal_error',
    () => _page(
      t.settings.journal.title,
      SecurityJournalBody(
        events: AsyncError(const ApiException.unexpected(), StackTrace.empty),
        onRetry: () {},
      ),
    ),
    modes: [SbMode.light],
  ),
  _Case(
    'blocked_filled',
    () => _page(
      t.settings.blocked.title,
      BlockedBody(users: const AsyncData(_blocked), onUnblock: (_) {}, onRetry: () {}),
    ),
    scale2: true,
  ),
  _Case(
    'blocked_empty',
    () => _page(
      t.settings.blocked.title,
      BlockedBody(users: const AsyncData([]), onUnblock: (_) {}, onRetry: () {}),
    ),
  ),
  _Case(
    'blocked_offline',
    () => _page(
      t.settings.blocked.title,
      BlockedBody(
        users: AsyncError(const ApiException.network(), StackTrace.empty),
        onUnblock: (_) {},
        onRetry: () {},
      ),
    ),
  ),
  _Case(
    'blocked_error',
    () => _page(
      t.settings.blocked.title,
      BlockedBody(
        users: AsyncError(const ApiException.unexpected(), StackTrace.empty),
        onUnblock: (_) {},
        onRetry: () {},
      ),
    ),
    modes: [SbMode.light],
  ),
  _Case(
    'blocked_loading',
    () => _page(
      t.settings.blocked.title,
      BlockedBody(
        users: const AsyncLoading(),
        onUnblock: (_) {},
        onRetry: () {},
        skeletonDelay: Duration.zero,
      ),
    ),
    modes: [SbMode.light],
  ),
  _Case('delete_default', () => const DeleteAccountScreen(), scale2: true),
  _Case('delete_immediate', () => const DeleteAccountScreen(), act: _immediateAct),
  _Case(
    'delete_2fa',
    () => const DeleteAccountScreen(),
    user: _alice.copyWith(totpEnabled: true),
    scale2: true,
  ),
  _Case('about', () => const AboutScreen()),
  _Case(
    'push_active',
    _pushRow,
    user: adminUser,
    push: const PushState(available: true, enabled: true, status: PushStatus.active),
  ),
  _Case(
    'push_unavailable',
    _pushRow,
    user: adminUser,
    push: const PushState(available: true, status: PushStatus.unavailable),
    scale2: true,
  ),
  _Case(
    'push_permission_denied',
    _pushRow,
    user: adminUser,
    push: const PushState(available: true, enabled: true, status: PushStatus.permissionDenied),
    modes: [SbMode.light],
  ),
];

void main() {
  setUpAll(loadBundledFonts);

  for (final c in _cases) {
    for (final mode in c.modes) {
      for (final scale in c.only2 ? [2.0] : [1.0, if (c.scale2) 2.0]) {
        final name = '${c.name}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          LocaleSettings.setLocale(AppLocale.fr);
          final db = memoryDatabase();
          addTearDown(db.close);
          final dio = buildDio('http://test/api/v1')..httpClientAdapter = FakeAdapter(_offline);
          final key = GlobalKey();
          tester.view.physicalSize = Size(412, c.height);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            TranslationProvider(
              child: ProviderScope(
                overrides: [
                  ...testOverrides(db, session: SessionSignedIn(c.user)),
                  dioProvider.overrideWithValue(dio),
                  syncStatusProvider.overrideWith((ref) => Stream.value(0)),
                  syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
                  if (c.prefs != null) appPrefsProvider.overrideWith(() => _FixedPrefs(c.prefs!)),
                  if (c.push != null) notificationsRepositoryProvider.overrideWithValue(_FixedPrefsRepository()),
                  if (c.push != null) pushControllerProvider.overrideWith(() => _FixedPush(c.push!)),
                ],
                child: RepaintBoundary(
                  key: key,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: themeFor(mode),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!,
                    ),
                    home: c.builder(),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));
          await c.act?.call(tester);
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
        }, skip: !Platform.isLinux);
      }
    }
  }
}
