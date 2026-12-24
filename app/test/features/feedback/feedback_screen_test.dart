import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/feedback/feedback_entry.dart';
import 'package:sauvbusard/features/feedback/feedback_keys.dart';
import 'package:sauvbusard/features/feedback/feedback_url.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../auth/auth_support.dart';
import '../settings/settings_support.dart' show tallScreen, tapQa;

FeatureApp _app() => FeatureApp(memoryDatabase(), (options) async => problem(404, 'not_found'));

Future<RecordingExternalNavigator> _open(WidgetTester tester, FeatureApp app) async {
  await tallScreen(tester);
  await app.open(tester, '/settings/feedback');
  return app.container(tester).read(externalNavigatorProvider) as RecordingExternalNavigator;
}

Future<void> _describe(WidgetTester tester, String text) async {
  await tester.enterText(field(FeedbackKeys.description), text);
  await tester.pump();
}

void main() {
  testWidgets('la notice publique prévient avant de quitter l\'app', (tester) async {
    final app = _app();
    await _open(tester, app);
    expect(qa(FeedbackKeys.publicNotice), findsOneWidget);
    expect(find.textContaining('Il sera public'), findsOneWidget);
    expect(find.textContaining('position de nid'), findsOneWidget);
    expect(find.textContaining('localiser un nid'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('sans description rien ne s\'ouvre', (tester) async {
    final app = _app();
    final navigator = await _open(tester, app);
    await tapQa(tester, FeedbackKeys.open);
    expect(navigator.opened, isEmpty);
    expect(qa(FeedbackKeys.error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('ouvre GitHub avec titre, corps et étiquettes sans donnée personnelle', (tester) async {
    final app = _app();
    final navigator = await _open(tester, app);
    app.container(tester).read(feedbackRouteProvider.notifier).set('/nests/:id');
    await _describe(tester, 'La carte reste blanche près de 48.69214, 6.18432 nid 26CP10175A par obs_alice@example.test');
    await tester.enterText(field(FeedbackKeys.steps), 'Ouvrir la carte puis zoomer');
    await tester.pump();
    await tapQa(tester, FeedbackKeys.open);
    final uri = navigator.last!;
    expect(uri.scheme, 'https');
    expect(uri.host, 'github.com');
    expect(uri.path, '/$feedbackRepo/issues/new');
    expect(uri.queryParameters['labels'], 'feedback,bug,app');
    expect(uri.queryParameters['title'], startsWith('[app] Bug : La carte reste blanche'));
    final body = uri.queryParameters['body']!;
    expect(body, contains('Ouvrir la carte puis zoomer'));
    expect(body, contains('- Écran : /nests/:id'));
    expect(body, contains('- Type : bug'));
    expect(body, contains('- Version : '));
    expect(body, contains('- Plateforme : '));
    for (final text in [uri.toString(), body]) {
      expect(text, isNot(contains('48.69214')));
      expect(text, isNot(contains('26CP10175A')));
      expect(text, isNot(contains('obs_alice')));
    }
    await disposeApp(tester);
  });

  testWidgets('une idée porte l\'étiquette enhancement', (tester) async {
    final app = _app();
    final navigator = await _open(tester, app);
    await tapQa(tester, FeedbackKeys.categoryIdea);
    await _describe(tester, 'Ajouter un mode sombre');
    await tapQa(tester, FeedbackKeys.open);
    final uri = navigator.last!;
    expect(uri.queryParameters['labels'], 'feedback,enhancement,app');
    expect(uri.queryParameters['title'], startsWith('[app] Idée ou amélioration : '));
    await disposeApp(tester);
  });

  test('l\'adresse reste sous 6000 caractères', () {
    final uri = buildFeedbackUri(
      category: FeedbackCategory.bug,
      description: 'é très long ' * 2000,
      steps: 'étape é\n' * 800,
      context: feedbackContext(route: '/map'),
    );
    expect(uri.toString().length, lessThanOrEqualTo(feedbackMaxUrlChars));
    expect(uri.queryParameters['body'], contains('## Contexte technique'));
  });

  test('le pseudonyme de la personne connectée est masqué dans le titre et le corps', () {
    final uri = buildFeedbackUri(
      category: FeedbackCategory.bug,
      description: 'Carte blanche, vu par obs_alice',
      steps: 'obs_alice ouvre la carte',
      context: feedbackContext(route: '/map'),
      names: ['obs_alice'],
    );
    expect(Uri.decodeFull(uri.toString()), isNot(contains('obs_alice')));
    expect(uri.queryParameters['body'], contains('<pseudo>'));
  });

  test('les diagnostics d\'images sont joints au contexte technique', () {
    final uri = buildFeedbackUri(
      category: FeedbackCategory.bug,
      description: 'Carte illisible',
      context: {
        ...feedbackContext(route: '/register'),
        'images': '2026-12-24T10:30 gallery unsupportedFormat fmt=heic natif unsupportedFormat',
      },
    );
    expect(
      uri.queryParameters['body'],
      contains('- Images : 2026-12-24T10:30 gallery unsupportedFormat fmt=heic natif unsupportedFormat'),
    );
    expect(
      buildFeedbackUri(
        category: FeedbackCategory.bug,
        description: 'x',
        context: feedbackContext(route: '/map'),
      ).queryParameters['body'],
      isNot(contains('- Images')),
    );
  });
}
