import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/semantics.dart';

import 'app/app.dart';
import 'app/app_config.dart';
import 'core/device/providers.dart';
import 'core/diagnostics/error_hooks.dart';
import 'i18n/strings.g.dart';

export 'app/app_config.dart';
export 'package:flutter_riverpod/misc.dart' show Override;

Future<void> runBusard({
  AppConfig config = const AppConfig(),
  List<Override> overrides = const [],
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (config.qaMode) {
    SemanticsBinding.instance.ensureSemantics();
  }
  LocaleSettings.setLocale(AppLocale.fr);
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      ...overrides,
    ],
  );
  installErrorHooks(container.read(diagnosticJournalProvider));
  runApp(
    TranslationProvider(
      child: UncontrolledProviderScope(
        container: container,
        child: const BusardApp(),
      ),
    ),
  );
}
