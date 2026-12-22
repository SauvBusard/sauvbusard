import 'package:flutter/foundation.dart' show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:flutter/services.dart';

var _registered = false;

void registerFontLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Atkinson Hyperlegible Next',
    ], await rootBundle.loadString('assets/fonts/OFL-AtkinsonHyperlegibleNext.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Atkinson Hyperlegible Mono',
    ], await rootBundle.loadString('assets/fonts/OFL-AtkinsonHyperlegibleMono.txt'));
  });
}
