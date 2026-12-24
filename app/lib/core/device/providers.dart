import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:busard_media/busard_media.dart';

import '../../app/app_config.dart';
import '../diagnostics/diagnostic_journal.dart';
import '../diagnostics/fake_device_info.dart';
import '../db/db_provider.dart';
import 'clock.dart';
import 'connectivity_service.dart';
import 'external_navigator.dart';
import 'file_saver.dart';
import 'image_intake.dart';
import 'location_service.dart';
import 'offline_http_client.dart';
import 'photo_assistant.dart';
import 'photo_source.dart';

final appConfigProvider = Provider<AppConfig>((ref) => const AppConfig());

final offlineHttpClientProvider = Provider<OfflineHttpClient>(
  (ref) => OfflineHttpClient(),
);

final clockProvider = Provider<Clock>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) {
    return FixedClock(DateTime.parse('2026-06-15T10:00:00+02:00'));
  }
  return const SystemClock();
});

final locationServiceProvider = Provider<LocationService>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return FakeLocationService();
  return const GeolocatorLocationService();
});

final diagnosticJournalProvider = Provider<DiagnosticJournal>(
  (ref) => DiagnosticJournal(ref.watch(kvDaoProvider)),
);

final deviceInfoProvider = Provider<DeviceInfoSource>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return const FakeDeviceInfo();
  return const MethodChannelDeviceInfo();
});

final imageDiagnosticsProvider = Provider<ImageDiagnostics>(
  (ref) => ImageDiagnostics(
    ref.watch(kvDaoProvider),
    journal: ref.watch(diagnosticJournalProvider),
  ),
);

final photoIntakeProvider = Provider<PhotoIntake>((ref) {
  final diagnostics = ref.watch(imageDiagnosticsProvider);
  return PhotoIntake(
    onDiagnostic: (entry) => unawaited(diagnostics.record(entry)),
    onTrace: (entry) => unawaited(ref.read(diagnosticJournalProvider).record('image', entry)),
  );
});

final photoSourceProvider = Provider<PhotoSource>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return FakePhotoSource();
  return ImagePickerPhotoSource(intake: ref.watch(photoIntakeProvider));
});

final connectivityProvider = Provider<ConnectivityService>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) {
    return FakeConnectivity(http: ref.watch(offlineHttpClientProvider));
  }
  return ConnectivityPlusService();
});

final onlineProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityProvider);
  yield await service.isOnline();
  yield* service.onlineChanges;
});

final externalNavigatorProvider = Provider<ExternalNavigator>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) {
    return RecordingExternalNavigator();
  }
  return const UrlLauncherNavigator();
});

final fileSaverProvider = Provider<FileSaver>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.fakeDevice) return FakeFileSaver(config.qaArtifactsDir);
  return const SystemFileSaver();
});

final photoAssistantProvider = Provider<PhotoAssistant>(
  (ref) => const RuleBasedAssistant(),
);
