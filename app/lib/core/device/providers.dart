import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_config.dart';
import 'clock.dart';
import 'connectivity_service.dart';
import 'external_navigator.dart';
import 'file_sharer.dart';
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

final photoSourceProvider = Provider<PhotoSource>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return FakePhotoSource();
  return ImagePickerPhotoSource();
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

final fileSharerProvider = Provider<FileSharer>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.fakeDevice) return FakeFileSharer(config.qaArtifactsDir);
  return const SharePlusFileSharer();
});

final photoAssistantProvider = Provider<PhotoAssistant>(
  (ref) => const RuleBasedAssistant(),
);
