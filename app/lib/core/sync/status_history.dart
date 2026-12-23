import 'dart:convert';

List<dynamic> mergeStatusHistory(Object? local, Object? server) {
  final localEvents = _events(local);
  final serverEvents = _events(server);
  final known = {for (final e in localEvents) e['to_status']};
  final merged =
      [
        ...localEvents,
        for (final e in serverEvents)
          if (!known.contains(e['to_status'])) e,
      ]..sort(
        (a, b) =>
            DateTime.parse(a['changed_at'] as String)
                .compareTo(DateTime.parse(b['changed_at'] as String)),
      );
  return merged;
}

List<Map<String, dynamic>> _events(Object? raw) {
  final decoded = raw is String ? jsonDecode(raw) : raw;
  return [
    for (final e in (decoded as List<dynamic>? ?? const []))
      e as Map<String, dynamic>,
  ];
}
