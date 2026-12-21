import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/community/community_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

const _bruno = '018f3333-0000-7000-8000-000000000001';

Map<String, Object?> _user({
  required String id,
  required bool endorsed,
  required int endorsements,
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
  };
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('profile shows reputation and toggles the endorsement', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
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

    expect(find.text('03/2026'), findsOneWidget);
    expect(find.text('72 / 100'), findsOneWidget);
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
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const me = '018f0000-0000-7000-8000-000000000001';
    final app = FeatureApp(db, (options) async {
      return (status: 200, body: _user(id: me, endorsed: false, endorsements: 0));
    });
    await app.open(tester, '/users/$me');

    expect(qa(CommunityKeys.profileScreen), findsOneWidget);
    expect(qa(CommunityKeys.profileEndorse), findsNothing);
    await disposeApp(tester);
  });
}
