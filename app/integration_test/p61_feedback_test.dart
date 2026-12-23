import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart' show SelectableText;
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

final _coordinate = RegExp(r'\d{1,3}\.\d{4,}');

String get _fakeUrl {
  final url = Platform.environment['QA_FAKE_GITHUB_URL'];
  if (url == null || url.isEmpty) throw TestFailure('QA_FAKE_GITHUB_URL absent');
  return url;
}

String selectableIn(WidgetTester tester, String key) => [
      for (final e in find.descendant(of: byQa(key), matching: find.byType(SelectableText)).evaluate())
        (e.widget as SelectableText).data ?? '',
    ].join('\n');

Future<List<Map<String, dynamic>>> fakeRequests(WidgetTester tester) async {
  final raw = await QaApi(baseUrl: _fakeUrl).get(tester, '/__requests');
  return [for (final r in raw! as List<dynamic>) r as Map<String, dynamic>];
}

List<Map<String, dynamic>> issuesOf(List<Map<String, dynamic>> requests) => [
      for (final r in requests)
        if (r['method'] == 'POST' && (r['path'] as String).endsWith('/issues')) r,
    ];

Future<List<Map<String, dynamic>>> waitIssues(WidgetTester tester, int count) async {
  final deadline = DateTime.now().add(qaWait() * 2);
  while (true) {
    final requests = await fakeRequests(tester);
    if (issuesOf(requests).length >= count) return requests;
    if (DateTime.now().isAfter(deadline)) {
      fail('faux GitHub : ${issuesOf(requests).length} ticket(s) au lieu de $count');
    }
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  initBinding();

  testWidgets('P61 Signaler un problème — app', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final run = uniqueRun();

    await qaStep(tester, 'P61.01', 'Appui long sur l\'aide de la carte : formulaire avec capture', () async {
      await waitFor(tester, byQa('shell.help'));
      await tester.longPress(byQa('shell.help'));
      await waitFor(tester, byQa('feedback.screen'));
      await waitFor(tester, byQa('feedback.screenshot.preview'), timeout: qaWait() * 2);
      await expectTextIn(tester, 'feedback.screenshot', contains('dépôt privé'));
      expect(isActive(tester, 'feedback.category.bug'), isTrue);
    });

    await qaStep(tester, 'P61.02', 'Aperçu : contexte et journal désensibilisés', () async {
      await tapQa(tester, 'feedback.preview');
      await waitFor(tester, byQa('feedback.preview.logs'));
      final logs = selectableIn(tester, 'feedback.preview.logs');
      expect(logs, contains('HTTP '));
      expect(logs, isNot(contains('obs_alice')));
      expect(logs, isNot(contains('Bearer ey')));
      expect(_coordinate.hasMatch(logs), isFalse);
      final context = selectableIn(tester, 'feedback.preview.context');
      expect(context, contains('route: /map'));
      expect(context, contains('network: online'));
    });

    await qaStep(tester, 'P61.03', 'Envoyer un bug : numéro de retour sans lien', () async {
      await enterQa(tester, 'feedback.description', 'La carte reste blanche $run');
      await enterQa(tester, 'feedback.steps', 'Ouvrir la carte puis zoomer');
      await tapQa(tester, 'feedback.send');
      await waitFor(tester, byQa('feedback.done'), timeout: qaWait() * 2);
      await expectTextIn(tester, 'feedback.done', matches(RegExp(r'Retour n° \d+ envoyé')));
      await expectAbsent(tester, 'feedback.open_issue');
    });

    await qaStep(tester, 'P61.04', 'Le faux GitHub a reçu un ticket privé désensibilisé', () async {
      final requests = await waitIssues(tester, 1);
      final issue = issuesOf(requests).single;
      final body = issue['body'] as Map<String, dynamic>;
      expect(issue['authorization'], isNotNull);
      expect(body['labels'], unorderedEquals(['bug', 'app']));
      expect(body['title'] as String, startsWith('[app] Bug : '));
      final text = body['body'] as String;
      expect(text, contains('Contexte technique'));
      expect(text, contains(run));
      expect(text, contains('Auteur : r-'));
      expect(text, isNot(contains('obs_alice')));
      expect(text, isNot(contains('Bearer')));
      expect(_coordinate.hasMatch(text), isFalse);
      final puts = [
        for (final r in requests)
          if (r['method'] == 'PUT' && (r['path'] as String).contains('/contents/media/')) r,
      ];
      expect(puts, hasLength(1));
      final put = puts.single['body'] as Map<String, dynamic>;
      expect(put['content_magic'] as String, startsWith('ffd8'));
      expect(put['content_has_exif'], isFalse);
      expect(jsonEncode(requests), isNot(contains('obs_alice')));
    });

    await qaStep(tester, 'P61.05', 'Réglages › Aide : hors ligne, sans journal ni capture, envoi au retour du réseau', () async {
      await tapQa(tester, 'feedback.close');
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.feedback');
      await waitFor(tester, byQa('feedback.screen'));
      await waitFor(tester, byQa('feedback.screenshot.preview'), timeout: qaWait() * 2);
      await tapQa(tester, 'feedback.screenshot.remove');
      await expectAbsent(tester, 'feedback.screenshot.preview');
      await tapQa(tester, 'feedback.add_photo');
      await tapQa(tester, 'feedback.source.gallery');
      await waitFor(tester, byQa('feedback.photo'), timeout: qaWait() * 2);
      await tapQa(tester, 'feedback.category.idea');
      await setSwitch(tester, 'feedback.logs', false);
      await setOnline(tester, false);
      await enterQa(tester, 'feedback.description', 'Idée hors ligne $run');
      await tapQa(tester, 'feedback.send');
      await waitFor(tester, byQa('feedback.queued'), timeout: qaWait() * 2);
      await setOnline(tester, true);
      final requests = await waitIssues(tester, 2);
      final issue = issuesOf(requests).last['body'] as Map<String, dynamic>;
      expect(issue['labels'], unorderedEquals(['retour', 'app']));
      expect(issue['title'] as String, startsWith('[app] Idée'));
      final text = issue['body'] as String;
      expect(text, contains('Idée hors ligne $run'));
      expect(text, isNot(contains('HTTP ')));
      final puts = [
        for (final r in requests)
          if (r['method'] == 'PUT' && (r['path'] as String).contains('/contents/media/')) r,
      ];
      expect(puts, hasLength(2));
      final photo = puts.last['body'] as Map<String, dynamic>;
      expect(photo['content_magic'] as String, startsWith('ffd8'));
      expect(photo['content_has_exif'], isFalse);
    });
    qaFinish();
  });
}
