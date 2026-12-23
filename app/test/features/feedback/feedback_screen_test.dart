import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart' show SelectableText;
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/log/app_log.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/feedback/feedback_keys.dart';
import 'package:sauvbusard/features/feedback/feedback_launch.dart';
import 'package:sauvbusard/features/feedback/feedback_queue.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../auth/auth_support.dart';
import '../settings/settings_support.dart' show tapQa;

final _jpeg = Uint8List.fromList(img.encodeJpg(img.Image(width: 64, height: 64)));

class _Harness {
  _Harness({bool enabled = true}) {
    app = FeatureApp(
      db,
      (options) async {
        final path = options.uri.path.replaceFirst('/api/v1', '');
        if (path == '/reference') {
          return ok({...referenceJson(), 'feedback_enabled': enabled});
        }
        if (path == '/feedback') {
          feedbackCalls++;
          return feedbackReply(options);
        }
        return problem(404, 'not_found');
      },
      extra: [feedbackPhotoEncoderProvider.overrideWithValue((_) async => _jpeg)],
    );
  }

  final AppDatabase db = memoryDatabase();
  late final FeatureApp app;
  int feedbackCalls = 0;
  Reply Function(RequestOptions options) feedbackReply =
      (_) => (status: 201, body: {'reference': 42});

  String lastBody() {
    final request = app.requestsTo('/feedback', method: 'POST').last;
    return utf8.decode(app.adapter.bodies[request] ?? const [], allowMalformed: true);
  }

  Future<void> open(WidgetTester tester, {bool screenshot = true}) async {
    await tester.pumpWidget(app.build());
    await settle(tester);
    final container = app.container(tester);
    container.read(feedbackLaunchProvider.notifier).set(
          FeedbackLaunch(
            screenshot: screenshot
                ? DecodedPhoto(rgba: Uint8List(16 * 16 * 4), width: 16, height: 16)
                : null,
            route: '/nests/:id',
          ),
        );
    container.read(routerProvider).go('/settings/feedback');
    await settle(tester);
  }
}

Future<void> _describe(WidgetTester tester, String text) async {
  await tester.ensureVisible(field(FeedbackKeys.description));
  await tester.enterText(field(FeedbackKeys.description), text);
  await tester.pump();
}

void main() {
  setUp(() {
    AppLog.instance
      ..clear()
      ..add('I', 'login password=hunter2 at lat=48.69214 by obs_alice');
  });

  testWidgets('l\'aperçu montre le journal désensibilisé et le contexte', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await tapQa(tester, FeedbackKeys.preview);
    final logs = find.descendant(of: qa(FeedbackKeys.previewLogs), matching: find.byType(SelectableText));
    final shown = tester.widget<SelectableText>(logs).data!;
    expect(shown, contains('password=<secret>'));
    expect(shown, contains('lat=<coord>'));
    expect(shown, contains('<pseudo>'));
    expect(shown, isNot(contains('hunter2')));
    expect(shown, isNot(contains('obs_alice')));
    final context = tester
        .widget<SelectableText>(
          find.descendant(of: qa(FeedbackKeys.previewContext), matching: find.byType(SelectableText)),
        )
        .data!;
    expect(context, contains('route: /nests/:id'));
    expect(context, contains('device_class:'));
    await disposeApp(tester);
  });

  testWidgets('décocher le journal le retire de la requête ; capture jointe', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _describe(tester, 'La carte reste blanche');
    await tapQa(tester, FeedbackKeys.logs);
    await tapQa(tester, FeedbackKeys.send);
    expect(h.feedbackCalls, 1);
    final body = h.lastBody();
    expect(body, isNot(contains('name="logs"')));
    expect(body, contains('name="surface"'));
    expect(body, contains('name="category"\r\n\r\nbug'));
    expect('name="media"'.allMatches(body), hasLength(1));
    expect(body, contains('filename="1.jpg"'));
    expect(find.text('Merci ! Retour n° 42 envoyé.'), findsOneWidget);
    expect(qa(FeedbackKeys.openIssue), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('le journal coché part désensibilisé', (tester) async {
    final h = _Harness();
    await h.open(tester);
    await _describe(tester, 'Plantage');
    await tapQa(tester, FeedbackKeys.send);
    final body = h.lastBody();
    expect(body, contains('name="logs"'));
    expect(body, contains('password=<secret>'));
    expect(body, isNot(contains('hunter2')));
    expect(body, isNot(contains('48.69214')));
    await disposeApp(tester);
  });

  testWidgets('retirer la capture : aucun média envoyé', (tester) async {
    final h = _Harness();
    await h.open(tester);
    expect(qa(FeedbackKeys.screenshotPreview), findsOneWidget);
    await tapQa(tester, FeedbackKeys.screenshotRemove);
    expect(qa(FeedbackKeys.screenshotPreview), findsNothing);
    await _describe(tester, 'Une idée');
    await tapQa(tester, FeedbackKeys.categoryIdea);
    await tapQa(tester, FeedbackKeys.send);
    final body = h.lastBody();
    expect(body, isNot(contains('name="media"')));
    expect(body, contains('name="category"\r\n\r\nidea'));
    await disposeApp(tester);
  });

  testWidgets('description obligatoire', (tester) async {
    final h = _Harness();
    await h.open(tester, screenshot: false);
    await tapQa(tester, FeedbackKeys.send);
    expect(qa(FeedbackKeys.error), findsOneWidget);
    expect(h.feedbackCalls, 0);
    await disposeApp(tester);
  });

  testWidgets('hors ligne : le retour attend puis part au déclencheur de synchro', (tester) async {
    final h = _Harness();
    h.feedbackReply = (options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
    await h.open(tester);
    await _describe(tester, 'Envoyé sans réseau');
    await tapQa(tester, FeedbackKeys.send);
    expect(qa(FeedbackKeys.queued), findsOneWidget);
    expect(await h.db.select(h.db.feedbackOutbox).get(), hasLength(1));

    h.feedbackReply = (_) => (status: 201, body: {'reference': 7});
    final container = h.app.container(tester);
    container.read(feedbackFlushProvider);
    container.read(syncPhaseProvider.notifier).set(SyncPhase.syncing);
    await settle(tester);
    expect(h.feedbackCalls, 2);
    expect(await h.db.select(h.db.feedbackOutbox).get(), isEmpty);
    expect(h.lastBody(), contains('Envoyé sans réseau'));
    await disposeApp(tester);
  });

  testWidgets('refus 422 : le formulaire reste modifiable, rien en file', (tester) async {
    final h = _Harness();
    h.feedbackReply = (_) => problem(422, 'validation');
    await h.open(tester);
    await _describe(tester, 'Refusé');
    await tapQa(tester, FeedbackKeys.send);
    expect(qa(FeedbackKeys.error), findsOneWidget);
    expect(qa(FeedbackKeys.send), findsOneWidget);
    expect(await h.db.select(h.db.feedbackOutbox).get(), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('fonction coupée côté serveur', (tester) async {
    final h = _Harness(enabled: false);
    await h.open(tester);
    expect(qa(FeedbackKeys.disabled), findsOneWidget);
    expect(qa(FeedbackKeys.send), findsNothing);
    await disposeApp(tester);
  });
}
