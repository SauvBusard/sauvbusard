import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/brand/partner_logo.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import '../support/feature_app.dart';
import '../support/test_app.dart';

void main() {
  for (final size in const [Size(320, 640), Size(360, 640)]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'partner logo sits under the bar without overlap on ${size.width.toInt()}x${size.height.toInt()} x$scale',
        (tester) async {
          final db = memoryDatabase();
          addTearDown(db.close);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final app = FeatureApp(db, (options) async => (status: 200, body: <String, Object?>{}));
          await app.open(tester, '/map');

          expect(tester.takeException(), isNull);
          final logo = tester.getRect(qa(partnerLogoQaKey));
          final bar = tester.getRect(find.byType(SbAppBar));
          expect(logo.top, greaterThanOrEqualTo(bar.bottom));
          expect(logo.left, greaterThanOrEqualTo(0));
          expect(logo.right, lessThanOrEqualTo(size.width));
          expect(tester.getRect(find.byType(PartnerLogo)).height, lessThanOrEqualTo(56));
          expect(logo.height, greaterThanOrEqualTo(44));
          final text = tester.getRect(find.text('En partenariat avec la LPO Meurthe-et-Moselle, Meuse, Vosges'));
          expect(text.left, greaterThanOrEqualTo(logo.right));
          expect(text.right, lessThanOrEqualTo(size.width));
          for (final key in ['shell.sync_now', ShellKeys.navSettings]) {
            expect(logo.overlaps(tester.getRect(qa(key))), isFalse, reason: key);
          }
          expect(
            tester.getSemantics(qa(partnerLogoQaKey)).label,
            contains('LPO Meurthe-et-Moselle, Meuse, Vosges, partenaire'),
          );
          await disposeApp(tester);
        },
      );
    }
  }
}
