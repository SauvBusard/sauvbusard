import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/file_saver.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/nests/national_export.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/stats/stats_keys.dart';
import 'package:sauvbusard/features/stats/stats_exports.dart';
import 'package:sauvbusard/features/stats/stats_models.dart';
import 'package:sauvbusard/i18n/strings.g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sauvbusard/core/ui/ui.dart' show SbMode;

import '../map/map_test_support.dart';
import '../../core/ui/ui_test_support.dart';

const _sector = '018f0000-0000-7000-8000-0000000000aa';

Me _user(String role, {bool mfa = false, List<String> sectors = const []}) => Me(
  id: '018f0000-0000-7000-8000-000000000003',
  pseudonym: 'coord_camille',
  displayName: 'Camille Exemple',
  role: role,
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: sectors,
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
  mfaSession: mfa,
);

typedef _Reply = ({int status, Map<String, List<String>> headers, Uint8List body});

class _Adapter implements HttpClientAdapter {
  _Adapter(this.export);

  final _Reply Function(RequestOptions o) export;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    requests.add(o);
    if (o.path == '/exports/nests.xlsx') {
      final r = export(o);
      return ResponseBody.fromBytes(r.body, r.status, headers: r.headers);
    }
    final json = Headers.contentTypeHeader;
    if (o.path == '/sectors') {
      return ResponseBody.fromString(
        jsonEncode({
          'type': 'FeatureCollection',
          'features': [
            {
              'type': 'Feature',
              'id': _sector,
              'properties': {'name': 'Secteur Exemple'},
              'geometry': {'type': 'Polygon', 'coordinates': []},
            },
          ],
        }),
        200,
        headers: {json: ['application/json']},
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'code': 'not_found', 'status': 404}),
      404,
      headers: {json: ['application/problem+json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

_Reply _xlsx(RequestOptions _) => (
  status: 200,
  headers: {
    Headers.contentTypeHeader: [xlsxMime],
    'content-disposition': ['attachment; filename="nids_2026.xlsx"'],
  },
  body: Uint8List.fromList([0x50, 0x4B, 3, 4, 1, 2, 3]),
);

_Reply Function(RequestOptions) _problem(int status, String code) => (_) => (
  status: status,
  headers: {
    Headers.contentTypeHeader: ['application/problem+json'],
  },
  body: Uint8List.fromList(utf8.encode(jsonEncode({'code': code, 'status': status}))),
);

Future<(_Adapter, FakeFileSaver)> _pump(
  WidgetTester tester,
  AppDatabase db,
  Me user,
  _Reply Function(RequestOptions) export,
) async {
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final adapter = _Adapter(export);
  final dio = buildDio('http://test.local')..httpClientAdapter = adapter;
  final sharer = FakeFileSaver(null);
  LocaleSettings.setLocale(AppLocale.fr);
  await tester.pumpWidget(
    TranslationProvider(
      child: ProviderScope(
        overrides: [
          ...testOverrides(db, session: SessionSignedIn(user)),
          dioProvider.overrideWithValue(dio),
          fileSaverProvider.overrideWithValue(sharer),
        ],
        child: MaterialApp(
          theme: themeFor(SbMode.light),
          home: const Scaffold(
            body: SingleChildScrollView(child: StatsExports(filters: StatsFilters(year: 2026))),
          ),
        ),
      ),
    ),
  );
  await settle(tester);
  return (adapter, sharer);
}

Future<void> _open(WidgetTester tester) async {
  await tapKey(tester, StatsKeys.exportNational);
  expect(qa(NestsKeys.nationalExportSheet), findsOneWidget);
}

String _errorText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: qa(NestsKeys.nationalExportError), matching: find.byType(Text)))
    .map((w) => w.data ?? '')
    .join(' ');

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  test('only data managers and admins with 2FA may export', () {
    expect(canExportNationalXlsx(null), isFalse);
    expect(canExportNationalXlsx(_user('observer')), isFalse);
    expect(canExportNationalXlsx(_user('data_manager')), isTrue);
    expect(canExportNationalXlsx(_user('admin')), isFalse);
    expect(canExportNationalXlsx(_user('admin', mfa: true)), isTrue);
  });

  test('file name from Content-Disposition', () {
    expect(filenameFromDisposition('attachment; filename="nids_2026.zip"'), 'nids_2026.zip');
    expect(filenameFromDisposition('attachment; filename=nids_2025.xlsx'), 'nids_2025.xlsx');
    expect(filenameFromDisposition('attachment; filename="../x.xlsx"'), isNull);
    expect(filenameFromDisposition(null), isNull);
  });

  test('query never sends the sector for scope all', () {
    expect(
      nationalExportQuery(season: 2026, scope: NationalExportScope.all, sectorId: _sector),
      {'season': 2026, 'scope': 'all'},
    );
    expect(
      nationalExportQuery(season: 2026, scope: NationalExportScope.sector, sectorId: _sector),
      {'season': 2026, 'scope': 'sector', 'sector_id': _sector},
    );
  });

  testWidgets('observer has no national export', (tester) async {
    await _pump(tester, db, _user('observer'), _xlsx);
    expect(qa(StatsKeys.exportNational), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('admin without 2FA has no national export', (tester) async {
    await _pump(tester, db, _user('admin'), _xlsx);
    expect(qa(StatsKeys.exportNational), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('data manager exports a sector and shares the workbook', (tester) async {
    final (adapter, sharer) = await _pump(tester, db, _user('data_manager', sectors: [_sector]), _xlsx);
    await _open(tester);
    await tapKey(tester, NestsKeys.nationalExportScopeOption('sector'));
    expect(qa(NestsKeys.nationalExportSectorOption(_sector)), findsOneWidget);
    await tester.enterText(qa(NestsKeys.nationalExportSeason), '2026');
    await tapKey(tester, NestsKeys.nationalExportSubmit);
    final request = adapter.requests.lastWhere((r) => r.path == '/exports/nests.xlsx');
    expect(request.queryParameters, {'season': 2026, 'scope': 'sector', 'sector_id': _sector});
    expect(request.responseType, ResponseType.bytes);
    expect(sharer.saved, ['nids_2026.xlsx']);
    expect(find.textContaining('nids_2026.xlsx'), findsWidgets);
    expect(qa(NestsKeys.nationalExportSheet), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('admin with 2FA gets a ZIP above 30 nests', (tester) async {
    final (_, sharer) = await _pump(
      tester,
      db,
      _user('admin', mfa: true),
      (_) => (
        status: 200,
        headers: {
          Headers.contentTypeHeader: ['application/zip'],
          'content-disposition': ['attachment; filename="nids_2026.zip"'],
        },
        body: Uint8List.fromList([0x50, 0x4B, 3, 4]),
      ),
    );
    await _open(tester);
    await tapKey(tester, NestsKeys.nationalExportSubmit);
    expect(sharer.saved, ['nids_2026.zip']);
    await disposeApp(tester);
  });

  testWidgets('cancelling the save dialog keeps the sheet open and shows nothing', (tester) async {
    final (_, saver) = await _pump(tester, db, _user('admin', mfa: true), _xlsx);
    saver.cancel = true;
    await _open(tester);
    await tapKey(tester, NestsKeys.nationalExportSubmit);
    expect(saver.saved, isEmpty);
    expect(qa('file.saved'), findsNothing);
    expect(qa('file.save_failed'), findsNothing);
    expect(qa(NestsKeys.nationalExportSheet), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a failed save shows an error and retry saves the file', (tester) async {
    final (_, saver) = await _pump(tester, db, _user('admin', mfa: true), _xlsx);
    saver.failure = StateError('disk');
    await _open(tester);
    await tapKey(tester, NestsKeys.nationalExportSubmit);
    expect(qa('file.save_failed'), findsOneWidget);
    expect(find.text("Impossible d'enregistrer le fichier"), findsOneWidget);
    expect(qa(NestsKeys.nationalExportSheet), findsOneWidget);
    saver.failure = null;
    await tapKey(tester, 'file.save_failed.retry');
    expect(saver.saved, ['nids_2026.xlsx']);
    await disposeApp(tester);
  });

  testWidgets('sector scope needs a sector', (tester) async {
    final (adapter, sharer) = await _pump(tester, db, _user('admin', mfa: true), _xlsx);
    await _open(tester);
    await tapKey(tester, NestsKeys.nationalExportScopeOption('sector'));
    await tapKey(tester, NestsKeys.nationalExportSubmit);
    expect(_errorText(tester), contains('Choisissez un secteur'));
    expect(adapter.requests.where((r) => r.path == '/exports/nests.xlsx'), isEmpty);
    expect(sharer.saved, isEmpty);
    await disposeApp(tester);
  });

  for (final (status, code, text) in [
    (404, 'national_export_empty', 'Aucun nid pour ces critères.'),
    (403, 'national_export_forbidden', 'Réservé aux manageurs de données et aux administrateurs.'),
  ]) {
    testWidgets('server refusal $code is explained', (tester) async {
      final (_, sharer) = await _pump(tester, db, _user('data_manager'), _problem(status, code));
      await _open(tester);
      await tapKey(tester, NestsKeys.nationalExportSubmit);
      expect(_errorText(tester), contains(text));
      expect(sharer.saved, isEmpty);
      expect(qa(NestsKeys.nationalExportSheet), findsOneWidget);
      await disposeApp(tester);
    });
  }
}
