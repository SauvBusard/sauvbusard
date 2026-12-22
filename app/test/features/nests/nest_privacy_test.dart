import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../map/map_test_support.dart';

const _id = 'NEST_PRIVACY';
const _lat = 48.69123;
const _lon = 6.18456;

Future<({int status, Object? body})> _serve(Map<String, dynamic> nest, dynamic o) async {
  if (o.path == '/nests/$_id') {
    return (
      status: 200,
      body: {...nest, 'status_history': [], 'visits': [], 'chicks': [], 'photos': [], 'videos': []},
    );
  }
  return (status: 503, body: {'code': 'internal', 'status': 503});
}

Map<String, dynamic> _nest({
  String precision = 'exact',
  String? author,
  String? sector,
}) => {
  ...nestJson(_id, lat: _lat, lon: _lon, precision: precision),
  'author_id': author,
  'sector_id': sector,
  'local_code': 'A-01',
  'lieu_dit': 'Le Grand Champ',
  'farmer_contact': 'Agriculteur Fictif 00 00 00 00 00',
  'farmer_agreement': 'yes',
  'remarks': 'Remarque fictive',
};

Me _me({String role = 'observer', List<String> sectors = const []}) => Me(
  id: testUser.id,
  pseudonym: testUser.pseudonym,
  displayName: null,
  role: role,
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: sectors,
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, Map<String, dynamic> nest, {Me? me}) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      appWith(
        db,
        (o) => _serve(nest, o),
        session: SessionSignedIn(me ?? testUser),
      ),
    );
    await settle(tester);
    GoRouter.of(tester.element(qa('shell.nav.nests'))).push('/nests/$_id');
    await settle(tester);
  }

  testWidgets('blurred nest is drawn as an area, never as a point or coordinates', (tester) async {
    await open(tester, _nest(precision: 'blurred', author: 'other'));

    expect(qa(NestsKeys.detailMap), findsOneWidget);
    expect(find.byType(SbBlurCell), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.textContaining('48,69'), findsNothing);
    expect(find.textContaining('6,18'), findsNothing);
    expect(find.textContaining('48.69'), findsNothing);
    expect(find.textContaining('Nid flouté · maille de ~5 km'), findsOneWidget);
    expect(find.textContaining('Zone d'), findsOneWidget);
    expect(find.text('A-01 · Le Grand Champ'), findsNothing);
    expect(find.textContaining('Le Grand Champ'), findsNothing);
    expect(find.text('Remarque fictive'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('blurred nest hides the farmer group even from its author', (tester) async {
    await open(tester, _nest(precision: 'blurred', author: testUser.id));

    expect(qa(NestsKeys.detailFarmerContact), findsNothing);
    expect(find.textContaining('Agriculteur Fictif'), findsNothing);
    expect(find.text('AGRICULTEUR'), findsNothing);
    expect(qa(NestsKeys.detailEdit), findsNothing);
    expect(qa(NestsKeys.detailMore), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('exact nest shows its point and coordinates to its author, with the farmer contact', (tester) async {
    await open(tester, _nest(author: testUser.id));

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text(SbFormat.coordinates(_lat, _lon)), findsOneWidget);
    expect(find.byType(SbBlurCell), findsNothing);
    expect(qa(NestsKeys.detailFarmerContact), findsOneWidget);
    expect(find.textContaining('Agriculteur Fictif'), findsOneWidget);
    expect(find.textContaining('Jamais exporté'), findsOneWidget);
    await reveal(tester, NestsKeys.detailEdit);
    expect(qa(NestsKeys.detailEdit), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('another observer never gets the farmer contact, even if a payload carried it', (tester) async {
    await open(tester, _nest(author: 'other-author'));

    expect(qa(NestsKeys.detailFarmerContact), findsNothing);
    expect(find.textContaining('Agriculteur Fictif'), findsNothing);
    expect(find.text('AGRICULTEUR'), findsNothing);
    expect(qa(NestsKeys.detailEdit), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('another observer can report a nest, its author cannot', (tester) async {
    await open(tester, _nest(author: 'other-author'));
    await tapKey(tester, NestsKeys.detailMore);
    expect(qa(NestsKeys.detailReport), findsOneWidget);
    expect(qa(NestsKeys.detailDelete), findsNothing);
    await tapKey(tester, NestsKeys.detailReport);
    expect(qa('report.sheet'), findsOneWidget);
    await disposeApp(tester);

    await open(tester, _nest(author: testUser.id));
    await tapKey(tester, NestsKeys.detailMore);
    expect(qa(NestsKeys.detailReport), findsNothing);
    expect(qa(NestsKeys.detailDelete), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a coordinator sees the contact in their sector only', (tester) async {
    await open(
      tester,
      _nest(author: 'other-author', sector: 'sector-1'),
      me: _me(role: 'coordinator', sectors: ['sector-1']),
    );
    expect(qa(NestsKeys.detailFarmerContact), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a coordinator of another sector does not', (tester) async {
    await open(
      tester,
      _nest(author: 'other-author', sector: 'sector-1'),
      me: _me(role: 'coordinator', sectors: ['sector-2']),
    );
    expect(qa(NestsKeys.detailFarmerContact), findsNothing);
    expect(find.textContaining('Agriculteur Fictif'), findsNothing);
    await disposeApp(tester);
  });
}
