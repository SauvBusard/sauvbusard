import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand/partner_logo.dart';
import '../../core/device/providers.dart';
import '../../core/diagnostics/app_build.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'diagnostic_actions.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

const _emblemAsset = 'assets/brand/emblem.png';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final s = t.settings;
    final reference = ref.watch(referenceProvider).value;
    final contact = reference == null
        ? ''
        : reference.supportContact.isNotEmpty
        ? reference.supportContact
        : reference.privacyContactEmail;
    return QaId(
      SettingsKeys.aboutScreen,
      child: SettingsPage(
        title: s.about_title,
        parent: '/settings',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Image.asset(
                _emblemAsset,
                width: 88,
                height: 88,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    const SizedBox(width: 88, height: 88),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              t.shell.app_name,
              textAlign: TextAlign.center,
              style: sb.text.headline,
            ),
            const SizedBox(height: 4),
            QaId(
              SettingsKeys.aboutVersion,
              child: Text(
                s.version(version: '$buildVersionName ($buildVersionNumber)'),
                textAlign: TextAlign.center,
                style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
              ),
            ),
            const SizedBox(height: 12),
            SettingsGroup(
              children: [
                SbListRow(
                  qaKey: SettingsKeys.diagnosticExport,
                  leading: const Icon(Icons.save_alt_outlined),
                  title: s.diagnostic_export,
                  subtitle: s.diagnostic_export_hint,
                  onTap: () => exportDiagnostic(context, ref),
                ),
                SbListRow(
                  qaKey: SettingsKeys.diagnosticCopy,
                  leading: const Icon(Icons.content_copy_outlined),
                  title: s.diagnostic_copy,
                  subtitle: s.diagnostic_copy_hint,
                  onTap: () => copyDiagnostic(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(s.about_body, style: sb.text.body),
            const SizedBox(height: 12),
            Text(
              t.places.credits,
              style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
            ),
            const SizedBox(height: 24),
            SettingsGroup(
              children: [
                SbListRow(
                  qaKey: SettingsKeys.aboutLicenses,
                  leading: const Icon(Icons.description_outlined),
                  title: s.about_licenses,
                  subtitle: s.about_licenses_hint,
                  chevron: true,
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: t.shell.app_name,
                  ),
                ),
                if (contact.isNotEmpty)
                  SbListRow(
                    qaKey: SettingsKeys.aboutSupportContact,
                    leading: const Icon(Icons.mail_outline_rounded),
                    title: s.about_contact,
                    subtitle: contact,
                    onTap: () => ref
                        .read(externalNavigatorProvider)
                        .open(Uri(scheme: 'mailto', path: contact)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Center(child: PartnerLogo(height: 72)),
          ],
        ),
      ),
    );
  }
}
