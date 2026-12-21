import 'package:material_ui/material_ui.dart';

import '../../core/brand/partner_logo.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.settings.about_title)),
      body: QaId(
        SettingsKeys.aboutScreen,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Icon(Icons.visibility, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              t.shell.app_name,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 16),
            Text(t.settings.about_body),
            const SizedBox(height: 32),
            const Center(child: PartnerLogo(height: 72)),
          ],
        ),
      ),
    );
  }
}
