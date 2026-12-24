import 'package:busard_media/busard_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/diagnostics/diagnostic_report.dart';
import 'package:sauvbusard/features/settings/diagnostic_actions.dart';

void main() {
  const context = DiagnosticContext(
    appVersion: '0.2.6',
    buildNumber: '12',
    platform: 'android',
    device: DeviceInfo(model: 'Google Pixel 8', os: 'Android 15 (API 35)', abis: 'arm64-v8a'),
    locale: 'fr',
  );

  test('report carries version, device, locale and the journal', () {
    final text = buildDiagnosticReport(
      context,
      ['2026-12-24T10:30:59 image dec-ArgumentError'],
      generatedAt: DateTime.utc(2026, 12, 24, 11),
    );
    expect(text, contains('Version : 0.2.6 (12)'));
    expect(text, contains('Plateforme : android'));
    expect(text, contains('Système : Android 15 (API 35)'));
    expect(text, contains('Appareil : Google Pixel 8'));
    expect(text, contains('Langue : fr'));
    expect(text, contains('Généré : 2026-12-24T11:00:00Z'));
    expect(text, contains('image dec-ArgumentError'));
  });

  test('an empty journal says so', () {
    final text = buildDiagnosticReport(context, const [], generatedAt: DateTime.utc(2026, 12, 24));
    expect(text, contains('(aucune entrée)'));
  });

  test('file name is dated in UTC and has no personal data', () {
    expect(diagnosticFilename(DateTime.utc(2026, 12, 4, 9, 5)), 'sauvbusard-diagnostic-20261204-0905.txt');
  });
}
