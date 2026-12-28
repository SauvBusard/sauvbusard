import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/pending_items.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/sync_status_chip.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../features/observations/obs_test_support.dart';
import '../../support/feature_app.dart' show disposeApp, settle;
import '../../support/test_app.dart';
import '../ui/ui_test_support.dart';

void main() {
  test('pending count includes unsent photos and drops once uploaded', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncAutoStartProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    final counts = <int>[];
    container.listen(syncStatusProvider, (_, n) {
      if (n.hasValue) counts.add(n.value!);
    }, fireImmediately: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await db.into(db.photosLocal).insert(
          PhotosLocalCompanion.insert(
            id: 'p1',
            observationId: const Value('o1'),
            createdAt: DateTime.utc(2026, 6, 15),
          ),
        );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(counts.last, 1);
    await (db.update(db.photosLocal)..where((p) => p.id.equals('p1')))
        .write(PhotosLocalCompanion(uploadedAt: Value(DateTime.utc(2026, 6, 15))));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(counts.last, 0);
  });

  test('a refused observation stays counted until it is fixed or deleted', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncAutoStartProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    final counts = <int>[];
    container.listen(syncRefusedProvider, (_, n) {
      if (n.hasValue) counts.add(n.value!);
    }, fireImmediately: true);
    await db.into(db.observations).insert(observationRow('o1', error: 'outside_territory'));
    await db.into(db.observations).insert(observationRow('o2'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(counts.last, 1);
    final items = await loadPendingItems(db);
    expect(items.map((i) => (i.id, i.error)), [('o1', 'outside_territory')]);
    await (db.update(db.observations)..where((o) => o.id.equals('o1')))
        .write(ObservationsCompanion(deletedAt: Value(DateTime.utc(2026, 6, 16))));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(counts.last, 0);
  });

  testWidgets('the chip says « 1 à corriger » for a refused observation, not « À jour »', (tester) async {
    final db = memoryDatabase();
    await tester.runAsync(
      () => db.into(db.observations).insert(observationRow('o1', error: 'outside_territory')),
    );
    await tester.pumpWidget(
      TranslationProvider(
        child: ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            syncAutoStartProvider.overrideWithValue(false),
            onlineProvider.overrideWith((ref) => Stream.value(true)),
            syncStatusProvider.overrideWith((ref) => Stream.value(0)),
          ],
          child: harness(const SyncStatusChip()),
        ),
      ),
    );
    await settle(tester);
    expect(find.text('1 à corriger'), findsOneWidget);
    expect(find.text('À jour'), findsNothing);
    await disposeApp(tester);
    await tester.runAsync(db.close);
  });
}
