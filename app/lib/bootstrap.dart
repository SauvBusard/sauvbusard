import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/semantics.dart';

import 'app/app.dart';
import 'app/app_config.dart';
import 'core/device/providers.dart';
import 'core/log/app_log.dart';
import 'i18n/strings.g.dart';

export 'app/app_config.dart';
export 'package:flutter_riverpod/misc.dart' show Override;

Future<void> runBusard({
  AppConfig config = const AppConfig(),
  List<Override> overrides = const [],
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  installAppLog();
  if (config.qaMode) {
    SemanticsBinding.instance.ensureSemantics();
  }
  LocaleSettings.setLocale(AppLocale.fr);
  runApp(
    TranslationProvider(
      child: ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(config),
          ...overrides,
        ],
        child: const BusardApp(),
      ),
    ),
  );
}
