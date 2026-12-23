import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/api_client.dart';
import '../../core/api/auth_interceptor.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/log/app_log.dart';
import '../../core/sync/sync_engine.dart';

enum FeedbackCategory { bug, idea, question }

class FeedbackMediaFile {
  const FeedbackMediaFile({required this.path, this.video = false, this.screenshot = false});

  factory FeedbackMediaFile.fromJson(Map<String, dynamic> json) => FeedbackMediaFile(
    path: json['path'] as String,
    video: json['video'] == true,
    screenshot: json['screenshot'] == true,
  );

  final String path;
  final bool video;
  final bool screenshot;

  Map<String, dynamic> toJson() => {'path': path, 'video': video, 'screenshot': screenshot};
}

class FeedbackReport {
  const FeedbackReport({
    required this.id,
    required this.category,
    required this.description,
    this.steps,
    required this.context,
    this.logs,
    this.media = const [],
  });

  final String id;
  final FeedbackCategory category;
  final String description;
  final String? steps;
  final Map<String, String> context;
  final String? logs;
  final List<FeedbackMediaFile> media;
}

sealed class FeedbackOutcome {
  const FeedbackOutcome();
}

class FeedbackSent extends FeedbackOutcome {
  const FeedbackSent(this.reference, this.url);

  final int reference;
  final String? url;
}

class FeedbackQueued extends FeedbackOutcome {
  const FeedbackQueued();
}

class FeedbackRejected extends FeedbackOutcome {
  const FeedbackRejected(this.error);

  final ApiException error;
}

bool feedbackRetryable(ApiException e) {
  if (e.isNetwork || e.kind == ApiFailureKind.unexpected) return true;
  final status = e.status ?? 0;
  return status >= 500 || status == 429 || status == 401 || status == 0;
}

FormData feedbackForm(FeedbackReport report) {
  final form = FormData();
  form.fields
    ..add(MapEntry('id', report.id))
    ..add(const MapEntry('surface', 'app'))
    ..add(MapEntry('category', report.category.name))
    ..add(MapEntry('description', report.description))
    ..add(MapEntry('context', jsonEncode(report.context)));
  final steps = report.steps;
  if (steps != null && steps.isNotEmpty) form.fields.add(MapEntry('steps', steps));
  final logs = report.logs;
  if (logs != null) form.fields.add(MapEntry('logs', logs));
  var n = 0;
  for (final m in report.media) {
    if (m.screenshot) {
      form.files.add(
        MapEntry(
          'screenshot',
          MultipartFile.fromFileSync(
            m.path,
            filename: 'screenshot.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
        ),
      );
      continue;
    }
    n++;
    form.files.add(
      MapEntry(
        'media',
        MultipartFile.fromFileSync(
          m.path,
          filename: m.video ? '$n.mp4' : '$n.jpg',
          contentType: m.video ? DioMediaType('video', 'mp4') : DioMediaType('image', 'jpeg'),
        ),
      ),
    );
  }
  return form;
}

Future<FeedbackSent> postFeedback(ApiClient api, FeedbackReport report) async {
  try {
    return await _postOnce(api, report);
  } on ApiException catch (e) {
    if (e.status != 401 || await api.tokens.refresh() == null) rethrow;
    return _postOnce(api, report);
  }
}

Future<FeedbackSent> _postOnce(ApiClient api, FeedbackReport report) async {
  final Response<dynamic> response;
  try {
    response = await api.dio.post<dynamic>(
      '/feedback',
      data: feedbackForm(report),
      options: singleAttemptOptions(sendTimeout: const Duration(minutes: 5)),
    );
  } on DioException catch (e) {
    throw apiExceptionFromDio(e);
  } on ApiException {
    rethrow;
  } on Object catch (e) {
    throw ApiException.unexpected(e);
  }
  final status = response.statusCode ?? 0;
  if (status < 200 || status >= 300) throw apiExceptionFromResponse(response);
  final data = response.data as Map<String, dynamic>;
  return FeedbackSent((data['reference'] as num).toInt(), data['url'] as String?);
}

class FeedbackPreview {
  const FeedbackPreview({required this.title, required this.body});

  final String title;
  final String body;
}

Future<FeedbackPreview> fetchFeedbackPreview(
  ApiClient api, {
  required FeedbackCategory category,
  required String description,
  String? steps,
  required Map<String, String> context,
  String? logs,
  required bool screenshot,
  required int attachments,
}) async {
  final Response<dynamic> response;
  try {
    response = await api.dio.post<dynamic>(
      '/feedback/preview',
      data: {
        'surface': 'app',
        'category': category.name,
        'description': description,
        'steps': ?steps,
        'context': context,
        'logs': ?logs,
        'screenshot': screenshot,
        'attachments': attachments,
      },
    );
  } on DioException catch (e) {
    throw apiExceptionFromDio(e);
  }
  final status = response.statusCode ?? 0;
  if (status < 200 || status >= 300) throw apiExceptionFromResponse(response);
  final data = response.data as Map<String, dynamic>;
  return FeedbackPreview(title: data['title'] as String, body: data['body'] as String);
}

final feedbackDirectoryProvider = Provider<Future<Directory>>((ref) async {
  final Directory base;
  if (ref.watch(appConfigProvider).fakeDevice) {
    base = await Directory.systemTemp.createTemp('sb_feedback');
  } else {
    base = await getApplicationSupportDirectory();
  }
  return Directory('${base.path}/feedback').create(recursive: true);
});

Future<Directory> feedbackMediaDirectory(Future<Directory> root, String id) async =>
    Directory('${(await root).path}/$id').create(recursive: true);

class FeedbackQueue {
  FeedbackQueue(this._ref);

  final Ref _ref;
  Future<void>? _flushing;
  String? activeDraft;

  AppDatabase get _db => _ref.read(appDatabaseProvider);

  bool get _canSend {
    final session = _ref.read(sessionProvider);
    return session is SessionSignedIn && !session.user.deletionPending;
  }

  Future<FeedbackOutcome> submit(FeedbackReport report) async {
    await _db.into(_db.feedbackOutbox).insertOnConflictUpdate(
          FeedbackOutboxCompanion.insert(
            id: report.id,
            category: report.category.name,
            description: report.description,
            steps: Value(report.steps),
            context: jsonEncode(report.context),
            logs: Value(report.logs),
            media: jsonEncode([for (final m in report.media) m.toJson()]),
            createdAt: _ref.read(clockProvider).now().toUtc(),
          ),
        );
    await _flushing;
    try {
      final sent = await postFeedback(_ref.read(apiClientProvider), report);
      await _forget(report.id);
      return sent;
    } on ApiException catch (e) {
      if (feedbackRetryable(e)) return const FeedbackQueued();
      await (_db.delete(_db.feedbackOutbox)..where((r) => r.id.equals(report.id))).go();
      return FeedbackRejected(e);
    }
  }

  Future<void> _forget(String id) async {
    await (_db.delete(_db.feedbackOutbox)..where((r) => r.id.equals(id))).go();
    final root = await _ref.read(feedbackDirectoryProvider);
    final dir = Directory('${root.path}/$id');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  FeedbackReport _report(FeedbackOutboxData row) => FeedbackReport(
        id: row.id,
        category: FeedbackCategory.values.byName(row.category),
        description: row.description,
        steps: row.steps,
        context: {
          for (final e in (jsonDecode(row.context) as Map<String, dynamic>).entries)
            e.key: '${e.value}',
        },
        logs: row.logs,
        media: [
          for (final m in jsonDecode(row.media) as List<dynamic>)
            FeedbackMediaFile.fromJson(m as Map<String, dynamic>),
        ],
      );

  Future<void> flush() => _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    if (!_canSend) return;
    final rows = await _db.select(_db.feedbackOutbox).get();
    for (final row in rows) {
      try {
        final sent = await postFeedback(_ref.read(apiClientProvider), _report(row));
        AppLog.instance.add('I', 'retour envoyé n° ${sent.reference}');
        await _forget(row.id);
      } on ApiException catch (e) {
        if (feedbackRetryable(e)) return;
        AppLog.instance.add('W', 'retour refusé ${e.code}');
        await _forget(row.id);
      } on FileSystemException {
        await _forget(row.id);
      }
    }
    await _sweep();
  }

  Future<void> _sweep() async {
    final kept = {
      for (final r in await _db.select(_db.feedbackOutbox).get()) r.id,
      ?activeDraft,
    };
    final root = await _ref.read(feedbackDirectoryProvider);
    await for (final entry in root.list()) {
      final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (entry is Directory && !kept.contains(name)) {
        await entry.delete(recursive: true);
      }
    }
  }

  Stream<int> watchCount() =>
      _db.select(_db.feedbackOutbox).watch().map((rows) => rows.length);
}

final feedbackQueueProvider = Provider<FeedbackQueue>(FeedbackQueue.new);

final feedbackFlushProvider = Provider<void>((ref) {
  final queue = ref.watch(feedbackQueueProvider);
  ref.listen(onlineProvider, (previous, next) {
    if (previous?.value == false && next.value == true) queue.flush();
  });
  ref.listen(syncPhaseProvider, (previous, next) {
    if (next == SyncPhase.syncing) queue.flush();
  });
  ref.listen(currentUserProvider, (previous, next) {
    if (previous == null && next != null) queue.flush();
  });
  Future<void>.microtask(queue.flush);
});
