import 'package:dio/dio.dart';
import 'package:sauvbusard/core/api/models.dart';

const obsId = '018f4444-0000-7000-8000-000000000001';
const nestId = '018f4444-0000-7000-8000-000000000002';
const photoId = '018f4444-0000-7000-8000-000000000003';
const videoId = '018f4444-0000-7000-8000-000000000004';
const visitId = '018f4444-0000-7000-8000-000000000005';

Map<String, Object?> trashJson(
  String type,
  String id,
  String label, {
  required DateTime deletedAt,
  String? parentType,
  String? parentId,
}) => {
  'type': type,
  'id': id,
  'author_id': '018f0000-0000-7000-8000-000000000001',
  'author_pseudonym': 'obs_alice',
  'label': label,
  'deleted_at': deletedAt.toUtc().toIso8601String(),
  'purge_at': deletedAt.toUtc().add(const Duration(days: 90)).toIso8601String(),
  'parent_type': parentType,
  'parent_id': parentId,
  'bytes': null,
  'url_thumb': null,
};

final DateTime fixedNow = DateTime.utc(2026, 6, 15, 8);

List<Map<String, Object?>> sampleTrash() => [
  trashJson(
    'observation',
    obsId,
    'Busard cendré, 14/06/2026',
    deletedAt: fixedNow.subtract(const Duration(days: 3)),
  ),
  trashJson(
    'nest',
    nestId,
    'Nid de Busard Saint-Martin, saison 2026',
    deletedAt: fixedNow.subtract(const Duration(days: 40)),
  ),
  trashJson(
    'photo',
    photoId,
    'Photo de Busard cendré, 12/06/2026',
    deletedAt: fixedNow.subtract(const Duration(days: 80)),
    parentType: 'observation',
    parentId: obsId,
  ),
  trashJson(
    'video',
    videoId,
    'Vidéo de Busard des roseaux, 10/06/2026',
    deletedAt: fixedNow.subtract(const Duration(days: 88, hours: 12)),
    parentType: 'nest',
    parentId: nestId,
  ),
];

List<TrashItem> sampleItems() => [
  for (final json in sampleTrash()) TrashItem.tryParse(json)!,
];

class TrashServer {
  TrashServer({List<Map<String, Object?>>? items})
    : items = items ?? sampleTrash();

  final List<Map<String, Object?>> items;
  final List<String> log = [];
  bool offline = false;
  bool failList = false;
  String? restoreRefusal;
  int pageSize = 100;

  Future<({int status, Object? body})> handle(RequestOptions options) async {
    final method = options.method;
    final path = options.uri.path.replaceFirst('/api/v1', '');
    log.add('$method $path');
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    if (method == 'GET' && path == '/me/trash') {
      if (failList) return (status: 500, body: _problem(500, 'internal'));
      final cursor =
          int.tryParse(options.uri.queryParameters['cursor'] ?? '') ?? 0;
      final page = items.skip(cursor).take(pageSize).toList();
      final next = cursor + page.length;
      return (
        status: 200,
        body: {
          'items': page,
          'next_cursor': next < items.length ? '$next' : null,
        },
      );
    }
    if (method == 'POST' && path.endsWith('/restore')) {
      if (restoreRefusal != null) {
        return (status: 422, body: _problem(422, restoreRefusal!));
      }
      _remove(path.split('/')[3]);
      return (status: 204, body: null);
    }
    if (method == 'DELETE' && path == '/me/trash') {
      items.clear();
      return (status: 204, body: null);
    }
    if (method == 'DELETE' && path.startsWith('/trash/')) {
      _remove(path.split('/')[3]);
      return (status: 204, body: null);
    }
    return (status: 200, body: <String, Object?>{});
  }

  void _remove(String id) => items.removeWhere((i) => i['id'] == id);
}

Map<String, Object?> _problem(int status, String code) => {
  'type': 'about:blank',
  'title': code,
  'status': status,
  'code': code,
};
