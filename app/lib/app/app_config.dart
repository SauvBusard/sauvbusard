import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig({
    this.apiBaseUrl = 'http://localhost:8787',
    this.fakeDevice = false,
    this.qaMode = false,
    this.qaArtifactsDir,
  });

  factory AppConfig.fromEnvironment() {
    const artifacts = String.fromEnvironment('QA_ARTIFACTS_DIR');
    String? dir = artifacts.isEmpty ? null : artifacts;
    if (dir == null && !kIsWeb) {
      dir = Platform.environment['QA_ARTIFACTS_DIR'];
    }
    return AppConfig(
      apiBaseUrl: const String.fromEnvironment(
        'BUSARD_API_URL',
        defaultValue: 'http://localhost:8787',
      ),
      fakeDevice: const bool.fromEnvironment('BUSARD_FAKE_DEVICE'),
      qaMode: const bool.fromEnvironment('BUSARD_QA'),
      qaArtifactsDir: dir,
    );
  }

  final String apiBaseUrl;
  final bool fakeDevice;
  final bool qaMode;
  final String? qaArtifactsDir;

  String get apiRoot {
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    return '$base/api/v1';
  }

  String get origin =>
      apiBaseUrl.endsWith('/') ? apiBaseUrl.substring(0, apiBaseUrl.length - 1) : apiBaseUrl;
}
