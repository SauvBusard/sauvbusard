import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../auth/auth_support.dart';
import '../auth/membership_card_support.dart';

String _texts(String key) => find
    .descendant(of: qa(key), matching: find.byType(Text))
    .evaluate()
    .map((e) => (e.widget as Text).data ?? '')
    .join(' ');

void main() {
  late AppDatabase db;
  late CardServer server;
  late StubPhotoSource photos;

  setUp(() {
    db = memoryDatabase();
    server = CardServer(status: 'active');
    photos = StubPhotoSource(drawnCard());
  });
  tearDown(() => db.close());

  FeatureApp signedIn(Map<String, dynamic> card, {String status = 'active'}) {
    server.card = card;
    server.status = status;
    return server.app(
      db,
      session: SessionSignedIn(Me.fromJson(userJson(status: status, card: card))),
      extra: [photoSourceProvider.overrideWithValue(photos)],
    );
  }

  final submitted = cardJson(state: 'submitted', submittedAt: '2026-12-22T09:12:00.000Z');
  final verified = cardJson(
    state: 'verified',
    submittedAt: '2026-12-20T09:12:00.000Z',
    verifiedAt: '2026-12-21T09:12:00.000Z',
  );
  final requested = cardJson(
    state: 'requested',
    resubmitReason: 'unreadable',
    submittedAt: '2026-12-01T09:12:00.000Z',
  );

  group('settings row', () {
    testWidgets('shown with the state when a card is expected', (tester) async {
      await bigSurface(tester);
      final app = signedIn(verified);
      await app.open(tester, '/settings');
      expect(qa(SettingsKeys.membershipCard), findsOneWidget);
      expect(find.text('Vérifiée le 21/12/2026'), findsOneWidget);
      await press(tester, SettingsKeys.membershipCard);
      expect(qa(SettingsKeys.cardScreen), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('hidden for not_required', (tester) async {
      await bigSurface(tester);
      final app = signedIn(cardJson(state: 'not_required'));
      await app.open(tester, '/settings');
      expect(qa(SettingsKeys.membershipCard), findsNothing);
      await disposeApp(tester);
    });
  });

  group('screen', () {
    final cases = <String, (Map<String, dynamic>, String, bool, String?)>{
      'submitted': (submitted, 'Envoyée le 22/12/2026, en attente de vérification', true, 'Remplacer la carte'),
      'verified': (verified, 'Vérifiée le 21/12/2026', true, 'Remplacer la carte'),
      'requested': (
        requested,
        'Nouvelle carte demandée : Carte illisible (floue, coupée ou avec un reflet)',
        true,
        'Remplacer la carte',
      ),
      'missing': (cardJson(), 'Aucune carte envoyée', false, 'Envoyer une carte'),
      'not_required': (cardJson(state: 'not_required'), 'Aucune carte requise pour votre compte', false, null),
    };
    for (final entry in cases.entries) {
      testWidgets('${entry.key}: status text and buttons', (tester) async {
        await bigSurface(tester);
        final (card, status, canView, action) = entry.value;
        final app = signedIn(card);
        await app.open(tester, '/settings/membership-card');
        expect(_texts(SettingsKeys.cardStatus), status);
        expect(find.textContaining('Visible de vous et des administrateurs'), findsOneWidget);
        expect(qa(SettingsKeys.cardView), canView ? findsOneWidget : findsNothing);
        if (action == null) {
          expect(qa(SettingsKeys.cardReplace), findsNothing);
        } else {
          expect(find.descendant(of: qa(SettingsKeys.cardReplace), matching: find.text(action)), findsOneWidget);
        }
        await disposeApp(tester);
      });
    }
  });

  group('viewer', () {
    testWidgets('fetches the card with the session and shows it, nothing else', (tester) async {
      await bigSurface(tester);
      server.stored = drawnCard();
      final app = signedIn(submitted);
      await app.open(tester, '/settings/membership-card');
      await press(tester, SettingsKeys.cardView);
      expect(server.count('GET /me/membership-card'), 1);
      expect(qa(SettingsKeys.cardViewer), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      await tester.tap(qa(SettingsKeys.cardViewerClose));
      await settle(tester);
      expect(qa(SettingsKeys.cardScreen), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('a missing file and an offline server give their own messages', (tester) async {
      await bigSurface(tester);
      final app = signedIn(submitted);
      await app.open(tester, '/settings/membership-card');
      await press(tester, SettingsKeys.cardView);
      expect(find.text('Aucune carte n\'est enregistrée pour votre compte.'), findsOneWidget);
      await tester.tap(qa(SettingsKeys.cardViewerClose));
      await settle(tester);
      server.offline = true;
      await press(tester, SettingsKeys.cardView);
      expect(find.text('Pas de connexion au serveur. Réessayez quand le réseau revient.'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('replace', () {
    Future<void> pickAndSend(WidgetTester tester) async {
      await tester.tap(qa('${SettingsKeys.cardPrefix}.gallery'));
      await settle(tester);
      expect(qa(CaptureKeys.editorScreen), findsOneWidget);
      await tester.tap(qa(CaptureKeys.editorDone));
      await settle(tester);
    }

    testWidgets('an active account confirms, then replaces and stays active', (tester) async {
      await bigSurface(tester);
      final app = signedIn(verified);
      await app.open(tester, '/settings/membership-card');
      await press(tester, SettingsKeys.cardReplace);
      expect(
        find.text('Votre nouvelle carte sera vérifiée par un administrateur. L\'ancienne sera effacée. Votre compte reste actif.'),
        findsOneWidget,
      );
      expect(find.descendant(of: qa(SettingsKeys.cardReplaceConfirm), matching: find.text('Envoyer')), findsOneWidget);
      await tester.tap(qa(SettingsKeys.cardReplaceCancel));
      await settle(tester);
      expect(server.count('PUT /me/membership-card'), 0);
      expect(qa('${SettingsKeys.cardPrefix}.gallery'), findsNothing);
      await press(tester, SettingsKeys.cardReplace);
      await tester.tap(qa(SettingsKeys.cardReplaceConfirm));
      await settle(tester);
      await pickAndSend(tester);
      expect(server.count('PUT /me/membership-card'), 1);
      expect(_texts(SettingsKeys.cardStatus), 'Envoyée le 22/12/2026, en attente de vérification');
      final user = app.container(tester).read(currentUserProvider)!;
      expect(user.status, AccountStatus.active);
      expect(user.membershipCard.state, MembershipCardState.submitted);
      await disposeApp(tester);
    });

    testWidgets('sending a first card needs no confirmation', (tester) async {
      await bigSurface(tester);
      final app = signedIn(cardJson());
      await app.open(tester, '/settings/membership-card');
      await press(tester, SettingsKeys.cardReplace);
      expect(qa(SettingsKeys.cardReplaceConfirm), findsNothing);
      await pickAndSend(tester);
      expect(server.count('PUT /me/membership-card'), 1);
      await disposeApp(tester);
    });

    testWidgets('a failure shows its message and retry resends the image', (tester) async {
      await bigSurface(tester);
      var calls = 0;
      server.onPut = (_) async {
        calls++;
        return calls == 1 ? problem(507, 'storage_full') : server.accept();
      };
      final app = signedIn(cardJson());
      await app.open(tester, '/settings/membership-card');
      await press(tester, SettingsKeys.cardReplace);
      await pickAndSend(tester);
      expect(
        find.descendant(
          of: qa('${SettingsKeys.cardPrefix}.error'),
          matching: find.text('Le serveur est plein. Réessayez plus tard ou prévenez l\'association.'),
        ),
        findsOneWidget,
      );
      await press(tester, '${SettingsKeys.cardPrefix}.retry');
      expect(calls, 2);
      expect(_texts(SettingsKeys.cardStatus), startsWith('Envoyée le'));
      await disposeApp(tester);
    });
  });

  group('banner', () {
    testWidgets('an active account with a requested card sees it, later hides it for the session', (tester) async {
      await bigSurface(tester);
      final app = signedIn(requested);
      await app.open(tester, '/mine');
      expect(qa(SettingsKeys.cardBanner), findsOneWidget);
      expect(
        find.text('Un administrateur demande une nouvelle carte d\'adhérent : Carte illisible (floue, coupée ou avec un reflet).'),
        findsOneWidget,
      );
      expect(find.descendant(of: qa(SettingsKeys.cardBannerSend), matching: find.text('Envoyer')), findsOneWidget);
      expect(find.descendant(of: qa(SettingsKeys.cardBannerLater), matching: find.text('Plus tard')), findsOneWidget);
      await tester.tap(qa(SettingsKeys.cardBannerLater));
      await settle(tester);
      expect(qa(SettingsKeys.cardBanner), findsNothing);
      app.container(tester).read(routerProvider).go('/settings');
      await settle(tester);
      app.container(tester).read(routerProvider).go('/mine');
      await settle(tester);
      expect(qa(SettingsKeys.cardBanner), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('send opens the card screen and starts the replacement', (tester) async {
      await bigSurface(tester);
      final app = signedIn(requested);
      await app.open(tester, '/mine');
      await tester.tap(qa(SettingsKeys.cardBannerSend));
      await settle(tester);
      expect(qa(SettingsKeys.cardScreen), findsOneWidget);
      expect(qa(SettingsKeys.cardReplaceConfirm), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('other states and pending accounts see no banner', (tester) async {
      await bigSurface(tester);
      final app = signedIn(submitted);
      await app.open(tester, '/mine');
      expect(qa(SettingsKeys.cardBanner), findsNothing);
      await disposeApp(tester);
      final pending = signedIn(requested, status: 'pending');
      await pending.open(tester, '/mine');
      expect(qa(SettingsKeys.cardBanner), findsNothing);
      await disposeApp(tester);
    });
  });
}
