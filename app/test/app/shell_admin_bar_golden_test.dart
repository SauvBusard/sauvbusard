import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import '../features/admin/admin_support.dart';
import '../support/feature_app.dart';
import '../support/test_app.dart';

void main() {
  testWidgets('the admin bar is symmetric around the Observer button', (tester) async {
    final db = memoryDatabase();
    addTearDown(db.close);
    tester.view.physicalSize = const Size(412, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = AdminServer();
    final app = FeatureApp(db, server.handle, session: const SessionSignedIn(adminMfa));
    await app.open(tester, '/map');

    final centre = tester.getCenter(qa(CaptureKeys.fab)).dx;
    final left = tester.getCenter(qa(ShellKeys.navMine)).dx;
    final right = tester.getCenter(qa(ShellKeys.navNests)).dx;
    final admin = tester.getCenter(qa(ShellKeys.navAdmin)).dx;
    final map = tester.getCenter(qa(ShellKeys.navMap)).dx;
    expect(centre, closeTo(412 / 2, 1));
    expect(centre - left, closeTo(right - centre, 1));
    expect(centre - map, closeTo(admin - centre, 1));

    await expectLater(find.byType(SbNavBar), matchesGoldenFile('goldens/shell_admin_bar.png'));
    await disposeApp(tester);
  });
}
