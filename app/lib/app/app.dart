import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/db/app_prefs.dart';
import '../core/push/push_controller.dart';
import '../core/ui/font_licenses.dart';
import '../features/feedback/feedback_launch.dart';
import '../features/onboarding/onboarding_host.dart';
import '../i18n/strings.g.dart';
import 'router.dart';
import 'theme.dart';

class BusardApp extends ConsumerWidget {
  const BusardApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerFontLicenses();
    final prefs = ref.watch(appPrefsProvider);
    final router = ref.watch(routerProvider);
    ref.listen(pushControllerProvider, (_, _) {});
    final themeMode = switch (prefs.themeMode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return MaterialApp.router(
      title: t.shell.app_name,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      builder: (context, child) => RepaintBoundary(
        key: feedbackBoundaryKey,
        child: OnboardingHost(child: child!),
      ),
      themeMode: prefs.sunMode ? ThemeMode.light : themeMode,
      theme: buildTheme(brightness: Brightness.light, sunMode: prefs.sunMode),
      darkTheme: buildTheme(brightness: Brightness.dark, sunMode: prefs.sunMode),
      locale: TranslationProvider.of(context).flutterLocale,
      supportedLocales: AppLocaleUtils.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
