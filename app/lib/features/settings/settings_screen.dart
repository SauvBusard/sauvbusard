import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/app_prefs.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPrefsProvider);
    final notifier = ref.read(appPrefsProvider.notifier);
    final user = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.settings.title)),
      body: ListView(
        children: [
          if (user != null)
            ListTile(
              leading: const Icon(Icons.person),
              title: Text(t.settings.account(pseudonym: user.pseudonym)),
            ),
          QaId(
            SettingsKeys.rememberLast,
            child: SwitchListTile(
              title: Text(t.settings.remember_last),
              value: prefs.rememberLast,
              onChanged: notifier.setRememberLast,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.settings.theme, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'system',
                      label: QaId(
                        SettingsKeys.themeSystem,
                        child: Text(t.settings.theme_system),
                      ),
                    ),
                    ButtonSegment(
                      value: 'light',
                      label: QaId(
                        SettingsKeys.themeLight,
                        child: Text(t.settings.theme_light),
                      ),
                    ),
                    ButtonSegment(
                      value: 'dark',
                      label: QaId(
                        SettingsKeys.themeDark,
                        child: Text(t.settings.theme_dark),
                      ),
                    ),
                  ],
                  selected: {prefs.themeMode},
                  onSelectionChanged: (s) => notifier.setThemeMode(s.first),
                ),
              ],
            ),
          ),
          QaId(
            SettingsKeys.sunMode,
            child: SwitchListTile(
              title: Text(t.settings.sun_mode),
              subtitle: Text(t.settings.sun_mode_hint),
              value: prefs.sunMode,
              onChanged: notifier.setSunMode,
            ),
          ),
          const Divider(),
          QaId(
            SettingsKeys.privacyPolicy,
            child: ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text(t.settings.privacy_policy),
              onTap: () => context.push('/privacy'),
            ),
          ),
          QaId(
            SettingsKeys.about,
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(t.settings.about),
              onTap: () => context.push('/about'),
            ),
          ),
          const Divider(),
          QaId(
            SettingsKeys.logout,
            child: ListTile(
              leading: const Icon(Icons.logout),
              title: Text(t.settings.logout),
              onTap: () => ref.read(sessionProvider.notifier).logout(),
            ),
          ),
        ],
      ),
    );
  }
}
