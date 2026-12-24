import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device/providers.dart';
import '../../core/diagnostics/app_build.dart';
import '../../core/diagnostics/diagnostic_report.dart';
import '../../core/ui/save_feedback.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

Future<String> diagnosticReportText(WidgetRef ref) async {
  final device = await ref.read(deviceInfoProvider).read();
  final entries = await ref.read(diagnosticJournalProvider).entries();
  final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
  return buildDiagnosticReport(
    DiagnosticContext(
      appVersion: buildVersionName,
      buildNumber: buildVersionNumber,
      platform: platform,
      device: device,
      locale: LocaleSettings.currentLocale.languageTag,
    ),
    entries,
    generatedAt: ref.read(clockProvider).now(),
  );
}

String diagnosticFilename(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  final utc = now.toUtc();
  return 'sauvbusard-diagnostic-${utc.year}${two(utc.month)}${two(utc.day)}-${two(utc.hour)}${two(utc.minute)}.txt';
}

Future<void> exportDiagnostic(BuildContext context, WidgetRef ref) async {
  final text = await diagnosticReportText(ref);
  if (!context.mounted) return;
  await saveFile(
    context,
    ref,
    filename: diagnosticFilename(ref.read(clockProvider).now()),
    bytes: Uint8List.fromList(utf8.encode(text)),
    mimeType: 'text/plain',
  );
}

Future<void> copyDiagnostic(BuildContext context, WidgetRef ref) async {
  final text = await diagnosticReportText(ref);
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  SbToast.show(
    context,
    message: t.settings.diagnostic_copied,
    qaKey: SettingsKeys.diagnosticCopied,
  );
}

Future<void> showDiagnosticSheet(BuildContext context, WidgetRef ref) {
  final s = t.settings;
  return showSbSheet<void>(
    context: context,
    title: s.diagnostic_title,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(s.diagnostic_hint),
        ),
        SbListRow(
          qaKey: SettingsKeys.diagnosticSheetExport,
          leading: const Icon(Icons.save_alt_outlined),
          title: s.diagnostic_export,
          onTap: () {
            Navigator.of(sheet).pop();
            exportDiagnostic(context, ref);
          },
        ),
        SbListRow(
          qaKey: SettingsKeys.diagnosticSheetCopy,
          leading: const Icon(Icons.content_copy_outlined),
          title: s.diagnostic_copy,
          onTap: () {
            Navigator.of(sheet).pop();
            copyDiagnostic(context, ref);
          },
        ),
      ],
    ),
  );
}
