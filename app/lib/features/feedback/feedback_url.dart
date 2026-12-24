import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import 'sanitize.dart';

const feedbackRepo = 'SauvBusard/sauvbusard';
const feedbackMaxUrlChars = 6000;
const feedbackMaxTitleChars = 80;
const feedbackMaxDescription = 5000;
const feedbackMaxSteps = 2000;

enum FeedbackCategory {
  bug('Bug', 'bug'),
  idea('Idée ou amélioration', 'enhancement');

  const FeedbackCategory(this.title, this.label);

  final String title;
  final String label;
}

String _clip(String text, int max) {
  final runes = text.runes;
  if (runes.length <= max) return text;
  return '${String.fromCharCodes(runes.take(max - 1))}…';
}

Map<String, String> feedbackContext({required String route}) {
  final raw = <String, String>{
    'version': const String.fromEnvironment('FLUTTER_BUILD_NAME', defaultValue: 'dev'),
    'build': const String.fromEnvironment('FLUTTER_BUILD_NUMBER', defaultValue: '0'),
    'platform': kIsWeb ? 'web' : Platform.operatingSystem,
    'os': kIsWeb ? 'web' : Platform.operatingSystemVersion,
    'screen': route.isEmpty ? 'inconnu' : route,
  };
  return {for (final e in raw.entries) e.key: _clip(sanitizeLine(e.value), 120)};
}

String _body(
  FeedbackCategory category,
  String description,
  String steps,
  Map<String, String> context,
) {
  final out = StringBuffer('## Description\n\n$description\n\n');
  if (steps.isNotEmpty) out.write('## Étapes pour reproduire\n\n$steps\n\n');
  out
    ..write('## Contexte technique\n\n')
    ..write('- Type : ${category.name}\n')
    ..write('- Version : ${context['version']} (${context['build']})\n')
    ..write('- Plateforme : ${context['platform']} ${context['os']}\n')
    ..write('- Écran : ${context['screen']}\n');
  final images = context['images'];
  if (images != null && images.isNotEmpty) out.write('- Images : $images\n');
  return out.toString();
}

Uri _uri(FeedbackCategory category, String title, String body) =>
    Uri.https('github.com', '/$feedbackRepo/issues/new', {
      'title': '[app] ${category.title} : $title',
      'body': body,
      'labels': 'feedback,${category.label},app',
    });

Uri buildFeedbackUri({
  required FeedbackCategory category,
  required String description,
  String steps = '',
  required Map<String, String> context,
  Iterable<String> names = const [],
}) {
  var desc = sanitizeText(description, names: names).trim();
  var how = sanitizeText(steps, names: names).trim();
  final first = desc.split('\n').first;
  final title = _clip(sanitizeLine(first, names: names), feedbackMaxTitleChars);
  var uri = _uri(category, title, _body(category, desc, how, context));
  while (uri.toString().length > feedbackMaxUrlChars) {
    if (how.isNotEmpty) {
      how = how.runes.length > 200 ? _clip(how, how.runes.length ~/ 2) : '';
    } else {
      desc = _clip(desc, desc.runes.length * 3 ~/ 4);
    }
    uri = _uri(category, title, _body(category, desc, how, context));
  }
  return uri;
}
