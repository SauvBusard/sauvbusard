import 'package:busard_media/busard_media.dart';

class DiagnosticContext {
  const DiagnosticContext({
    required this.appVersion,
    required this.buildNumber,
    required this.platform,
    required this.device,
    required this.locale,
  });

  final String appVersion;
  final String buildNumber;
  final String platform;
  final DeviceInfo device;
  final String locale;
}

String buildDiagnosticReport(
  DiagnosticContext context,
  List<String> entries, {
  required DateTime generatedAt,
}) {
  final lines = <String>[
    'SauvBusard - journal de diagnostic',
    'Généré : ${generatedAt.toUtc().toIso8601String().substring(0, 19)}Z',
    'Version : ${context.appVersion} (${context.buildNumber})',
    'Plateforme : ${context.platform}',
    'Système : ${context.device.os}',
    'Appareil : ${context.device.model}',
    if (context.device.abis.isNotEmpty) 'Architectures : ${context.device.abis}',
    'Langue : ${context.locale}',
    'Entrées : ${entries.length}',
    '',
    if (entries.isEmpty) '(aucune entrée)' else ...entries,
    '',
  ];
  return lines.join('\n');
}
