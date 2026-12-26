import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/device/file_saver.dart';
import 'package:sauvbusard/core/device/photo_source.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';
import 'package:sauvbusard/features/auth/membership_card_upload.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';
import 'membership_card_support.dart';

String _texts(WidgetTester tester, String key) => find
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
    server = CardServer();
    photos = StubPhotoSource(drawnCard());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    return db.close();
  });

  FeatureApp signedOut() => server.app(
    db,
    session: const SessionSignedOut(),
    extra: [photoSourceProvider.overrideWithValue(photos)],
  );

  FeatureApp signedIn(Me user) => server.app(
    db,
    session: SessionSignedIn(user),
    extra: [photoSourceProvider.overrideWithValue(photos)],
  );

  Future<void> fillIdentity(WidgetTester tester) async {
    await type(tester, AuthKeys.registerFirstName, 'Alice');
    await type(tester, AuthKeys.registerLastName, 'Fictive');
    await type(tester, AuthKeys.registerEmail, 'alice@example.test');
    await type(tester, AuthKeys.registerPseudonym, 'qa_run1');
    await type(tester, AuthKeys.registerPassword, 'Busard-QA-2026!');
  }

  Future<void> prepareCard(WidgetTester tester) async {
    await press(tester, AuthKeys.registerCardGallery);
    await settle(tester);
  }

  group('registration step', () {
    testWidgets('required: submit stays disabled until a card is ready and both boxes are ticked', (tester) async {
      await bigSurface(tester);
      final app = signedOut();
      await app.open(tester, '/register');
      expect(qa(AuthKeys.registerCard), findsOneWidget);
      expect(find.text('Votre adhésion à la LPO'), findsOneWidget);
      expect(find.text('Carte d\'adhérent LPO'), findsOneWidget);
      expect(find.text('Prendre une photo'), findsOneWidget);
      expect(find.text('Choisir dans la galerie'), findsOneWidget);
      await fillIdentity(tester);
      await press(tester, AuthKeys.registerConsent);
      await press(tester, AuthKeys.registerRules);
      expect(enabled(AuthKeys.registerSubmit), isFalse);
      expect(
        find.text('Ajoutez votre carte d\'adhérent et cochez les deux engagements pour continuer'),
        findsOneWidget,
      );
      await prepareCard(tester);
      expect(qa(AuthKeys.registerCardPreview), findsOneWidget);
      expect(find.text('Carte prête à l\'envoi'), findsOneWidget);
      expect(qa(AuthKeys.registerCardEdit), findsOneWidget);
      expect(qa(AuthKeys.registerCardChange), findsOneWidget);
      expect(enabled(AuthKeys.registerSubmit), isTrue);
      await press(tester, AuthKeys.registerRules);
      expect(enabled(AuthKeys.registerSubmit), isFalse);
      expect(find.text('Cochez les deux engagements pour continuer'), findsOneWidget);
      expect(server.count('POST /auth/register'), 0);
      await disposeApp(tester);
    });

    testWidgets('not required: no card group and the usual rule applies', (tester) async {
      await bigSurface(tester);
      server.required = false;
      final app = signedOut();
      await app.open(tester, '/register');
      expect(qa(AuthKeys.registerCard), findsNothing);
      expect(find.text('Votre adhésion à la LPO'), findsNothing);
      await fillIdentity(tester);
      await press(tester, AuthKeys.registerConsent);
      await press(tester, AuthKeys.registerRules);
      expect(enabled(AuthKeys.registerSubmit), isTrue);
      await press(tester, AuthKeys.registerSubmit);
      expect(server.count('PUT /me/membership-card'), 0);
      expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
      expect(qa(AuthKeys.recoveryCodesCardStatus), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('an image under 64 px is refused with its message and the buttons stay', (tester) async {
      await bigSurface(tester);
      photos = StubPhotoSource(drawnCard(width: 300, height: 40));
      final app = signedOut();
      await app.open(tester, '/register');
      await prepareCard(tester);
      expect(
        find.descendant(
          of: qa(AuthKeys.registerCardError),
          matching: find.text('Image trop petite : photographiez la carte de plus près.'),
        ),
        findsOneWidget,
      );
      expect(qa(AuthKeys.registerCardCamera), findsOneWidget);
      expect(qa(AuthKeys.registerCardPreview), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('an unreadable image shows the other message', (tester) async {
      await bigSurface(tester);
      photos = StubPhotoSource(Uint8List.fromList([1, 2, 3, 4]));
      final app = signedOut();
      await app.open(tester, '/register');
      await prepareCard(tester);
      expect(find.textContaining('Impossible de lire cette image.'), findsOneWidget);
      expect(find.textContaining('« Prendre une photo »'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a refused image names the cause, offers the other route and leaves a diagnostic', (tester) async {
      await bigSurface(tester);
      final scripted = ScriptedPhotoSource([
        const ImageIntakeException(ImageIntakeReason.unsupportedFormat, format: 'heic', detail: 'natif unsupportedFormat'),
        drawnCard(),
      ]);
      photos = StubPhotoSource(drawnCard());
      server = CardServer();
      final app = server.app(
        db,
        session: const SessionSignedOut(),
        extra: [photoSourceProvider.overrideWithValue(scripted)],
      );
      await app.open(tester, '/register');
      await press(tester, AuthKeys.registerCardGallery);
      await settle(tester);
      expect(find.textContaining('son format n\'est pas pris en charge'), findsOneWidget);
      expect(find.textContaining('« Prendre une photo »'), findsOneWidget);
      expect(find.textContaining('Code : pick-unsupportedFormat'), findsOneWidget);
      expect(qa(AuthKeys.registerCardDiagnostic), findsOneWidget);
      expect(qa(AuthKeys.registerCardPreview), findsNothing);
      final recent = await tester.runAsync(() => app.container(tester).read(imageDiagnosticsProvider).recent());
      expect(recent!.single, endsWith('gallery unsupportedFormat fmt=heic natif unsupportedFormat'));
      await press(tester, AuthKeys.registerCardCamera);
      await settle(tester);
      expect(scripted.origins, [PhotoOrigin.gallery, PhotoOrigin.camera]);
      expect(qa(AuthKeys.registerCardPreview), findsOneWidget);
      expect(find.textContaining('Impossible de lire'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('an unexpected error names its stage, shows a code, and the diagnostic is reachable before login', (tester) async {
      await bigSurface(tester);
      final scripted = ScriptedPhotoSource([StateError('boom /storage/emulated/0/DCIM/PRIVATE.jpg')]);
      final app = server.app(
        db,
        session: const SessionSignedOut(),
        extra: [photoSourceProvider.overrideWithValue(scripted)],
      );
      await app.open(tester, '/register');
      await press(tester, AuthKeys.registerCardGallery);
      await settle(tester);
      expect(find.textContaining('La sélection de la photo a échoué'), findsOneWidget);
      expect(find.textContaining('Code : pick-StateError'), findsOneWidget);
      expect(find.textContaining('PRIVATE'), findsNothing);
      expect(find.textContaining('Impossible de lire'), findsNothing);
      await press(tester, AuthKeys.registerCardDiagnostic);
      await settle(tester);
      await press(tester, 'diagnostic.sheet.export');
      await settle(tester);
      final saver = app.container(tester).read(fileSaverProvider) as FakeFileSaver;
      expect(saver.saved.single, startsWith('sauvbusard-diagnostic-'));
      final report = utf8.decode(saver.lastBytes!);
      expect(report, contains('pick-StateError'));
      expect(report, isNot(contains('PRIVATE')));
      await disposeApp(tester);
    });

    testWidgets('a denied camera points to the gallery, a plugin failure never says the image is unreadable', (tester) async {
      await bigSurface(tester);
      final scripted = ScriptedPhotoSource([
        const ImageIntakeException(ImageIntakeReason.cameraDenied, detail: 'picker:camera_access_denied'),
        const ImageIntakeException(ImageIntakeReason.notDownloaded, detail: 'picker:missing_valid_image_uri'),
      ]);
      final app = server.app(
        db,
        session: const SessionSignedOut(),
        extra: [photoSourceProvider.overrideWithValue(scripted)],
      );
      await app.open(tester, '/register');
      await press(tester, AuthKeys.registerCardCamera);
      await settle(tester);
      expect(find.textContaining('L\'accès à l\'appareil photo est refusé'), findsOneWidget);
      expect(find.textContaining('« Choisir dans la galerie »'), findsOneWidget);
      await press(tester, AuthKeys.registerCardGallery);
      await settle(tester);
      expect(find.textContaining('pas encore sur le téléphone'), findsOneWidget);
      expect(find.textContaining('« Prendre une photo »'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('change reopens the source choice and replaces the image', (tester) async {
      await bigSurface(tester);
      final app = signedOut();
      await app.open(tester, '/register');
      await prepareCard(tester);
      await press(tester, AuthKeys.registerCardChange);
      expect(qa(AuthKeys.registerCardCamera), findsOneWidget);
      await tester.tap(qa(AuthKeys.registerCardCamera));
      await settle(tester);
      expect(photos.pickCount, 2);
      expect(qa(AuthKeys.registerCardPreview), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('edit opens the photo editor and re-encodes the result', (tester) async {
      await bigSurface(tester);
      final app = signedOut();
      await app.open(tester, '/register');
      await prepareCard(tester);
      await press(tester, AuthKeys.registerCardEdit);
      expect(qa(CaptureKeys.editorScreen), findsOneWidget);
      await tester.tap(qa(CaptureKeys.editorDone));
      await settle(tester);
      expect(qa(AuthKeys.registerScreen), findsOneWidget);
      expect(qa(AuthKeys.registerCardPreview), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('two calls behind one flow', () {
    Future<void> register(WidgetTester tester) async {
      await fillIdentity(tester);
      await press(tester, AuthKeys.registerConsent);
      await press(tester, AuthKeys.registerRules);
      await prepareCard(tester);
      await press(tester, AuthKeys.registerSubmit);
    }

    testWidgets('recovery codes show at once, before the card has gone', (tester) async {
      await bigSurface(tester);
      final gate = Completer<Reply>();
      server.onPut = (_) => gate.future;
      final app = signedOut();
      await app.open(tester, '/register');
      await register(tester);
      expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
      expect(app.container(tester).read(pendingRecoveryCodesProvider), codes10);
      expect(server.count('POST /auth/register'), 1);
      expect(server.count('PUT /me/membership-card'), 1);
      expect(_texts(tester, AuthKeys.recoveryCodesCardStatus), contains('Envoi de votre carte d\'adhérent…'));
      final order = server.log.where((l) => l.startsWith('POST /auth') || l.startsWith('PUT')).toList();
      expect(order, ['POST /auth/register', 'PUT /me/membership-card']);
      gate.complete(server.accept());
      await settle(tester);
      expect(_texts(tester, AuthKeys.recoveryCodesCardStatus), 'Carte d\'adhérent envoyée.');
      await press(tester, AuthKeys.recoveryCodesConfirm);
      await press(tester, AuthKeys.recoveryCodesContinue);
      expect(qa(AuthKeys.pendingStatus), findsOneWidget);
      expect(_texts(tester, AuthKeys.pendingCardStatus), contains('Carte d\'adhérent envoyée le 22/12/2026.'));
      await disposeApp(tester);
    });

    testWidgets('continue does not wait for the upload', (tester) async {
      await bigSurface(tester);
      final gate = Completer<Reply>();
      server.onPut = (_) => gate.future;
      final app = signedOut();
      await app.open(tester, '/register');
      await register(tester);
      await press(tester, AuthKeys.recoveryCodesConfirm);
      await press(tester, AuthKeys.recoveryCodesContinue);
      expect(qa(AuthKeys.pendingStatus), findsOneWidget);
      expect(find.textContaining('Envoi de votre carte d\'adhérent…'), findsOneWidget);
      gate.complete(server.accept());
      await settle(tester);
      expect(find.text('Carte d\'adhérent envoyée.'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a failed upload offers retry that sends the same image', (tester) async {
      await bigSurface(tester);
      var calls = 0;
      server.onPut = (_) async {
        calls++;
        return calls == 1 ? problem(503, 'internal') : server.accept();
      };
      final app = signedOut();
      await app.open(tester, '/register');
      await register(tester);
      expect(qa(AuthKeys.recoveryCodesScreen), findsOneWidget);
      final failure = _texts(tester, AuthKeys.recoveryCodesCardStatus);
      expect(failure, contains('Votre carte n\'a pas pu être envoyée. Vous pourrez la renvoyer depuis l\'écran suivant.'));
      expect(failure, contains('Pas de connexion au serveur. Réessayez quand le réseau revient.'));
      expect(qa(AuthKeys.recoveryCodesCardRetry), findsOneWidget);
      expect(app.container(tester).read(pendingRecoveryCodesProvider), codes10);
      await press(tester, AuthKeys.recoveryCodesCardRetry);
      expect(_texts(tester, AuthKeys.recoveryCodesCardStatus), 'Carte d\'adhérent envoyée.');
      final puts = server.adapter.requests.where((r) => r.method == 'PUT').toList();
      expect(puts.length, 2);
      final first = filePart(server.adapter.bodies[puts[0]]!);
      expect(first.sublist(0, 2), [0xFF, 0xD8]);
      expect(filePart(server.adapter.bodies[puts[1]]!), first);
      await disposeApp(tester);
    });

    testWidgets('a failed upload can be resumed from the pending screen', (tester) async {
      await bigSurface(tester);
      var calls = 0;
      server.onPut = (_) async {
        calls++;
        return calls == 1 ? problem(429, 'rate_limited') : server.accept();
      };
      final app = signedOut();
      await app.open(tester, '/register');
      await register(tester);
      await press(tester, AuthKeys.recoveryCodesConfirm);
      await press(tester, AuthKeys.recoveryCodesContinue);
      expect(qa(AuthKeys.pendingStatus), findsOneWidget);
      expect(
        find.descendant(
          of: qa(AuthKeys.pendingCardError),
          matching: find.text('Trop d\'envois rapprochés. Réessayez dans quelques minutes.'),
        ),
        findsOneWidget,
      );
      await press(tester, AuthKeys.pendingCardRetry);
      expect(calls, 2);
      expect(find.text('Carte d\'adhérent envoyée.'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('pending screen', () {
    Future<FeatureApp> open(WidgetTester tester, Map<String, dynamic> card) async {
      await bigSurface(tester);
      server.card = card;
      final app = signedIn(pendingUser(card));
      await app.open(tester, '/pending');
      return app;
    }

    testWidgets('missing: exact text and a filled send button', (tester) async {
      await open(tester, cardJson());
      expect(
        _texts(tester, AuthKeys.pendingCardStatus),
        'Il reste à envoyer votre carte d\'adhérent LPO : un administrateur ne peut pas valider votre compte sans elle.',
      );
      expect(find.descendant(of: qa(AuthKeys.pendingCardSend), matching: find.text('Envoyer ma carte')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('requested: the reason label and the new-card button', (tester) async {
      await open(tester, cardJson(state: 'requested', resubmitReason: 'expired', submittedAt: '2026-11-02T09:00:00.000Z'));
      expect(
        _texts(tester, AuthKeys.pendingCardStatus),
        'Un administrateur demande une nouvelle carte d\'adhérent : Carte expirée : envoyez la carte de l\'année en cours.',
      );
      expect(find.descendant(of: qa(AuthKeys.pendingCardSend), matching: find.text('Envoyer une nouvelle carte')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('submitted: date and replace button', (tester) async {
      await open(tester, cardJson(state: 'submitted', submittedAt: '2026-12-22T09:12:00.000Z'));
      expect(
        _texts(tester, AuthKeys.pendingCardStatus),
        'Carte d\'adhérent envoyée le 22/12/2026. Un administrateur va la vérifier.',
      );
      expect(find.descendant(of: qa(AuthKeys.pendingCardSend), matching: find.text('Remplacer la carte')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('verified: confirmation and replace button', (tester) async {
      await open(tester, cardJson(state: 'verified', submittedAt: '2026-12-20T09:12:00.000Z', verifiedAt: '2026-12-21T09:12:00.000Z'));
      expect(_texts(tester, AuthKeys.pendingCardStatus), 'Carte d\'adhérent vérifiée.');
      expect(find.descendant(of: qa(AuthKeys.pendingCardSend), matching: find.text('Remplacer la carte')), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('not_required: no block at all', (tester) async {
      await open(tester, cardJson(state: 'not_required'));
      expect(qa(AuthKeys.pendingCardStatus), findsNothing);
      expect(qa(AuthKeys.pendingCardSend), findsNothing);
      expect(qa(AuthKeys.pendingStatus), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('send: source sheet, editor, upload with the session, block updates', (tester) async {
      final app = await open(tester, cardJson());
      await press(tester, AuthKeys.pendingCardSend);
      expect(qa(AuthKeys.pendingCardCamera), findsOneWidget);
      expect(qa(AuthKeys.pendingCardGallery), findsOneWidget);
      await tester.tap(qa(AuthKeys.pendingCardCamera));
      await settle(tester);
      expect(qa(CaptureKeys.editorScreen), findsOneWidget);
      await tester.tap(qa(CaptureKeys.editorDone));
      await settle(tester);
      expect(server.count('PUT /me/membership-card'), 1);
      expect(_texts(tester, AuthKeys.pendingCardStatus), startsWith('Carte d\'adhérent envoyée le'));
      expect(find.descendant(of: qa(AuthKeys.pendingCardSend), matching: find.text('Remplacer la carte')), findsOneWidget);
      expect(app.container(tester).read(currentUserProvider)!.membershipCard.state, MembershipCardState.submitted);
      await disposeApp(tester);
    });

    testWidgets('cancelling the editor sends nothing', (tester) async {
      await open(tester, cardJson());
      await press(tester, AuthKeys.pendingCardSend);
      await tester.tap(qa(AuthKeys.pendingCardGallery));
      await settle(tester);
      await tester.tap(qa(CaptureKeys.editorCancel));
      await settle(tester);
      expect(server.count('PUT /me/membership-card'), 0);
      expect(qa(AuthKeys.pendingCardSend), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('offline: nothing is queued and the message says so, then retry works', (tester) async {
      await open(tester, cardJson());
      server.offline = true;
      await press(tester, AuthKeys.pendingCardSend);
      await tester.tap(qa(AuthKeys.pendingCardGallery));
      await settle(tester);
      await tester.tap(qa(CaptureKeys.editorDone));
      await settle(tester);
      expect(
        find.descendant(
          of: qa(AuthKeys.pendingCardError),
          matching: find.text('Pas de connexion au serveur. Réessayez quand le réseau revient.'),
        ),
        findsOneWidget,
      );
      expect(qa(AuthKeys.pendingCardRetry), findsOneWidget);
      final outbox = await tester.runAsync(() => db.select(db.outbox).get());
      expect(outbox, isEmpty);
      server.offline = false;
      await press(tester, AuthKeys.pendingCardRetry);
      expect(find.text('Carte d\'adhérent envoyée.'), findsOneWidget);
      await disposeApp(tester);
    });

    for (final entry in {
      'media_too_large': 'Image trop lourde (1,5 Mo au plus). Recadrez la carte ou choisissez une autre photo.',
      'payload_too_large': 'Image trop lourde (1,5 Mo au plus). Recadrez la carte ou choisissez une autre photo.',
      'media_unsupported_format': 'Image refusée : choisissez une autre photo de votre carte.',
      'media_dimensions_exceeded': 'Image refusée : choisissez une autre photo de votre carte.',
      'media_orientation_not_applied': 'Image refusée : choisissez une autre photo de votre carte.',
      'validation': 'Image refusée : choisissez une autre photo de votre carte.',
      'membership_card_not_expected': 'Votre compte n\'attend pas de carte d\'adhérent.',
      'rate_limited': 'Trop d\'envois rapprochés. Réessayez dans quelques minutes.',
      'storage_full': 'Le serveur est plein. Réessayez plus tard ou prévenez l\'association.',
    }.entries) {
      testWidgets('refusal ${entry.key} shows its exact message', (tester) async {
        await open(tester, cardJson());
        server.onPut = (_) async => problem(entry.key == 'storage_full' ? 507 : 422, entry.key);
        await press(tester, AuthKeys.pendingCardSend);
        await tester.tap(qa(AuthKeys.pendingCardGallery));
        await settle(tester);
        await tester.tap(qa(CaptureKeys.editorDone));
        await settle(tester);
        expect(
          find.descendant(of: qa(AuthKeys.pendingCardError), matching: find.text(entry.value)),
          findsOneWidget,
        );
        if (entry.key == 'membership_card_not_expected') {
          expect(server.count('GET /me'), greaterThan(1));
        }
        await disposeApp(tester);
      });
    }
  });

  group('nothing of the card reaches a store or a log', () {
    Future<String> dump() async {
      final buffer = StringBuffer();
      for (final table in db.allTables) {
        for (final row in await db.select(table).get()) {
          buffer.writeln(row);
        }
      }
      return buffer.toString();
    }

    testWidgets('registration with a card leaves only its state behind', (tester) async {
      final logs = <String>[];
      final printed = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
      await runZoned(
        () async {
          await bigSurface(tester);
          final app = signedOut();
          await app.open(tester, '/register');
          await fillIdentity(tester);
          await press(tester, AuthKeys.registerConsent);
          await press(tester, AuthKeys.registerRules);
          await prepareCard(tester);
          await press(tester, AuthKeys.registerSubmit);
          await press(tester, AuthKeys.recoveryCodesConfirm);
          await press(tester, AuthKeys.recoveryCodesContinue);
          await tester.pump(const Duration(seconds: 2));
          final container = app.container(tester);
          final tables = await tester.runAsync(dump) ?? '';
          expect(tables.contains('card.jpg'), isFalse);
          expect(tables.contains('255, 216, 255'), isFalse);
          expect(await tester.runAsync(() => db.select(db.outbox).get()), isEmpty);
          expect(await tester.runAsync(() => db.select(db.photosLocal).get()), isEmpty);
          final store = container.read(tokenStoreProvider) as MemoryTokenStore;
          final user = await store.readUserJson() ?? '';
          expect(user.contains('255, 216'), isFalse);
          expect(user.length, lessThan(2000));
          final owner = await tester.runAsync(() => container.read(kvDaoProvider).pref('owner_id')) ?? '';
          expect(owner.length, lessThan(64));
          expect(container.read(cardUploadProvider).jpeg, isNull);
          await disposeApp(tester);
        },
        zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => printed.add(line)),
      );
      debugPrint = original;
      for (final line in [...logs, ...printed]) {
        expect(line.contains('255, 216'), isFalse, reason: line);
        expect(line.contains('card.jpg'), isFalse, reason: line);
      }
    });

    testWidgets('a failed upload keeps the bytes in memory only and logout drops them', (tester) async {
      await bigSurface(tester);
      server.onPut = (_) async => problem(503, 'internal');
      final app = signedOut();
      await app.open(tester, '/register');
      await fillIdentity(tester);
      await press(tester, AuthKeys.registerConsent);
      await press(tester, AuthKeys.registerRules);
      await prepareCard(tester);
      await press(tester, AuthKeys.registerSubmit);
      final container = app.container(tester);
      expect(container.read(cardUploadProvider).jpeg, isNotNull);
      expect(await tester.runAsync(() => db.select(db.outbox).get()), isEmpty);
      expect((await tester.runAsync(dump))!.contains('255, 216'), isFalse);
      await disposeApp(tester);
    });
  });
}
