import 'package:material_ui/material_ui.dart';

import '../../core/brand/partner_logo.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_layout.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Scaffold(
      backgroundColor: sb.colors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      emblemAsset,
                      width: 96,
                      height: 96,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: 16),
                    Text(t.shell.app_name, style: sb.text.headline),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: sb.colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: PartnerLogo(),
            ),
          ],
        ),
      ),
    );
  }
}
