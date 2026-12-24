import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/photo_source.dart';

import '../../support/fake_adapter.dart';
import '../../support/feature_app.dart';
import 'auth_support.dart';

Uint8List drawnCard({int width = 640, int height = 400}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(236, 241, 230));
  img.fillRect(
    image,
    x1: 24,
    y1: 24,
    x2: width - 24,
    y2: height ~/ 3,
    color: img.ColorRgb8(70, 120, 90),
  );
  img.drawString(image, 'Camille Exemple', font: img.arial24, x: 32, y: height ~/ 2);
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}

class StubPhotoSource implements PhotoSource {
  StubPhotoSource(this.bytes);

  final Uint8List bytes;
  int pickCount = 0;

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) async {
    pickCount++;
    return PickedPhoto(bytes: bytes, name: 'card.jpg');
  }
}

class ScriptedPhotoSource implements PhotoSource {
  ScriptedPhotoSource(this.steps);

  final List<Object?> steps;
  final origins = <PhotoOrigin>[];

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) async {
    origins.add(origin);
    final step = steps.removeAt(0);
    if (step is ImageIntakeException) throw step.withOrigin(origin);
    if (step is Exception || step is Error) throw step!;
    return PickedPhoto(bytes: step! as Uint8List, name: 'card.jpg');
  }
}

class CardServer {
  CardServer({this.required = true, this.status = 'pending', Map<String, dynamic>? card})
    : card = card ?? cardJson();

  bool required;
  String status;
  Map<String, dynamic> card;
  bool offline = false;
  Uint8List? stored;
  Future<Reply> Function(RequestOptions options)? onPut;
  late FakeAdapter adapter;
  final List<String> log = [];

  Map<String, dynamic> get me => userJson(status: status, card: card);

  Reply accept() {
    card = cardJson(state: 'submitted', submittedAt: '2026-12-22T09:12:00.000Z');
    return ok(card);
  }

  Future<Reply> handle(RequestOptions options) async {
    final path = options.uri.path.replaceFirst('/api/v1', '');
    log.add('${options.method} $path');
    if (offline && path != '/reference') {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    switch ('${options.method} $path') {
      case 'GET /reference':
        return ok(referenceJson(cardRequired: required));
      case 'POST /auth/register':
        return ok(tokenJson(user: me, codes: codes10));
      case 'GET /me':
        return ok(me);
      case 'PUT /me/membership-card':
        return (onPut ?? (_) async => accept())(options);
      case 'GET /me/membership-card':
        final bytes = stored;
        return bytes == null ? problem(404, 'not_found') : (status: 200, body: bytes);
    }
    return problem(404, 'not_found');
  }

  FeatureApp app(
    AppDatabase db, {
    required SessionState session,
    List<Override> extra = const [],
  }) {
    final built = FeatureApp(db, handle, session: session, extra: extra);
    adapter = built.adapter;
    return built;
  }

  int count(String request) => log.where((l) => l == request).length;
}

Me pendingUser(Map<String, dynamic> card) => Me.fromJson(userJson(status: 'pending', card: card));

Me activeUser(Map<String, dynamic> card) => Me.fromJson(userJson(card: card));

Uint8List filePart(Uint8List body) {
  int find(List<int> needle, {int from = 0, bool last = false}) {
    final range = last
        ? [for (var i = body.length - needle.length; i >= from; i--) i]
        : [for (var i = from; i <= body.length - needle.length; i++) i];
    for (final i in range) {
      var same = true;
      for (var j = 0; j < needle.length && same; j++) {
        same = body[i + j] == needle[j];
      }
      if (same) return i;
    }
    return -1;
  }

  final start = find([13, 10, 13, 10]) + 4;
  final end = find([13, 10, 45, 45], from: start, last: true);
  return Uint8List.sublistView(body, start, end);
}
