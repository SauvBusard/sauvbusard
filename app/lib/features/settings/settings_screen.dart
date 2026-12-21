import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/app_prefs.dart';
import '../../core/api/problem.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/share_feedback.dart';
import '../../i18n/strings.g.dart';
import 'edit_profile_dialog.dart';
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
            SettingsKeys.publicProfile,
            child: ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(t.settings.public_profile),
              onTap: user == null
                  ? null
                  : () => context.push('/users/${user.id}'),
            ),
          ),
          QaId(
            SettingsKeys.editProfile,
            child: ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(t.settings.edit_profile),
              onTap: user == null ? null : () => _editProfile(context, ref),
            ),
          ),
          const Divider(),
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
                Text(
                  t.settings.theme,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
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
            SettingsKeys.exportData,
            child: ListTile(
              leading: const Icon(Icons.download_outlined),
              title: Text(t.settings.export_data),
              subtitle: Text(t.settings.export_data_hint),
              onTap: () => _export(context, ref),
            ),
          ),
          QaId(
            SettingsKeys.deleteAccount,
            child: ListTile(
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(t.settings.delete_account),
              onTap: () => context.push('/settings/delete'),
            ),
          ),
          if (user?.isAdmin ?? false)
            QaId(
              SettingsKeys.audit,
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text(t.settings.audit_open),
                onTap: () => context.push('/settings/audit'),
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

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    try {
      final json = await ref
          .read(apiClientProvider)
          .get('/me/export', (d) => d);
      final bytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(json)),
      );
      if (!context.mounted) return;
      await shareFile(
        context,
        ref,
        filename: 'sauvbusard-export.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
    } on ApiException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.isNetwork ? t.common.error_network : t.settings.export_failed,
          ),
        ),
      );
    }
  }

  Future<void> _editProfile(BuildContext context, WidgetRef ref) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const EditProfileDialog(),
    );
    if (saved != true || !context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t.settings.profile.saved)));
  }
}
