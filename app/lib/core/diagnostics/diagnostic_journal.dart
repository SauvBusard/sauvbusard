import 'dart:async';
import 'dart:convert';

import '../db/daos.dart';
import 'scrub.dart';

class DiagnosticJournal {
  DiagnosticJournal(this._kv, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const prefKey = 'diag_journal';
  static const maxEntries = 200;
  static const maxBytes = 48 * 1024;
  static const maxEntryLength = 320;

  final KvDao _kv;
  final DateTime Function() _now;
  Future<void> _tail = Future.value();

  Future<List<String>> entries() async {
    final raw = await _kv.pref(prefKey);
    if (raw == null) return const [];
    try {
      return [for (final e in jsonDecode(raw) as List<dynamic>) '$e'];
    } on FormatException {
      return const [];
    }
  }

  Future<void> record(String kind, String message) {
    final stamp = _now().toUtc().toIso8601String().substring(0, 19);
    final line = '$stamp $kind ${scrubDiagnostic(message, maxLength: maxEntryLength)}'.trimRight();
    final next = _tail.then((_) => _append(line));
    _tail = next.catchError((Object _) {});
    return _tail;
  }

  Future<void> _append(String line) async {
    final list = [...await entries(), line];
    var start = list.length > maxEntries ? list.length - maxEntries : 0;
    var size = 0;
    for (var i = list.length - 1; i >= start; i--) {
      size += list[i].length + 4;
      if (size > maxBytes) {
        start = i + 1;
        break;
      }
    }
    await _kv.setPref(prefKey, jsonEncode(list.sublist(start)));
  }

  Future<void> clear() => _kv.removePref(prefKey);
}
