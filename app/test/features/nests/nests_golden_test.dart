import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/nest_detail_screen.dart';
import 'package:sauvbusard/features/nests/nest_record.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/nests/nests_list_screen.dart';
import 'package:sauvbusard/features/nests/nests_providers.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';

final _now = DateTime.parse('2026-06-15T08:00:00Z');

String _history(List<(String?, String, String, String?)> events) {
  final out = <String>[];
  var i = 0;
  for (final e in events) {
    out.add(
      encodeEvent(
        id: 'e${i++}',
        from: e.$1,
        to: e.$2,
        at: DateTime.parse(e.$3),
        actor: 'obs_alice',
        note: e.$4,
      ),
    );
  }
  return '[${out.join(',')}]';
}

Future<void> _nest(
  AppDatabase db,
  String id, {
  String status = 'protected',
  String species = 'pygargus',
  String? code,
  String? lieu,
  String precision = 'exact',
  String? author,
  String history = '[]',
  DateTime? updated,
  Map<String, Object?> extra = const {},
}) async {
  await db.into(db.nests).insert(
        NestsCompanion.insert(
          id: id,
          createdAt: DateTime.parse('2026-06-01T08:00:00Z'),
          updatedAt: updated ?? _now,
          species: species,
          seasonYear: 2026,
          sheetType: 'NID',
          nestType: 'birth',
          status: status,
          lat: 48.69123,
          lon: 6.18456,
          authorId: Value(author ?? testUser.id),
          authorPseudonym: const Value('obs_alice'),
          localCode: Value(code),
          lieuDit: Value(lieu),
          communeInsee: Value(extra['commune'] as String?),
          nationalCode: Value(extra['national'] as String?),
          statusHistory: Value(history),
          locationPrecision: Value(precision),
          protectionMethod: Value((extra['method'] as String?) ?? 'NON'),
          eggsCount: Value(extra['eggs'] as int?),
          chicksMax: Value(extra['chicks'] as int?),
          fledgedBeforeHarvest: Value(extra['fledged'] as int?),
          fledgedTotal: Value(extra['fledged'] as int?),
          farmerAgreement: Value((extra['agreement'] as String?) ?? 'pending'),
          farmerContact: Value(extra['contact'] as String?),
          farmerContactedOn: Value(extra['contacted'] as String?),
          failureCause: Value(extra['cause'] as String?),
          protectionMoves: Value((extra['moves'] as String?) ?? '[]'),
          protectionMovesTotalM: Value((extra['movesTotal'] as int?) ?? 0),
          protectionInstalledOn: Value(extra['installed'] as String?),
          habitat: Value(extra['habitat'] as String?),
          remarks: Value(extra['remarks'] as String?),
          stakes: Value((extra['stakes'] as bool?) ?? false),
          sectorId: Value(extra['sector'] as String?),
          syncError: Value(extra['syncError'] as String?),
        ),
      );
}

Future<void> _visit(AppDatabase db, String nest, String id, String at, int eggs, int chicks, {String? notes}) =>
    db.into(db.nestVisits).insert(
          NestVisitsCompanion.insert(
            id: id,
            nestId: nest,
            visitedAt: DateTime.parse(at),
            createdAt: DateTime.parse(at),
            updatedAt: DateTime.parse(at),
            eggsSeen: Value(eggs),
            chicksSeen: Value(chicks),
            notes: Value(notes),
          ),
        );

Uint8List _jpeg(int r, int g, int b) {
  final image = img.Image(width: 80, height: 80);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(image));
}

Future<void> _seedList(AppDatabase db) async {
  await _nest(
    db,
    'N1',
    status: 'protected',
    code: 'A-01',
    lieu: 'Le Grand Champ',
    history: _history([
      (null, 'suspected', '2026-06-02T08:00:00Z', null),
      ('suspected', 'located', '2026-06-05T08:00:00Z', null),
      ('located', 'marked', '2026-06-07T08:00:00Z', null),
      ('marked', 'protected', '2026-06-03T08:00:00Z', null),
    ]),
  );
  await _visit(db, 'N1', 'V1', '2026-06-03T08:00:00Z', 4, 0);
  await _nest(
    db,
    'N2',
    status: 'located',
    species: 'cyaneus',
    code: 'B-02',
    lieu: 'Les Hauts de la Combe avec un nom de lieu-dit très long',
    updated: _now.subtract(const Duration(days: 1)),
    history: _history([
      (null, 'suspected', '2026-06-10T08:00:00Z', null),
      ('suspected', 'located', '2026-06-14T08:00:00Z', null),
    ]),
  );
  await _nest(
    db,
    'N3',
    status: 'suspected',
    species: 'unknown',
    updated: _now.subtract(const Duration(days: 2)),
    history: _history([(null, 'suspected', '2026-06-14T08:00:00Z', null)]),
  );
  await _nest(
    db,
    'N4',
    status: 'fledged_cleared',
    code: 'C-03',
    lieu: 'La Prairie',
    updated: _now.subtract(const Duration(days: 5)),
    history: _history([
      (null, 'suspected', '2026-05-01T08:00:00Z', null),
      ('suspected', 'located', '2026-05-03T08:00:00Z', null),
      ('located', 'protected', '2026-05-05T08:00:00Z', null),
      ('protected', 'fledged', '2026-06-01T08:00:00Z', null),
      ('fledged', 'fledged_cleared', '2026-06-08T08:00:00Z', null),
    ]),
  );
  await _nest(
    db,
    'N5',
    status: 'failed',
    species: 'aeruginosus',
    code: 'D-04',
    lieu: 'Les Roseaux',
    updated: _now.subtract(const Duration(days: 6)),
    history: _history([
      (null, 'suspected', '2026-05-10T08:00:00Z', null),
      ('suspected', 'failed', '2026-06-01T08:00:00Z', 'Prédation'),
    ]),
  );
  await _nest(
    db,
    'N6',
    status: 'protected',
    code: 'E-05',
    lieu: 'Champ des Vignes',
    author: 'other',
    updated: _now.subtract(const Duration(days: 3)),
    history: _history([
      (null, 'suspected', '2026-05-20T08:00:00Z', null),
      ('suspected', 'protected', '2026-05-22T08:00:00Z', null),
    ]),
  );
}

const _fullExtra = {
  'commune': '54528',
  'national': '26CP54528A',
  'method': 'CAG',
  'eggs': 4,
  'chicks': 3,
  'fledged': 3,
  'agreement': 'yes',
  'contact': 'Agriculteur Fictif · 00 00 00 00 00',
  'contacted': '2026-06-05',
  'moves': '[15,20]',
  'movesTotal': 35,
  'installed': '2026-06-10',
  'habitat': 'BLE',
  'remarks': 'Nid à 40 m de la lisière nord, accès par le chemin.',
  'stakes': true,
};

Future<void> _seedDetail(AppDatabase db) async {
  await _nest(
    db,
    'D1',
    status: 'protected',
    code: 'A-01',
    lieu: 'Le Grand Champ',
    extra: _fullExtra,
    history: _history([
      (null, 'suspected', '2026-06-02T08:00:00Z', null),
      ('suspected', 'located', '2026-06-05T08:00:00Z', null),
      ('located', 'marked', '2026-06-07T08:00:00Z', null),
      ('marked', 'protected', '2026-06-10T08:00:00Z', null),
    ]),
  );
  await _visit(db, 'D1', 'V1', '2026-06-15T08:00:00Z', 4, 0, notes: 'Couvaison en cours');
  await _visit(db, 'D1', 'V2', '2026-06-12T08:00:00Z', 12, 11, notes: 'Beaucoup de poussins, nid très actif.');
  await db.into(db.nestChicks).insert(
        NestChicksCompanion.insert(
          id: 'C1',
          nestId: 'D1',
          createdAt: DateTime.parse('2026-06-12T08:00:00Z'),
          updatedAt: DateTime.parse('2026-06-12T08:00:00Z'),
          sex: 'female_probable',
          ringNumber: const Value('FRP-0100'),
          weightG: const Value(250),
          wingMm: const Value(98),
          ageDays: const Value(14),
          birthOn: const Value('2026-06-01'),
        ),
      );
  for (var i = 0; i < 3; i++) {
    await db.into(db.photosLocal).insert(
          PhotosLocalCompanion.insert(
            id: 'P$i',
            nestId: const Value('D1'),
            data: Value(_jpeg(120 + i * 40, 150, 90)),
            createdAt: DateTime.parse('2026-06-1${i}T08:00:00Z'),
            uploadedAt: Value(DateTime.parse('2026-06-1${i}T09:00:00Z')),
          ),
        );
  }
  await _nest(
    db,
    'D2',
    status: 'failed',
    code: 'D-04',
    lieu: 'Les Roseaux',
    extra: {'method': 'CEL', 'cause': 'Prédation', 'eggs': 4},
    history: _history([
      (null, 'suspected', '2026-05-10T08:00:00Z', null),
      ('suspected', 'located', '2026-05-12T08:00:00Z', null),
      ('located', 'protected', '2026-05-15T08:00:00Z', null),
      ('protected', 'failed_protected', '2026-06-01T08:00:00Z', 'Prédation'),
      ('failed_protected', 'failed', '2026-06-03T08:00:00Z', null),
    ]),
  );
  await _nest(
    db,
    'D3',
    status: 'fledged_cleared',
    code: 'C-03',
    lieu: 'La Prairie',
    extra: {'method': 'CAG', 'eggs': 5, 'chicks': 4, 'fledged': 4},
    history: _history([
      (null, 'suspected', '2026-05-01T08:00:00Z', null),
      ('suspected', 'located', '2026-05-03T08:00:00Z', null),
      ('located', 'protected', '2026-05-05T08:00:00Z', null),
      ('protected', 'fledged', '2026-06-01T08:00:00Z', null),
      ('fledged', 'fledged_cleared', '2026-06-08T08:00:00Z', null),
    ]),
  );
  await _nest(
    db,
    'D4',
    status: 'protected',
    code: 'E-05',
    lieu: 'Champ des Vignes',
    author: 'other',
    extra: {'eggs': 3, 'contact': 'Agriculteur Fictif'},
    history: _history([
      (null, 'suspected', '2026-05-20T08:00:00Z', null),
      ('suspected', 'protected', '2026-05-22T08:00:00Z', null),
    ]),
  );
  await _nest(
    db,
    'D5',
    status: 'suspected',
    species: 'unknown',
    history: _history([(null, 'suspected', '2026-06-14T08:00:00Z', null)]),
  );
}

const _manager = Me(
  id: '018f0000-0000-7000-8000-000000000002',
  pseudonym: 'resp_bob',
  displayName: null,
  role: 'confirmed_observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: ['sector-1'],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

Future<void> _seedManaged(AppDatabase db) async {
  await _nest(
    db,
    'M1',
    status: 'located',
    code: 'F-06',
    lieu: 'Les Terres Hautes',
    author: 'other',
    extra: {'sector': 'sector-1', 'eggs': 4},
    history: _history([
      (null, 'suspected', '2026-06-02T08:00:00Z', null),
      ('suspected', 'located', '2026-06-05T08:00:00Z', null),
    ]),
  );
}

Future<void> _pump(
  WidgetTester tester,
  AppDatabase db,
  Widget screen,
  GlobalKey boundary, {
  required SbMode mode,
  double scale = 1,
  double height = 892,
  Duration settleFor = const Duration(milliseconds: 600),
  List<Override> extra = const [],
  SessionState session = const SessionSignedIn(testUser),
}) async {
  LocaleSettings.setLocale(AppLocale.fr);
  final bg = SbTheme.of(mode).colors.background;
  tester.view.physicalSize = Size(412, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TranslationProvider(
      child: ProviderScope(
        overrides: [...testOverrides(db, session: session), ...extra],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: themeFor(mode),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(412, height),
              textScaler: TextScaler.linear(scale),
            ),
            child: RepaintBoundary(
              key: boundary,
              child: Scaffold(backgroundColor: bg, body: screen),
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(settleFor ~/ 8);
  }
}

Future<void> _golden(
  WidgetTester tester,
  String name,
  AppDatabase db,
  Widget screen, {
  required SbMode mode,
  double scale = 1,
  double height = 892,
  Future<void> Function()? seed,
  Future<void> Function(WidgetTester)? after,
}) async {
  await seed?.call();
  final key = GlobalKey();
  await _pump(tester, db, screen, key, mode: mode, scale: scale, height: height);
  await after?.call(tester);
  expect(tester.takeException(), isNull);
  await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  setUpAll(loadBundledFonts);
  final linux = Platform.isLinux;

  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  for (final mode in SbMode.values) {
    final m = mode.name;
    testWidgets('list empty $m', (tester) async {
      await _golden(tester, 'list_empty_${m}_x1', db, const NestsListScreen(), mode: mode);
    }, skip: !linux);

    testWidgets('list active $m', (tester) async {
      await _golden(
        tester,
        'list_active_${m}_x1',
        db,
        const NestsListScreen(),
        mode: mode,
        seed: () => _seedList(db),
      );
    }, skip: !linux);

    testWidgets('detail protected $m', (tester) async {
      await _golden(
        tester,
        'detail_protected_${m}_x1',
        db,
        const NestDetailScreen(id: 'D1'),
        mode: mode,
        height: 2900,
        seed: () => _seedDetail(db),
      );
    }, skip: !linux);

    testWidgets('detail failed $m', (tester) async {
      await _golden(
        tester,
        'detail_failed_${m}_x1',
        db,
        const NestDetailScreen(id: 'D2'),
        mode: mode,
        height: 1500,
        seed: () => _seedDetail(db),
      );
    }, skip: !linux);

    testWidgets('detail community $m', (tester) async {
      await _golden(
        tester,
        'detail_community_${m}_x1',
        db,
        const NestDetailScreen(id: 'D4'),
        mode: mode,
        height: 1100,
        seed: () => _seedDetail(db),
      );
    }, skip: !linux);
  }

  testWidgets('list todo light', (tester) async {
    await _golden(
      tester,
      'list_todo_light_x1',
      db,
      const NestsListScreen(),
      mode: SbMode.light,
      seed: () => _seedList(db),
      after: (t) async {
        await t.tap(find.byKey(const ValueKey<String>('nests.filter.todo')));
        await t.pump(const Duration(milliseconds: 300));
      },
    );
  }, skip: !linux);

  testWidgets('list done light', (tester) async {
    await _golden(
      tester,
      'list_done_light_x1',
      db,
      const NestsListScreen(),
      mode: SbMode.light,
      seed: () => _seedList(db),
      after: (t) async {
        await t.tap(find.byKey(const ValueKey<String>('nests.filter.done')));
        await t.pump(const Duration(milliseconds: 300));
      },
    );
  }, skip: !linux);

  testWidgets('list filtered empty light', (tester) async {
    await _golden(
      tester,
      'list_filtered_empty_light_x1',
      db,
      const NestsListScreen(),
      mode: SbMode.light,
      seed: () => _nest(db, 'X1', status: 'failed', code: 'Z-01', lieu: 'Lieu'),
    );
  }, skip: !linux);

  testWidgets('list x2 light', (tester) async {
    await _golden(
      tester,
      'list_active_light_x2',
      db,
      const NestsListScreen(),
      mode: SbMode.light,
      scale: 2,
      seed: () => _seedList(db),
    );
  }, skip: !linux);

  testWidgets('new nest button sits in the filter row, no floating button, x2', (tester) async {
    await _golden(
      tester,
      'list_new_button_light_x2',
      db,
      const NestsListScreen(),
      mode: SbMode.light,
      scale: 2,
      seed: () => _seedList(db),
      after: (t) async {
        expect(find.byType(FloatingActionButton), findsNothing);
        final rect = t.getRect(find.byKey(const ValueKey<String>('nests.new')));
        expect(rect.right, lessThanOrEqualTo(412));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.top, lessThan(80));
      },
    );
  }, skip: !linux);

  testWidgets('detail protected x2 light', (tester) async {
    await _golden(
      tester,
      'detail_protected_light_x2',
      db,
      const NestDetailScreen(id: 'D1'),
      mode: SbMode.light,
      scale: 2,
      height: 5200,
      seed: () => _seedDetail(db),
    );
  }, skip: !linux);

  for (final mode in [SbMode.sun, SbMode.dark]) {
    testWidgets('detail protected x2 ${mode.name}', (tester) async {
      await _golden(
        tester,
        'detail_protected_${mode.name}_x2',
        db,
        const NestDetailScreen(id: 'D1'),
        mode: mode,
        scale: 2,
        height: 5200,
        seed: () => _seedDetail(db),
      );
    }, skip: !linux);
  }

  testWidgets('detail with a sync error light', (tester) async {
    await _golden(
      tester,
      'detail_sync_error_light_x1',
      db,
      const NestDetailScreen(id: 'S1'),
      mode: SbMode.light,
      height: 1500,
      seed: () => _nest(
        db,
        'S1',
        status: 'located',
        code: 'G-07',
        lieu: 'Les Prés',
        extra: {'syncError': 'forbidden'},
        history: _history([
          (null, 'suspected', '2026-06-02T08:00:00Z', null),
          ('suspected', 'located', '2026-06-05T08:00:00Z', null),
        ]),
      ),
    );
  }, skip: !linux);

  testWidgets('detail of a sector responsible with every transition light', (tester) async {
    final key = GlobalKey();
    await _seedManaged(db);
    await _pump(
      tester,
      db,
      const NestDetailScreen(id: 'M1'),
      key,
      mode: SbMode.light,
      height: 1700,
      session: const SessionSignedIn(_manager),
    );
    expect(tester.takeException(), isNull);
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/detail_manager_light_x1.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }, skip: !linux);

  testWidgets('transition sheet light', (tester) async {
    await _seedDetail(db);
    final key = GlobalKey();
    await _pump(tester, db, const NestDetailScreen(id: 'D1'), key, mode: SbMode.light, height: 1400);
    final target = find.byKey(ValueKey<String>(NestsKeys.transition('fledged')));
    await tester.ensureVisible(target);
    await tester.tap(target);
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/transition_sheet_light_x1.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }, skip: !linux);

  testWidgets('detail final light', (tester) async {
    await _golden(
      tester,
      'detail_final_light_x1',
      db,
      const NestDetailScreen(id: 'D3'),
      mode: SbMode.light,
      height: 1300,
      seed: () => _seedDetail(db),
    );
  }, skip: !linux);

  testWidgets('detail suspected light', (tester) async {
    await _golden(
      tester,
      'detail_suspected_light_x1',
      db,
      const NestDetailScreen(id: 'D5'),
      mode: SbMode.light,
      height: 1300,
      seed: () => _seedDetail(db),
    );
  }, skip: !linux);

  testWidgets('detail unavailable light', (tester) async {
    await _golden(
      tester,
      'detail_unavailable_light_x1',
      db,
      const NestDetailScreen(id: 'MISSING'),
      mode: SbMode.light,
    );
  }, skip: !linux);

  testWidgets('detail loading light', (tester) async {
    final key = GlobalKey();
    await _pump(
      tester,
      db,
      const NestDetailScreen(id: 'D1'),
      key,
      mode: SbMode.light,
      extra: [
        nestDetailProvider('D1').overrideWith((ref) => const Stream<NestDetailData?>.empty()),
      ],
    );
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/detail_loading_light_x1.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }, skip: !linux);

  testWidgets('list loading light', (tester) async {
    final key = GlobalKey();
    await _pump(
      tester,
      db,
      const NestsListScreen(),
      key,
      mode: SbMode.light,
      extra: [localNestsProvider.overrideWith((ref) => const Stream<List<Nest>>.empty())],
    );
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/list_loading_light_x1.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }, skip: !linux);
}
