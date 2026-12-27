import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/app_prefs.dart';
import '../../core/push/push_controller.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/save_feedback.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../feedback/feedback_entry.dart';
import '../field_days/field_days_keys.dart';
import '../notifications/notifications_section.dart';
import '../onboarding/onboarding_keys.dart';
import '../onboarding/whats_new_keys.dart';
import '../onboarding/whats_new_sheet.dart';
import 'membership_card_screen.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPrefsProvider);
    final notifier = ref.read(appPrefsProvider.notifier);
    final user = ref.watch(currentUserProvider);
    final s = t.settings;
    return SettingsPage(
      title: s.title,
      parent: '/map',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (user != null) _Header(user: user),
          SettingsGroup(
            title: s.section_account,
            children: [
              SbListRow(
                qaKey: SettingsKeys.identity,
                leading: const Icon(Icons.badge_outlined),
                title: t.settings.identity.title,
                chevron: true,
                onTap: user == null ? null : () => context.push('/settings/identity'),
              ),
            ],
          ),
          SettingsGroup(
            title: s.section_entry,
            children: [
              SbListRow(
                qaKey: SettingsKeys.rememberLast,
                leading: const Icon(Icons.history_rounded),
                title: s.remember_last,
                subtitle: s.remember_last_hint,
                switchValue: prefs.rememberLast,
                onSwitch: notifier.setRememberLast,
              ),
            ],
          ),
          SettingsGroup(
            title: t.fieldDays.section,
            children: [
              SbListRow(
                qaKey: FieldDaysKeys.settingsRow,
                leading: const Icon(Icons.directions_car_outlined),
                title: t.fieldDays.title,
                subtitle: t.fieldDays.settings_hint,
                chevron: true,
                onTap: () => context.push('/settings/field-days'),
              ),
              SbListRow(
                qaKey: FieldDaysKeys.settingsHomeCommune,
                leading: const Icon(Icons.home_work_outlined),
                title: t.fieldDays.commune.row,
                subtitle: user?.homeCommune?.name ?? t.fieldDays.commune.none,
                chevron: true,
                onTap: user == null
                    ? null
                    : () => context.push('/settings/home-commune'),
              ),
            ],
          ),
          SettingsGroup(
            title: s.section_display,
            children: [
              _ThemeRow(
                value: prefs.themeMode,
                sun: prefs.sunMode,
                onChanged: notifier.setThemeMode,
              ),
              SbListRow(
                qaKey: SettingsKeys.sunMode,
                leading: const Icon(Icons.wb_sunny_outlined),
                title: s.sun_mode,
                subtitle: s.sun_mode_hint,
                trailing: const _SunPreview(),
                switchValue: prefs.sunMode,
                onSwitch: notifier.setSunMode,
              ),
            ],
          ),
          SettingsGroup(
            title: s.section_security,
            children: [
              SbListRow(
                qaKey: SettingsKeys.security,
                leading: const Icon(Icons.shield_outlined),
                title: s.security,
                subtitle: (user?.totpEnabled ?? false) ? s.security_on : s.security_off,
                chevron: true,
                onTap: () => context.push('/settings/security'),
              ),
              if (user?.membershipCard.isRequired ?? false)
                SbListRow(
                  qaKey: SettingsKeys.membershipCard,
                  leading: const Icon(Icons.badge_outlined),
                  title: s.membership_card,
                  subtitle: membershipCardStatusText(user!.membershipCard),
                  chevron: true,
                  onTap: () => context.push('/settings/membership-card'),
                ),
            ],
          ),
          SettingsGroup(
            title: s.section_community,
            children: [
              SbListRow(
                qaKey: SettingsKeys.myReports,
                leading: const Icon(Icons.flag_outlined),
                title: s.my_reports,
                subtitle: s.my_reports_hint,
                chevron: true,
                onTap: () => context.push('/settings/reports'),
              ),
              SbListRow(
                qaKey: SettingsKeys.blockedUsers,
                leading: const Icon(Icons.block_rounded),
                title: s.blocked_users,
                chevron: true,
                onTap: () => context.push('/settings/blocked'),
              ),
            ],
          ),
          SettingsGroup(
            title: s.section_data,
            children: [
              SbListRow(
                qaKey: SettingsKeys.trash,
                leading: const Icon(Icons.delete_outline_rounded),
                title: s.trash,
                subtitle: s.trash_hint,
                chevron: true,
                onTap: () => context.push('/settings/trash'),
              ),
              SbListRow(
                qaKey: SettingsKeys.exportData,
                leading: const Icon(Icons.file_download_outlined),
                title: s.export_data,
                subtitle: s.export_data_hint,
                chevron: true,
                onTap: () => _export(context, ref),
              ),
            ],
          ),
          if (pushEligible(user)) const NotificationsSection(),
          SettingsGroup(
            title: s.section_help,
            children: [
              if (!(user?.isPending ?? false))
              SbListRow(
                qaKey: OnboardingKeys.settingsEntry,
                leading: const Icon(Icons.school_outlined),
                title: t.tutorial.title,
                subtitle: t.tutorial.entry_hint,
                chevron: true,
                onTap: () => context.push('/settings/tutorial'),
              ),
              SbListRow(
                qaKey: WhatsNewKeys.settingsEntry,
                leading: const Icon(Icons.new_releases_outlined),
                title: t.whatsNew.title,
                subtitle: t.whatsNew.entry_hint,
                chevron: true,
                onTap: () => openWhatsNew(context, ref),
              ),
              SbListRow(
                qaKey: SettingsKeys.glossary,
                leading: const Icon(Icons.menu_book_outlined),
                title: t.glossary.title,
                subtitle: t.glossary.entry_hint,
                chevron: true,
                onTap: () => context.push('/settings/glossary'),
              ),
              ...feedbackSettingsRow(context, ref),
              SbListRow(
                qaKey: SettingsKeys.privacyPolicy,
                leading: const Icon(Icons.privacy_tip_outlined),
                title: s.privacy_policy,
                chevron: true,
                onTap: () => context.push('/privacy'),
              ),
              SbListRow(
                qaKey: SettingsKeys.rules,
                leading: const Icon(Icons.gavel_rounded),
                title: s.rules,
                chevron: true,
                onTap: () => context.push('/rules'),
              ),
              SbListRow(
                qaKey: SettingsKeys.about,
                leading: const Icon(Icons.info_outline_rounded),
                title: s.about,
                chevron: true,
                onTap: () => context.push('/about'),
              ),
            ],
          ),
          SbButton(
            qaKey: SettingsKeys.logout,
            label: s.logout,
            kind: SbButtonKind.outline,
            expanded: true,
            leading: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
          ),
          const SizedBox(height: 8),
          SbListRow(
            qaKey: SettingsKeys.deleteAccount,
            leading: const Icon(Icons.person_remove_outlined),
            title: s.delete_account,
            danger: true,
            onTap: () => context.push('/settings/delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    try {
      final json = await ref.read(apiClientProvider).get('/me/export', (d) => d);
      final bytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(json)),
      );
      if (!context.mounted) return;
      await saveFile(
        context,
        ref,
        filename: 'sauvbusard-export.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
    } on ApiException catch (e) {
      if (!context.mounted) return;
      SbToast.show(
        context,
        message: e.isNetwork ? t.common.error_network : t.settings.export_failed,
      );
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.user});

  final Me user;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final display = user.displayName;
    final stacked = sbTextScale(context) > 1.3;
    final avatar = SbAvatar(name: user.pseudonym, size: 72, semanticLabel: user.pseudonym);
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          user.pseudonym,
          style: sb.text.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          display == null || display.isEmpty
              ? roleLabel(user.role)
              : '${roleLabel(user.role)} \u00B7 $display',
          style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
        ),
      ],
    );
    final grade = QaId(
      SettingsKeys.profileGrade,
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.settings.grade_title(grade: roleLabel(user.role)),
              style: sb.text.label,
            ),
            const SizedBox(height: 2),
            Text(
              roleDescription(user.role),
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
          ],
        ),
      ),
    );
    final top = QaId(
      SettingsKeys.editProfile,
      child: Semantics(
        button: true,
        label: t.settings.edit_profile,
        child: InkWell(
          onTap: () => context.push('/settings/profile'),
          borderRadius: BorderRadius.circular(12),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [avatar, const SizedBox(height: 12), identity],
                )
              : Row(
                  children: [
                    avatar,
                    const SizedBox(width: 16),
                    Expanded(child: identity),
                    Icon(Icons.chevron_right_rounded, color: sb.colors.inkMuted),
                  ],
                ),
        ),
      ),
    );
    final profile = Align(
      alignment: Alignment.centerLeft,
      child: SbButton(
        qaKey: SettingsKeys.publicProfile,
        label: t.settings.public_profile,
        kind: SbButtonKind.tonal,
        leading: const Icon(Icons.person_outline_rounded),
        onPressed: () => context.push('/users/${user.id}'),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [top, const SizedBox(height: 12), grade, const SizedBox(height: 12), profile],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                top,
                const SizedBox(height: 12),
                grade,
                const SizedBox(height: 12),
                profile,
              ],
            ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({required this.value, required this.sun, required this.onChanged});

  final String value;
  final bool sun;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.settings;
    SbChoice<String> choice(String code, String label) =>
        SbChoice(value: code, label: label, enabled: !sun);
    return Padding(
      padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.theme, style: sb.text.label),
          const SizedBox(height: 8),
          SbSegmented<String>(
            groupLabel: s.theme,
            value: value,
            onChanged: onChanged,
            optionQaKey: (c) => 'settings.theme.${c.value}',
            choices: [
              choice('system', s.theme_system),
              choice('light', s.theme_light),
              choice('dark', s.theme_dark),
            ],
          ),
          if (sun) ...[
            const SizedBox(height: 8),
            Text(
              s.theme_sun_note,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _SunPreview extends StatelessWidget {
  const _SunPreview();

  @override
  Widget build(BuildContext context) {
    final sunColors = SbTheme.of(SbMode.sun).colors;
    return Semantics(
      label: t.settings.sun_preview,
      image: true,
      excludeSemantics: true,
      child: Container(
        width: 44,
        height: 36,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: sunColors.background,
          borderRadius: BorderRadius.circular(SbRadius.xs),
          border: Border.all(color: sunColors.lineStrong, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(width: 22, height: 3, color: sunColors.ink),
            Container(
              height: 9,
              decoration: BoxDecoration(
                color: sunColors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
