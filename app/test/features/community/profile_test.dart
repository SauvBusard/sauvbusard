import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/community/community_keys.dart';
import 'package:sauvbusard/features/observations/observations_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

const _bruno = '018f3333-0000-7000-8000-000000000001';

Map<String, Object?> _user({
  required String id,
  required bool endorsed,
  required int endorsements,
  bool blocked = false,
}) {
  return {
    'id': id,
    'pseudonym': 'obs_bruno',
    'display_name': null,
    'role': 'observer',
    'member_since': '2026-03',
    'observation_count': 4,
    'nest_count': 1,
    'votes_up_received': 6,
    'votes_down_received': 1,
    'endorsement_count': endorsements,
    'reputation': 72,
    'reputation_level': 'silver',
    'endorsed_by_me': endorsed,
    'blocked_by_me': blocked,
  };
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('profile shows reputation and toggles the endorsement', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var endorsed = false;
    var count = 2;
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.endsWith('/endorsement')) {
        endorsed = options.method == 'PUT';
        count += endorsed ? 1 : -1;
      }
      return (status: 200, body: _user(id: _bruno, endorsed: endorsed, endorsements: count));
    });
    await app.open(tester, '/users/$_bruno');

    expect(find.text('Membre depuis mars 2026'), findsOneWidget);
    expect(find.textContaining('72/100'), findsOneWidget);
    expect(find.text('Argent'), findsOneWidget);
    expect(find.text('Je recommande cet observateur'), findsOneWidget);

    await tester.tap(qa(CommunityKeys.profileEndorse));
    await settle(tester);
    expect(find.text('Recommandé'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(qa(CommunityKeys.profileEndorse));
    await settle(tester);
    expect(find.text('Je recommande cet observateur'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('own profile has no endorse button', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const me = '018f0000-0000-7000-8000-000000000001';
    final app = FeatureApp(db, (options) async {
      return (status: 200, body: _user(id: me, endorsed: false, endorsements: 0));
    });
    await app.open(tester, '/users/$me');

    expect(qa(CommunityKeys.profileScreen), findsOneWidget);
    expect(qa(CommunityKeys.profileEndorse), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('own profile has no menu to report or hide', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const me = '018f0000-0000-7000-8000-000000000001';
    final app = FeatureApp(db, (options) async {
      return (status: 200, body: _user(id: me, endorsed: false, endorsements: 0));
    });
    await app.open(tester, '/users/$me');
    expect(qa(CommunityKeys.profileMore), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('hiding a user shows the blocked screen and can be undone', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.contains('/me/blocks')) {
        return (
          status: options.method == 'DELETE' ? 204 : 200,
          body: options.method == 'GET'
              ? <Object?>[]
              : {'user_id': _bruno, 'pseudonym': 'obs_bruno', 'created_at': '2026-06-15T08:00:00Z'},
        );
      }
      return (status: 200, body: _user(id: _bruno, endorsed: true, endorsements: 3));
    });
    await app.open(tester, '/users/$_bruno');

    await tester.tap(qa(CommunityKeys.profileMore));
    await settle(tester);
    expect(qa(CommunityKeys.profileReport), findsOneWidget);
    await tester.tap(qa(CommunityKeys.profileBlock));
    await settle(tester);
    await tester.tap(qa(CommunityKeys.blockConfirm));
    await settle(tester);

    expect(app.requestsTo('/me/blocks/$_bruno', method: 'PUT'), hasLength(1));
    expect(qa(CommunityKeys.profileBlocked), findsOneWidget);
    expect(find.text('Vous avez masqué cet utilisateur'), findsOneWidget);
    expect(qa(CommunityKeys.profileEndorse), findsNothing);

    await tester.tap(qa(CommunityKeys.profileUnblock));
    await settle(tester);
    expect(app.requestsTo('/me/blocks/$_bruno', method: 'DELETE'), hasLength(1));
    expect(qa(CommunityKeys.profileBlocked), findsNothing);
    expect(find.text('obs_bruno'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a profile hidden by the server starts on the blocked screen', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, (options) async {
      if (options.uri.path.contains('/me/blocks')) {
        return (status: 200, body: <Object?>[]);
      }
      return (
        status: 200,
        body: _user(id: _bruno, endorsed: false, endorsements: 0, blocked: true),
      );
    });
    await app.open(tester, '/users/$_bruno');
    expect(qa(CommunityKeys.profileBlocked), findsOneWidget);
    expect(qa(ObservationsKeys.detailScreen), findsNothing);
    await disposeApp(tester);
  });
}
