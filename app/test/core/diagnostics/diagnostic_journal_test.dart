import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/diagnostics/diagnostic_journal.dart';

void main() {
  late AppDatabase db;
  late DiagnosticJournal journal;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    journal = DiagnosticJournal(db.kvDao, now: () => DateTime.utc(2026, 12, 24, 10, 30, 59));
  });
  tearDown(() => db.close());

  test('records entries in order with a UTC timestamp and a kind', () async {
    await journal.record('image', 'first');
    await journal.record('sync', 'second');
    expect(await journal.entries(), ['2026-12-24T10:30:59 image first', '2026-12-24T10:30:59 sync second']);
  });

  test('keeps only the last 200 entries', () async {
    for (var i = 0; i < DiagnosticJournal.maxEntries + 25; i++) {
      await journal.record('flutter', 'n$i');
    }
    final entries = await journal.entries();
    expect(entries, hasLength(DiagnosticJournal.maxEntries));
    expect(entries.first, endsWith('n25'));
    expect(entries.last, endsWith('n${DiagnosticJournal.maxEntries + 24}'));
  });

  test('caps the stored size', () async {
    final big = 'mot ' * 75;
    for (var i = 0; i < 190; i++) {
      await journal.record('flutter', '$big n$i');
    }
    final raw = await db.kvDao.pref(DiagnosticJournal.prefKey);
    expect(raw!.length, lessThanOrEqualTo(DiagnosticJournal.maxBytes + 4096));
    final entries = await journal.entries();
    expect(entries.length, lessThan(190));
    expect(entries.last, contains('n189'));
  });

  test('scrubs paths and personal data before storing', () async {
    await journal.record('image', 'read /storage/emulated/0/DCIM/PRIVATE.jpg by alice@example.test at 48.692054');
    final text = (await journal.entries()).single;
    expect(text, isNot(contains('PRIVATE')));
    expect(text, isNot(contains('alice')));
    expect(text, isNot(contains('48.692054')));
  });

  test('concurrent records are all kept', () async {
    await Future.wait([for (var i = 0; i < 30; i++) journal.record('sync', 'c$i')]);
    expect(await journal.entries(), hasLength(30));
  });

  test('survives a corrupted value and can be cleared', () async {
    await db.kvDao.setPref(DiagnosticJournal.prefKey, 'not json');
    expect(await journal.entries(), isEmpty);
    await journal.record('image', 'after');
    expect(await journal.entries(), hasLength(1));
    await journal.clear();
    expect(await journal.entries(), isEmpty);
  });
}
