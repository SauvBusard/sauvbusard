import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/photo_source.dart';
import 'package:sauvbusard/features/auth/membership_card_encode.dart';
import 'package:sauvbusard/features/auth/membership_card_upload.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';
import '../capture/ancillary_support.dart' show samplePhoto;
import 'auth_support.dart';

List<String> _markers(Uint8List jpeg) {
  final found = <String>[];
  var i = 2;
  while (i + 4 <= jpeg.length && jpeg[i] == 0xFF) {
    final marker = jpeg[i + 1];
    if (marker == 0xDA) break;
    found.add(marker.toRadixString(16));
    i += 2 + ((jpeg[i + 2] << 8) | jpeg[i + 3]);
  }
  return found;
}

bool _contains(Uint8List body, Uint8List needle) {
  for (var i = 0; i + needle.length <= body.length; i++) {
    var same = true;
    for (var j = 0; j < needle.length && same; j++) {
      same = body[i + j] == needle[j];
    }
    if (same) return true;
  }
  return false;
}

void main() {
  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));

  group('encodeMembershipCard', () {
    testWidgets('caps the long side at 2048, stays under 1.5 MiB, keeps no EXIF', (tester) async {
      await tester.runAsync(() async {
        final jpeg = await encodeMembershipCard(samplePhoto(width: 4000, height: 3000));
        expect(jpeg.sublist(0, 2), [0xFF, 0xD8]);
        expect(jpeg.length, lessThanOrEqualTo(1572864));
        final decoded = img.decodeJpg(jpeg)!;
        expect((decoded.width, decoded.height), (2048, 1536));
        expect(decoded.exif.isEmpty, isTrue);
        expect(_markers(jpeg), isNot(contains('e1')));
      });
    });

    testWidgets('keeps a small image as is and refuses a short side under 64 px', (tester) async {
      await tester.runAsync(() async {
        final jpeg = await encodeMembershipCard(samplePhoto(width: 400, height: 260));
        final decoded = img.decodeJpg(jpeg)!;
        expect((decoded.width, decoded.height), (400, 260));
        await expectLater(
          encodeMembershipCard(samplePhoto(width: 600, height: 63)),
          throwsA(isA<PhotoTooSmallException>()),
        );
      });
    });
  });

  group('cardUploadErrorMessage', () {
    ApiException refusal(int status, String code) =>
        ApiException.problem(Problem(status: status, code: code));

    test('maps every refusal code to its exact message', () {
      final e = t.auth.card.errors;
      expect(cardUploadErrorMessage(refusal(413, 'payload_too_large')), e.too_large);
      expect(cardUploadErrorMessage(refusal(422, 'media_too_large')), e.too_large);
      for (final code in [
        'media_unsupported_format',
        'media_dimensions_exceeded',
        'media_orientation_not_applied',
        'validation',
      ]) {
        expect(cardUploadErrorMessage(refusal(422, code)), e.refused, reason: code);
      }
      expect(cardUploadErrorMessage(refusal(409, 'membership_card_not_expected')), e.not_expected);
      expect(cardUploadErrorMessage(refusal(429, 'rate_limited')), e.rate_limited);
      expect(cardUploadErrorMessage(refusal(507, 'storage_full')), e.storage_full);
      expect(cardUploadErrorMessage(const ApiException.network()), e.network);
      expect(cardUploadErrorMessage(refusal(503, 'internal')), e.network);
      expect(cardUploadErrorMessage(refusal(404, 'nope')), e.generic);
      expect(e.too_large, 'Image trop lourde (1,5 Mo au plus). Recadrez la carte ou choisissez une autre photo.');
      expect(e.network, 'Pas de connexion au serveur. Réessayez quand le réseau revient.');
    });
  });

  group('CardUploadController', () {
    late AppDatabase db;
    late ProviderContainer container;
    late List<RequestOptions> requests;
    late List<Uint8List> sent;
    late Future<Reply> Function(RequestOptions) onPut;
    var me = userJson(status: 'pending', card: cardJson());

    final jpeg = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3, 4, 0xFF, 0xD9]);

    Future<Reply> accept(RequestOptions _) async {
      final card = cardJson(state: 'submitted', submittedAt: '2026-12-22T09:12:00.000Z');
      me = userJson(status: 'pending', card: card);
      return ok(card);
    }

    setUp(() {
      db = memoryDatabase();
      requests = [];
      sent = [];
      me = userJson(status: 'pending', card: cardJson());
      onPut = accept;
      late final FakeAdapter adapter;
      adapter = FakeAdapter((options) async {
        requests.add(options);
        final path = options.uri.path.replaceFirst('/api/v1', '');
        if (options.method == 'PUT' && path == '/me/membership-card') {
          sent.add(adapter.bodies[options]!);
          return onPut(options);
        }
        if (options.method == 'GET' && path == '/me') return ok(me);
        return problem(404, 'not_found');
      });
      final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
      container = ProviderContainer(
        overrides: [
          ...testOverrides(db, session: SessionSignedIn(Me.fromJson(me))),
          dioProvider.overrideWithValue(dio),
        ],
      );
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    CardUploadState read() => container.read(cardUploadProvider);

    Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('uploads once as a multipart file, then marks the card submitted', () async {
      container.listen(cardUploadProvider, (_, _) {});
      await container.read(cardUploadProvider.notifier).send(jpeg);
      expect(read().phase, CardUploadPhase.done);
      expect(read().jpeg, isNull);
      expect(sent.length, 1);
      expect(_contains(sent.single, jpeg), isTrue);
      final upload = requests.firstWhere((r) => r.method == 'PUT');
      expect((upload.data as FormData).files.single.key, 'file');
      expect((upload.data as FormData).files.single.value.contentType.toString(), 'image/jpeg');
      await pump();
      final card = container.read(currentUserProvider)!.membershipCard;
      expect(card.state, MembershipCardState.submitted);
    });

    test('a failed upload keeps the image in memory and retry sends the same bytes', () async {
      container.listen(cardUploadProvider, (_, _) {});
      var calls = 0;
      onPut = (options) async {
        calls++;
        if (calls == 1) return problem(503, 'internal');
        return accept(options);
      };
      final controller = container.read(cardUploadProvider.notifier);
      await controller.send(jpeg);
      expect(read().phase, CardUploadPhase.failed);
      expect(read().canRetry, isTrue);
      expect(cardUploadErrorMessage(read().failure), t.auth.card.errors.network);
      await controller.retry();
      expect(read().phase, CardUploadPhase.done);
      expect(sent.length, 2);
      expect(sent.every((body) => _contains(body, jpeg)), isTrue);
    });

    test('a refusal is reported with its code and release drops the image', () async {
      container.listen(cardUploadProvider, (_, _) {});
      onPut = (_) async => problem(422, 'media_unsupported_format');
      final controller = container.read(cardUploadProvider.notifier);
      await controller.send(jpeg);
      expect(cardUploadErrorMessage(read().failure), t.auth.card.errors.refused);
      controller.release();
      expect(read().phase, CardUploadPhase.idle);
      expect(read().jpeg, isNull);
      await controller.retry();
      expect(sent.length, 1);
    });

    test('membership_card_not_expected rereads the account', () async {
      container.listen(cardUploadProvider, (_, _) {});
      onPut = (_) async => problem(409, 'membership_card_not_expected');
      me = userJson(status: 'pending', card: cardJson(state: 'not_required'));
      await container.read(cardUploadProvider.notifier).send(jpeg);
      await pump();
      expect(requests.where((r) => r.method == 'GET' && r.uri.path.endsWith('/me')), isNotEmpty);
      expect(container.read(currentUserProvider)!.membershipCard.state, MembershipCardState.notRequired);
    });

    test('a second send while uploading is ignored', () async {
      container.listen(cardUploadProvider, (_, _) {});
      final gate = Completer<Reply>();
      onPut = (_) => gate.future;
      final controller = container.read(cardUploadProvider.notifier);
      final first = controller.send(jpeg);
      await pump();
      expect(read().phase, CardUploadPhase.uploading);
      await controller.send(jpeg);
      gate.complete(ok(cardJson(state: 'submitted')));
      await first;
      expect(sent.length, 1);
    });

    test('a new session starts from an empty state', () async {
      container.listen(cardUploadProvider, (_, _) {});
      onPut = (_) async => problem(503, 'internal');
      await container.read(cardUploadProvider.notifier).send(jpeg);
      expect(read().jpeg, isNotNull);
      container.read(sessionProvider.notifier).updateUser(
        Me.fromJson({...me, 'id': '018f0000-0000-7000-8000-000000000002'}),
      );
      await pump();
      expect(read().phase, CardUploadPhase.idle);
      expect(read().jpeg, isNull);
    });
  });

  group('TransientPhotoSource', () {
    late Directory temporary;
    late Directory elsewhere;

    setUp(() async {
      temporary = await Directory.systemTemp.createTemp('sb_cache');
      elsewhere = await Directory.systemTemp.createTemp('sb_docs');
    });
    tearDown(() async {
      await temporary.delete(recursive: true);
      await elsewhere.delete(recursive: true);
    });

    test('deletes the picked file from the cache once its bytes are read', () async {
      final file = File('${temporary.path}/pick.jpg')..writeAsBytesSync([0xFF, 0xD8, 9]);
      final source = TransientPhotoSource(
        pickFile: (_) async => XFile(file.path),
        temporaryDirectory: () async => temporary,
      );
      final picked = await source.pick(PhotoOrigin.camera);
      expect(picked!.bytes, [0xFF, 0xD8, 9]);
      expect(file.existsSync(), isFalse);
      expect(temporary.listSync(), isEmpty);
    });

    test('never deletes a file the user owns outside the cache', () async {
      final file = File('${elsewhere.path}/mine.jpg')..writeAsBytesSync([0xFF, 0xD8]);
      final source = TransientPhotoSource(
        pickFile: (_) async => XFile(file.path),
        temporaryDirectory: () async => temporary,
      );
      await source.pick(PhotoOrigin.gallery);
      expect(file.existsSync(), isTrue);
    });

    test('a cancelled pick returns null', () async {
      final source = TransientPhotoSource(
        pickFile: (_) async => null,
        temporaryDirectory: () async => temporary,
      );
      expect(await source.pick(PhotoOrigin.gallery), isNull);
    });
  });
}
