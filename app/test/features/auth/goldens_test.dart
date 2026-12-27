import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/reference/reference_repository.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';
import 'package:sauvbusard/features/auth/auth_layout.dart';
import 'package:sauvbusard/features/auth/blocked_screen.dart';
import 'package:sauvbusard/features/auth/consent_screen.dart';
import 'package:sauvbusard/features/auth/deletion_screen.dart';
import 'package:sauvbusard/features/auth/login_screen.dart';
import 'package:sauvbusard/features/auth/mfa_screen.dart';
import 'package:sauvbusard/features/auth/pending_screen.dart';
import 'package:sauvbusard/features/auth/privacy_screen.dart';
import 'package:sauvbusard/features/auth/recover_screen.dart';
import 'package:sauvbusard/features/auth/recovery_codes_view.dart';
import 'package:sauvbusard/features/auth/register_screen.dart';
import 'package:sauvbusard/features/auth/rules_screen.dart';
import 'package:sauvbusard/features/auth/splash_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/feature_app.dart';
import 'auth_support.dart';

class _OutSession extends SessionController {
  @override
  SessionState build() => const SessionSignedOut();

  @override
  Future<LoginOutcome> login({
    required String login,
    required String password,
  }) async {
    throw const ApiException.problem(
      Problem(status: 401, code: 'invalid_credentials'),
    );
  }
}

class _Notice extends AuthNoticeNotifier {
  _Notice(this.value);

  final AuthNotice value;

  @override
  AuthNotice? build() => value;
}

class _Scene {
  const _Scene(this.name, this.builder, {this.main = false, this.act, this.overrides = const []});

  final String name;
  final WidgetBuilder builder;
  final bool main;
  final Future<void> Function(WidgetTester tester)? act;
  final List<Override> overrides;
}

Widget _shellFrame(Widget body) => Builder(
  builder: (context) => Scaffold(
    backgroundColor: context.sb.colors.background,
    appBar: SbAppBar.preferred(context, const SbAppBar(title: 'SauvBusard')),
    body: body,
  ),
);

final _references = referenceProvider.overrideWith(
  (ref) async => Reference.fromJson(referenceJson()),
);

List<_Scene> _scenes() => [
  _Scene('login', (_) => const LoginScreen(), main: true, overrides: [
    sessionProvider.overrideWith(_OutSession.new),
  ]),
  _Scene(
    'login_error',
    (_) => const LoginScreen(),
    overrides: [sessionProvider.overrideWith(_OutSession.new)],
    act: (tester) async {
      await type(tester, AuthKeys.loginEmail, 'obs_alice');
      await type(tester, AuthKeys.loginPassword, 'mauvais-mdp-123');
      await tester.tap(qa(AuthKeys.loginSubmit));
      await settle(tester);
    },
  ),
  _Scene(
    'login_notice',
    (_) => const LoginScreen(),
    overrides: [
      sessionProvider.overrideWith(_OutSession.new),
      authNoticeProvider.overrideWith(() => _Notice(AuthNotice.accountDeletionScheduled)),
    ],
  ),
  _Scene('mfa', (_) => const MfaScreen(mfaToken: 'token'), main: true),
  _Scene(
    'mfa_recovery',
    (_) => const MfaScreen(mfaToken: 'token'),
    act: (tester) async {
      await tester.tap(qa(AuthKeys.mfaUseRecovery));
      await settle(tester);
      await type(tester, AuthKeys.mfaCode, 'abcdefghij');
    },
  ),
  _Scene('register', (_) => const RegisterScreen(), main: true, overrides: [_references]),
  _Scene(
    'register_filled',
    (_) => const RegisterScreen(),
    overrides: [_references],
    act: (tester) async {
      await type(tester, AuthKeys.registerFirstName, 'Alice');
      await type(tester, AuthKeys.registerLastName, 'Fictive');
      await type(tester, AuthKeys.registerEmail, 'alice@example.test');
      await type(tester, AuthKeys.registerPseudonym, 'busard_lorrain');
      await type(tester, AuthKeys.registerDisplayName, 'Alice Fictive');
      await type(tester, AuthKeys.registerPassword, 'Busard-QA-2026!');
      await type(tester, AuthKeys.registerNote, 'Bénévole du groupe local, présentée par un coordinateur fictif.');
      await tester.tap(qa(AuthKeys.registerConsent));
      await tester.pump();
      await tester.tap(qa(AuthKeys.registerRules));
      await tester.pump(const Duration(milliseconds: 300));
    },
  ),
  _Scene(
    'register_errors',
    (_) => const RegisterScreen(),
    overrides: [_references],
    act: (tester) async {
      await type(tester, AuthKeys.registerPseudonym, 'café');
      await type(tester, AuthKeys.registerPassword, 'court');
      await tester.tap(qa(AuthKeys.registerConsent));
      await tester.pump();
      await tester.tap(qa(AuthKeys.registerRules));
      await tester.pump(const Duration(milliseconds: 300));
    },
  ),
  _Scene('recover', (_) => const RecoverScreen(), main: true),
  _Scene(
    'recover_mismatch',
    (_) => const RecoverScreen(),
    act: (tester) async {
      await type(tester, AuthKeys.recoverLogin, 'obs_alice');
      await type(tester, AuthKeys.recoverCode, 'abcd-efgh-ijkm');
      await type(tester, AuthKeys.recoverPassword, 'Nouveau-mdp-2026');
      await type(tester, AuthKeys.recoverConfirm, 'Nouveau-mdp-2025');
    },
  ),
  _Scene(
    'recovery_codes',
    (_) => Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.sb.colors.background,
        body: SafeArea(
          bottom: false,
          child: RecoveryCodesView(codes: codes10, onDone: () {}),
        ),
      ),
    ),
    main: true,
  ),
  _Scene(
    'recovery_codes_confirmed',
    (_) => Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.sb.colors.background,
        body: SafeArea(
          bottom: false,
          child: RecoveryCodesView(codes: codes10, onDone: () {}),
        ),
      ),
    ),
    act: (tester) async {
      await tester.tap(qa(AuthKeys.recoveryCodesConfirm));
      await tester.pump(const Duration(milliseconds: 300));
    },
  ),
  _Scene(
    'pending',
    (_) => _shellFrame(
      PendingView(onRefresh: () {}, onPullRefresh: () async {}, onCapture: () {}),
    ),
    main: true,
  ),
  _Scene(
    'pending_welcome',
    (_) => _shellFrame(
      PendingView(
        welcome: true,
        onRefresh: () {},
        onPullRefresh: () async {},
        onCapture: () {},
      ),
    ),
  ),
  _Scene(
    'pending_rejected',
    (_) => _shellFrame(
      PendingView(
        rejected: true,
        rejectedReason: 'Carte d\'adhérent illisible, merci d\'en envoyer une nouvelle.',
        onRefresh: () {},
        onPullRefresh: () async {},
        onCapture: () {},
        onResubmit: () {},
        onLogout: () {},
      ),
    ),
    main: true,
  ),
  _Scene(
    'blocked_rejected',
    (_) => BlockedView(
      status: AccountStatus.rejected,
      reason: 'Compte de test refusé',
      onLogout: () {},
    ),
    main: true,
  ),
  _Scene(
    'blocked_suspended',
    (_) => BlockedView(status: AccountStatus.suspended, onLogout: () {}),
  ),
  _Scene(
    'deletion',
    (_) => DeletionView(
      due: DateTime.utc(2026, 7, 13, 8),
      now: DateTime.utc(2026, 6, 15, 8),
      onCancel: () {},
      onEraseNow: () {},
      onLogout: () {},
    ),
    main: true,
  ),
  _Scene('rules', (_) => const RulesScreen(), main: true, overrides: [_references]),
  _Scene('terms', (_) => const TermsScreen(), main: true, overrides: [_references]),
  _Scene('consent', (_) => const ConsentScreen(), main: true, overrides: [_references]),
  _Scene('privacy', (_) => const PrivacyScreen(), main: true, overrides: [_references]),
  _Scene('splash', (_) => const SplashScreen()),
];

void main() {
  setUpAll(loadBundledFonts);

  for (final scene in _scenes()) {
    for (final mode in SbMode.values) {
      for (final scale in [1.0, if (scene.main && mode == SbMode.light) 2.0]) {
        final name = '${scene.name}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          LocaleSettings.setLocale(AppLocale.fr);
          tester.view.physicalSize = const Size(412, 892);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final key = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: scene.overrides,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: themeFor(mode),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: RepaintBoundary(key: key, child: child),
                ),
                home: Builder(builder: scene.builder),
              ),
            ),
          );
          await tester.runAsync(() async {
            final context = tester.element(find.byType(Scaffold).first);
            await precacheImage(const AssetImage(emblemAsset), context);
            await Future<void>.delayed(const Duration(milliseconds: 50));
          });
          await tester.pump(const Duration(milliseconds: 400));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 400));
          await scene.act?.call(tester);
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(key),
            matchesGoldenFile('goldens/$name.png'),
          );
        }, skip: !Platform.isLinux);
      }
    }
  }
}
