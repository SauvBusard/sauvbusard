import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

typedef MediaReply = ({int status, Object? body, Map<String, String> headers});

MediaReply reply(
  int status,
  Object? body, {
  Map<String, String> headers = const {},
}) => (status: status, body: body, headers: headers);

Map<String, Object?> problem(int status, String code, {String? detail}) => {
  'type': 'about:blank',
  'title': code,
  'status': status,
  'code': code,
  'detail': ?detail,
};

class MediaAdapter implements HttpClientAdapter {
  MediaAdapter(this.handler);

  final MediaReply Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final result = handler(options);
    return ResponseBody.fromString(
      jsonEncode(result.body),
      result.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        for (final e in result.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class FakeVideoServer {
  FakeVideoServer({this.id = '', this.total = 0, this.sha = ''});

  String id;
  int total;
  String sha;
  bool created = false;
  bool ready = false;
  final List<int> received = [];
  final List<String> ranges = [];
  int chunks = 0;
  MediaReply? Function(RequestOptions options)? override;
  String? refuseAtEnd;
  int transientFinalisationFailures = 0;

  Map<String, Object?> record() => {
    'id': id,
    'observation_id': null,
    'nest_id': null,
    'author_id': 'user-1',
    'status': ready ? 'ready' : 'uploading',
    'bytes': total,
    'received_bytes': received.length,
    'width': ready ? 1280 : null,
    'height': ready ? 720 : null,
    'rotation': ready ? 0 : null,
    'duration_ms': ready ? 12000 : null,
    'frame_rate': ready ? 30.0 : null,
    'codec': ready ? 'avc1.640028' : null,
    'poster_width': 1280,
    'poster_height': 720,
    'created_at': '2026-06-15T08:00:00Z',
    'ready_at': ready ? '2026-06-15T09:00:00Z' : null,
    'url_poster_thumb': '/api/v1/videos/$id/poster?size=thumb',
    'url_poster': '/api/v1/videos/$id/poster',
    'content_url': ready ? '/api/v1/videos/$id/content?exp=1&u=u&sig=s' : null,
    'content_url_expires_at': ready ? '2026-06-15T10:00:00Z' : null,
    'under_review': false,
  };

  MediaReply handle(RequestOptions options) {
    final custom = override?.call(options);
    if (custom != null) return custom;
    final path = options.uri.path;
    if (options.method == 'POST' && path.endsWith('/videos')) {
      created = true;
      return reply(received.isEmpty ? 201 : 200, record());
    }
    if (options.method == 'PUT' && path.endsWith('/content')) {
      final data = options.data as Uint8List;
      final range = options.headers['Content-Range'] as String;
      ranges.add(range);
      final match = RegExp(r'bytes (\d+)-(\d+)/(\d+)').firstMatch(range)!;
      final start = int.parse(match.group(1)!);
      final end = int.parse(match.group(2)!);
      if (received.length == total && !ready && end + 1 == total) {
        return _finalise();
      }
      if (start != received.length) {
        return reply(
          409,
          problem(409, 'upload_offset_mismatch'),
          headers: {'Upload-Offset': '${received.length}'},
        );
      }
      chunks++;
      received.addAll(data);
      if (received.length == total) return _finalise();
      return reply(200, record());
    }
    return reply(404, problem(404, 'not_found'));
  }

  MediaReply _finalise() {
    if (transientFinalisationFailures > 0) {
      transientFinalisationFailures--;
      return reply(500, problem(500, 'internal'));
    }
    final refusal = refuseAtEnd;
    if (refusal != null) {
      received.clear();
      return reply(422, problem(422, refusal));
    }
    if (sha256.convert(received).toString() != sha) {
      received.clear();
      return reply(422, problem(422, 'upload_checksum_mismatch'));
    }
    ready = true;
    return reply(200, record());
  }
}
