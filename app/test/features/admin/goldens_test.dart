import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/admin/admin_home_screen.dart';
import 'package:sauvbusard/features/admin/admin_keys.dart';
import 'package:sauvbusard/features/admin/admin_models.dart';
import 'package:sauvbusard/features/admin/admin_report_detail_screen.dart';
import 'package:sauvbusard/features/admin/admin_reports_screen.dart';
import 'package:sauvbusard/features/admin/user_detail_screen.dart';
import 'package:sauvbusard/features/admin/users_screen.dart';
import 'package:sauvbusard/features/admin/validations_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/fake_adapter.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'admin_support.dart';

typedef _Act = Future<void> Function(WidgetTester tester);

class _Case {
  const _Case(
    this.name,
    this.builder, {
    this.user = adminMfa,
    this.modes = SbMode.values,
    this.widths = const [412],
    this.scale2 = false,
    this.only2 = false,
    this.height = 892,
    this.setup,
    this.act,
  });

  final String name;
  final Widget Function() builder;
  final Me user;
  final List<SbMode> modes;
  final List<double> widths;
  final bool scale2;
  final bool only2;
  final double height;
  final void Function(AdminServer server)? setup;
  final _Act? act;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(qa(key));
  await tester.pump();
  await tester.tap(qa(key));
  await settle(tester);
}

final _narrow = [SbMode.light, SbMode.dark];

AdminReportGroup _reportGroup(int index) => AdminReportGroup.fromJson(sampleReportGroups()[index]);

final _cases = <_Case>[
  _Case('home', () => const Material(child: AdminHomeScreen()), scale2: true),
  _Case('home_narrow', () => const Material(child: AdminHomeScreen()), widths: [320], modes: _narrow, only2: true),
  _Case('validations', () => const ValidationsScreen(), scale2: true),
  _Case('validations_narrow', () => const ValidationsScreen(), widths: [320], modes: _narrow, only2: true),
  _Case('validations_empty', () => const ValidationsScreen(), modes: [SbMode.light], setup: (s) => s.users = []),
  _Case('validations_offline', () => const ValidationsScreen(), modes: [SbMode.light], setup: (s) => s.offline = true),
  _Case('gate_enrol', () => const ValidationsScreen(), user: adminNoMfa, scale2: true),
  _Case('gate_enrol_narrow', () => const ValidationsScreen(), user: adminNoMfa, widths: [320], modes: _narrow, only2: true),
  _Case(
    'gate_relogin',
    () => const ValidationsScreen(),
    user: adminNoMfa.copyWith(totpEnabled: true),
    modes: [SbMode.light],
  ),
  _Case('reports', () => const AdminReportsScreen(), scale2: true, height: 1500),
  _Case(
    'reports_narrow',
    () => const AdminReportsScreen(),
    widths: [320],
    modes: _narrow,
    only2: true,
    height: 3000,
  ),
  _Case(
    'reports_closed',
    () => const AdminReportsScreen(),
    modes: [SbMode.light],
    height: 900,
    act: (tester) => _tapKey(tester, '${AdminKeys.reportsFilter}.option.actioned'),
  ),
  _Case(
    'reports_empty',
    () => const AdminReportsScreen(),
    modes: [SbMode.light],
    setup: (s) => s.reportGroups = [],
  ),
  _Case(
    'report_detail',
    () => AdminReportDetailScreen(group: _reportGroup(0)),
    modes: [SbMode.light, SbMode.dark],
    scale2: true,
    height: 2400,
  ),
  _Case(
    'report_detail_user',
    () => AdminReportDetailScreen(group: _reportGroup(2)),
    modes: [SbMode.light],
    height: 2200,
  ),
  _Case(
    'report_detail_closed',
    () => AdminReportDetailScreen(group: _reportGroup(5)),
    modes: [SbMode.light],
    height: 1200,
  ),
  _Case('users', () => const UsersScreen(), scale2: true),
  _Case('users_narrow', () => const UsersScreen(), widths: [320], modes: _narrow, only2: true),
  _Case('user_pending', () => const AdminUserScreen(id: 'u-pending-1'), scale2: true, height: 2400),
  _Case(
    'user_pending_narrow',
    () => const AdminUserScreen(id: 'u-pending-1'),
    widths: [320],
    modes: _narrow,
    only2: true,
    height: 3600,
  ),
  _Case(
    'user_pending_blocked',
    () => const AdminUserScreen(id: 'u-pending-2'),
    modes: [SbMode.light],
    height: 2000,
  ),
  _Case(
    'user_active_coordinator',
    () => const AdminUserScreen(id: 'u-coord'),
    modes: [SbMode.light, SbMode.dark],
    height: 2600,
    setup: (s) => s.find('u-coord')!['coordinator_sector_ids'] = ['s-nord'],
  ),
  _Case(
    'user_role_sectors',
    () => const AdminUserScreen(id: 'u-active'),
    modes: [SbMode.light],
    height: 2800,
    act: (tester) => _tapKey(tester, AdminKeys.roleOption('data_manager')),
  ),
  _Case(
    'user_suspended',
    () => const AdminUserScreen(id: 'u-suspended'),
    modes: [SbMode.light, SbMode.sun],
    height: 2000,
  ),
  _Case(
    'user_error',
    () => const AdminUserScreen(id: 'u-pending-1'),
    modes: [SbMode.light],
    height: 2400,
    setup: (s) => s.failStatus = 'membership_card_missing',
    act: (tester) => _tapKey(tester, AdminKeys.userApprove),
  ),
];

void main() {
  setUpAll(loadBundledFonts);

  for (final c in _cases) {
    for (final mode in c.modes) {
      for (final width in c.widths) {
        for (final scale in c.only2 ? [2.0] : [1.0, if (c.scale2) 2.0]) {
          final name = '${c.name}_${mode.name}_w${width.round()}_x${scale.toStringAsFixed(0)}';
          testWidgets('golden $name', (tester) async {
            LocaleSettings.setLocale(AppLocale.fr);
            final db = memoryDatabase();
            addTearDown(db.close);
            final server = AdminServer();
            c.setup?.call(server);
            final dio = buildDio('http://test/api/v1')..httpClientAdapter = FakeAdapter(server.handle);
            final key = GlobalKey();
            tester.view.physicalSize = Size(width, c.height);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            await tester.pumpWidget(
              TranslationProvider(
                child: ProviderScope(
                  overrides: [
                    ...testOverrides(db, session: SessionSignedIn(c.user)),
                    dioProvider.overrideWithValue(dio),
                    syncStatusProvider.overrideWith((ref) => Stream.value(0)),
                    syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
                    clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 23, 10))),
                  ],
                  child: RepaintBoundary(
                    key: key,
                    child: MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: themeFor(mode),
                      builder: (context, child) => MediaQuery(
                        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                        child: child!,
                      ),
                      home: c.builder(),
                    ),
                  ),
                ),
              ),
            );
            await settle(tester);
            await c.act?.call(tester);
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull);
            await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
          }, skip: !Platform.isLinux);
        }
      }
    }
  }
}
