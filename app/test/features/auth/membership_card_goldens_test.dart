import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/app_config.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';
import 'package:sauvbusard/features/auth/membership_card_panel.dart';
import 'package:sauvbusard/features/auth/membership_card_sender.dart';
import 'package:sauvbusard/features/auth/membership_card_upload.dart';
import 'package:sauvbusard/features/auth/pending_screen.dart';
import 'package:sauvbusard/features/auth/recovery_codes_view.dart';
import 'package:sauvbusard/features/auth/auth_layout.dart' show emblemAsset;
import 'package:sauvbusard/features/auth/register_card_group.dart';
import 'package:sauvbusard/features/settings/membership_card_banner.dart';
import 'package:sauvbusard/features/settings/membership_card_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';
import 'membership_card_support.dart';

class _FixedUpload extends CardUploadController {
  _FixedUpload(this.fixed);

  final CardUploadState fixed;

  @override
  CardUploadState build() => fixed;
}

class _Scene {
  const _Scene(this.name, this.builder, {this.main = false, this.act, this.overrides = const []});

  final String name;
  final WidgetBuilder builder;
  final bool main;
  final Future<void> Function(WidgetTester tester)? act;
  final List<Override> overrides;
}

Widget _frame(Widget body) => Builder(
  builder: (context) => Scaffold(
    backgroundColor: context.sb.colors.background,
    appBar: SbAppBar.preferred(context, const SbAppBar(title: 'SauvBusard')),
    body: body,
  ),
);

Widget _form(Widget group) => _frame(
  Builder(
    builder: (context) => ListView(
      padding: EdgeInsets.all(context.sb.margin),
      children: [group],
    ),
  ),
);

Widget _codes() => Builder(
  builder: (context) => Scaffold(
    backgroundColor: context.sb.colors.background,
    body: SafeArea(
      bottom: false,
      child: RecoveryCodesView(
        codes: codes10,
        onDone: () {},
        footer: const CardUploadStatusLine(),
      ),
    ),
  ),
);

Widget _pending(MembershipCard card) => _frame(
  PendingView(
    onRefresh: () {},
    onPullRefresh: () async {},
    cardBlock: CardBlockView(
      card: card,
      sender: MembershipCardSender(
        keyPrefix: 'pending.card',
        buttonKey: AuthKeys.pendingCardSend,
        label: membershipCardActionLabel(card),
        filled:
            card.state == MembershipCardState.missing ||
            card.state == MembershipCardState.requested,
      ),
    ),
  ),
);

final _device = appConfigProvider.overrideWithValue(const AppConfig(fakeDevice: true));
final _db = memoryDatabase();
final List<Override> _store = [
  appDatabaseProvider.overrideWithValue(_db),
  syncAutoStartProvider.overrideWithValue(false),
  syncStatusProvider.overrideWith((ref) => Stream.value(0)),
  syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
];

Override _upload(CardUploadState state) =>
    cardUploadProvider.overrideWith(() => _FixedUpload(state));

Override _user(String status, Map<String, dynamic> card) => sessionProvider.overrideWith(
  () => FakeSession(SessionSignedIn(Me.fromJson(userJson(status: status, card: card)))),
);

MembershipCard _card(Map<String, dynamic> json) => MembershipCard.fromJson(json);

final _missing = cardJson();
final _requested = cardJson(
  state: 'requested',
  resubmitReason: 'expired',
  submittedAt: '2026-11-02T09:00:00.000Z',
);
final _submitted = cardJson(state: 'submitted', submittedAt: '2026-12-22T09:12:00.000Z');
final _verified = cardJson(
  state: 'verified',
  submittedAt: '2026-12-20T09:12:00.000Z',
  verifiedAt: '2026-12-21T09:12:00.000Z',
);

final _stub = photoSourceProvider.overrideWithValue(StubPhotoSource(drawnCard()));
final _tiny = photoSourceProvider.overrideWithValue(StubPhotoSource(drawnCard(width: 300, height: 40)));

Future<void> _pickGallery(WidgetTester tester) async {
  await tester.tap(qa(AuthKeys.registerCardGallery));
  await settle(tester);
}

final _refused = CardUploadState(
  phase: CardUploadPhase.failed,
  failure: const ApiException.problem(Problem(status: 422, code: 'media_too_large')),
  jpeg: Uint8List.fromList([1]),
);
final _offline = CardUploadState(
  phase: CardUploadPhase.failed,
  failure: const ApiException.network(),
  jpeg: Uint8List.fromList([1]),
);
const _sending = CardUploadState(phase: CardUploadPhase.uploading, progress: 0.45);
const _sent = CardUploadState(phase: CardUploadPhase.done);

List<_Scene> _scenes() => [
  _Scene('card_register_empty', (_) => _form(RegisterCardGroup(onChanged: (_) {})), main: true, overrides: [_device, _stub]),
  _Scene(
    'card_register_ready',
    (_) => _form(RegisterCardGroup(onChanged: (_) {})),
    main: true,
    overrides: [_device, _stub],
    act: _pickGallery,
  ),
  _Scene(
    'card_register_too_small',
    (_) => _form(RegisterCardGroup(onChanged: (_) {})),
    overrides: [_device, _tiny],
    act: _pickGallery,
  ),
  _Scene('card_codes_sending', (_) => _codes(), main: true, overrides: [_upload(_sending)]),
  _Scene('card_codes_sent', (_) => _codes(), overrides: [_upload(_sent)]),
  _Scene('card_codes_failed', (_) => _codes(), overrides: [_upload(_offline)]),
  _Scene('card_pending_missing', (_) => _pending(_card(_missing)), main: true, overrides: [_device, _user('pending', _missing)]),
  _Scene('card_pending_requested', (_) => _pending(_card(_requested)), overrides: [_device, _user('pending', _requested)]),
  _Scene('card_pending_submitted', (_) => _pending(_card(_submitted)), overrides: [_device, _user('pending', _submitted)]),
  _Scene('card_pending_verified', (_) => _pending(_card(_verified)), overrides: [_device, _user('pending', _verified)]),
  _Scene(
    'card_pending_sending',
    (_) => _pending(_card(_missing)),
    overrides: [_device, _user('pending', _missing), _upload(_sending)],
  ),
  _Scene(
    'card_pending_failed',
    (_) => _pending(_card(_missing)),
    main: true,
    overrides: [_device, _user('pending', _missing), _upload(_refused)],
  ),
  _Scene(
    'card_screen_verified',
    (_) => const MembershipCardScreen(),
    main: true,
    overrides: [_device, ..._store, _user('active', _verified)],
  ),
  _Scene('card_screen_requested', (_) => const MembershipCardScreen(), overrides: [_device, ..._store, _user('active', _requested)]),
  _Scene('card_screen_missing', (_) => const MembershipCardScreen(), overrides: [_device, ..._store, _user('active', _missing)]),
  _Scene(
    'card_screen_sending',
    (_) => const MembershipCardScreen(),
    overrides: [_device, ..._store, _user('active', _submitted), _upload(_sending)],
  ),
  _Scene(
    'card_screen_failed',
    (_) => const MembershipCardScreen(),
    overrides: [_device, ..._store, _user('active', _submitted), _upload(_offline)],
  ),
  _Scene(
    'card_banner',
    (_) => _frame(
      Column(
        children: [
          MembershipCardBanner(reason: 'Carte expirée : envoyez la carte de l\'année en cours', onSend: () {}, onLater: () {}),
        ],
      ),
    ),
    main: true,
  ),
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
