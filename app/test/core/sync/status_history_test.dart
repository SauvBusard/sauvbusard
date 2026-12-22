import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/sync/status_history.dart';

Map<String, dynamic> _event(String id, String? from, String to, String at) => {
      'id': id,
      'from_status': from,
      'to_status': to,
      'changed_at': at,
    };

void main() {
  test('a server history collapsed by offline transitions keeps the local events', () {
    final local = [
      _event('l1', null, 'suspected', '2026-06-01T08:00:00Z'),
      _event('l2', 'suspected', 'located', '2026-06-02T08:00:00Z'),
      _event('l3', 'located', 'marked', '2026-06-03T08:00:00Z'),
    ];
    final server = [
      _event('s1', null, 'suspected', '2026-06-04T08:00:00Z'),
      _event('s2', 'suspected', 'marked', '2026-06-04T08:00:01Z'),
    ];

    final merged = mergeStatusHistory(local, server);

    expect(merged.map((e) => e['id']), ['l1', 'l2', 'l3']);
  });

  test('statuses reached elsewhere are added in date order', () {
    final local = [_event('l1', null, 'suspected', '2026-06-01T08:00:00Z')];
    final server = [
      _event('s1', null, 'suspected', '2026-06-01T08:00:00Z'),
      _event('s2', 'suspected', 'located', '2026-06-02T08:00:00Z'),
    ];

    expect(mergeStatusHistory(local, server).map((e) => e['id']), ['l1', 's2']);
  });

  test('a JSON string history is accepted', () {
    expect(mergeStatusHistory('[]', [_event('s1', null, 'suspected', '2026-06-01T08:00:00Z')]), hasLength(1));
  });
}
