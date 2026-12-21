import 'package:url_launcher/url_launcher.dart';

abstract class ExternalNavigator {
  Future<bool> open(Uri uri);
}

class UrlLauncherNavigator implements ExternalNavigator {
  const UrlLauncherNavigator();

  @override
  Future<bool> open(Uri uri) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class RecordingExternalNavigator implements ExternalNavigator {
  final List<Uri> opened = [];

  Uri? get last => opened.isEmpty ? null : opened.last;

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}
