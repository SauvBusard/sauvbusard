import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/settings/settings_page.dart';
import 'package:sauvbusard/features/settings/trash/trash_controller.dart';
import 'package:sauvbusard/features/settings/trash/trash_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../../core/ui/ui_test_support.dart';
import '../../../support/test_app.dart';
import 'trash_support.dart';

class _Case {
  const _Case(
    this.name,
    this.trash, {
    this.scale2 = false,
    this.modes = SbMode.values,
  });

  final String name;
  final AsyncValue<TrashState> Function() trash;
  final bool scale2;
  final List<SbMode> modes;
}

Widget _page(AsyncValue<TrashState> trash) => SettingsPage(
  title: t.trash.title,
  child: TrashBody(
    trash: trash,
    now: fixedNow,
    onRestore: (_) {},
    onPurge: (_) {},
    onEmpty: () {},
    onRetry: () {},
    onMore: () {},
    skeletonDelay: Duration.zero,
  ),
);

final _cases = <_Case>[
  _Case(
    'trash_filled',
    () => AsyncData(TrashState(items: sampleItems())),
    scale2: true,
  ),
  _Case(
    'trash_busy',
    () => AsyncData(TrashState(items: sampleItems(), busy: {obsId})),
    modes: [SbMode.light],
  ),
  _Case(
    'trash_more',
    () => AsyncData(
      TrashState(items: sampleItems().take(2).toList(), nextCursor: '2'),
    ),
    modes: [SbMode.light],
  ),
  _Case('trash_empty', () => const AsyncData(TrashState())),
  _Case(
    'trash_offline',
    () => AsyncError(const ApiException.network(), StackTrace.empty),
  ),
  _Case(
    'trash_error',
    () => AsyncError(const ApiException.unexpected(), StackTrace.empty),
    modes: [SbMode.light],
  ),
  _Case('trash_loading', () => const AsyncLoading(), modes: [SbMode.light]),
];

void main() {
  setUpAll(loadBundledFonts);

  for (final c in _cases) {
    for (final mode in c.modes) {
      for (final scale in [1.0, if (c.scale2) 2.0]) {
        final name = '${c.name}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          LocaleSettings.setLocale(AppLocale.fr);
          final db = memoryDatabase();
          addTearDown(db.close);
          final key = GlobalKey();
          tester.view.physicalSize = const Size(412, 892);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            TranslationProvider(
              child: ProviderScope(
                overrides: [
                  ...testOverrides(
                    db,
                    session: const SessionSignedIn(testUser),
                  ),
                  syncStatusProvider.overrideWith((ref) => Stream.value(0)),
                  syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
                ],
                child: RepaintBoundary(
                  key: key,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: themeFor(mode),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!,
                    ),
                    home: _page(c.trash()),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(key),
            matchesGoldenFile('goldens/$name.png'),
          );
        }, skip: !Platform.isLinux);
      }
    }
  }
}
