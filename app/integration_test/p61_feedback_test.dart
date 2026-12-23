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

    final contentsPath = RegExp(r'^/repos/SauvBusard/sauvbusard/contents/\d{4}/\d{2}/[0-9a-f-]+/1\.jpg$');
    List<Map<String, dynamic>> contentsPuts(List<Map<String, dynamic>> requests) => [
          for (final r in requests)
            if (r['method'] == 'PUT' && (r['path'] as String).contains('/contents/')) r,
        ];

    await qaStep(tester, 'P61.01', 'Appui long sur l\'aide de la carte : formulaire avec capture masquée', () async {
      await waitFor(tester, byQa('shell.help'));
      await tester.longPress(byQa('shell.help'));
      await waitFor(tester, byQa('feedback.screen'));
      await waitFor(tester, byQa('feedback.screenshot.preview'), timeout: qaWait() * 2);
      await expectTextIn(tester, 'feedback.screenshot', contains('masqués'));
      await expectTextIn(tester, 'feedback.public_notice', contains('publié publiquement sur GitHub'));
      await expectTextIn(tester, 'feedback.media_notice', contains('vérifiées par un administrateur'));
      expect(isActive(tester, 'feedback.category.bug'), isTrue);
      expect(find.text('carte masquée'), findsNothing);
    });

    await qaStep(tester, 'P61.02', 'Aperçu : texte public exact rendu par le serveur', () async {
      await enterQa(tester, 'feedback.description', 'La carte reste blanche $run près de 48.69214, 6.18432 au nid 26CP10175A');
      await enterQa(tester, 'feedback.steps', 'Ouvrir la carte puis zoomer');
      await tapQa(tester, 'feedback.preview');
      await waitFor(tester, byQa('feedback.preview.title'), timeout: qaWait() * 2);
      await expectAbsent(tester, 'feedback.preview.offline');
      final title = selectableIn(tester, 'feedback.preview.title');
      final body = selectableIn(tester, 'feedback.preview.body');
      expect(title, startsWith('[app] Bug : La carte reste blanche'));
      expect(body, contains(run));
      expect(body, contains('/map'));
      expect(body, contains('HTTP '));
      for (final text in [title, body]) {
        expect(text, isNot(contains('obs_alice')));
        expect(text, isNot(contains('Bearer ey')));
        expect(text, isNot(contains('26CP10175A')));
        expect(_coordinate.hasMatch(text), isFalse);
      }
    });

    await qaStep(tester, 'P61.03', 'Envoyer un bug : numéro de retour et lien public', () async {
      await tapQa(tester, 'feedback.send');
      await waitFor(tester, byQa('feedback.done'), timeout: qaWait() * 2);
      await expectTextIn(tester, 'feedback.done', matches(RegExp(r'Retour n° \d+ envoyé')));
      await expectTextIn(tester, 'feedback.public_notice', contains('publié publiquement sur GitHub'));
      await waitFor(tester, byQa('feedback.open_issue'));
    });

    await qaStep(tester, 'P61.04', 'Le faux GitHub a reçu un ticket public anonymisé et la capture', () async {
      final requests = await waitIssues(tester, 1);
      final issue = issuesOf(requests).single;
      expect(issue['path'], '/repos/SauvBusard/sauvbusard/issues');
      final body = issue['body'] as Map<String, dynamic>;
      expect(issue['authorization'], isNotNull);
      expect(body['labels'], unorderedEquals(['feedback', 'bug', 'app']));
      expect(body['title'] as String, startsWith('[app] Bug : '));
      final text = body['body'] as String;
      expect(text, contains('Contexte technique'));
      expect(text, contains(run));
      expect(text, contains('Auteur : r-'));
      expect(text, isNot(contains('obs_alice')));
      expect(text, isNot(contains('Bearer')));
      expect(text, isNot(contains('26CP10175A')));
      expect(_coordinate.hasMatch(text), isFalse);
      final puts = contentsPuts(requests);
      expect(puts, hasLength(1));
      expect(puts.single['path'] as String, matches(contentsPath));
      final put = puts.single['body'] as Map<String, dynamic>;
      expect(put['branch'], 'feedback-media');
      expect(put['content_magic'] as String, startsWith('ffd8'));
      expect(put['content_has_exif'], isFalse);
      expect(jsonEncode(requests), isNot(contains('obs_alice')));
    });

    await qaStep(tester, 'P61.05', 'Réglages › Aide : hors ligne, photo en attente de vérification, envoi au retour du réseau', () async {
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
      await tapQa(tester, 'feedback.preview');
      await waitFor(tester, byQa('feedback.preview.offline'), timeout: qaWait() * 2);
      expect(selectableIn(tester, 'feedback.preview.title'), startsWith('[app] Idée ou amélioration : Idée hors ligne'));
      await tapQa(tester, 'feedback.send');
      await waitFor(tester, byQa('feedback.queued'), timeout: qaWait() * 2);
      await setOnline(tester, true);
      final requests = await waitIssues(tester, 2);
      final issue = issuesOf(requests).last['body'] as Map<String, dynamic>;
      expect(issue['labels'], unorderedEquals(['feedback', 'enhancement', 'app']));
      expect(issue['title'] as String, startsWith('[app] Idée'));
      final text = issue['body'] as String;
      expect(text, contains('Idée hors ligne $run'));
      expect(text, contains('1 pièce(s) jointe(s) en attente de vérification'));
      expect(text, isNot(contains('HTTP ')));
      expect(contentsPuts(requests), hasLength(1));
    });
    qaFinish();
  });
}
