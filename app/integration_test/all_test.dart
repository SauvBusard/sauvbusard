import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test.dart';

import 'p00_smoke_test.dart' as s_p00_smoke;
import 'p01_registration_test.dart' as s_p01_registration;
import 'p02_login_test.dart' as s_p02_login;
import 'p03_capture_full_test.dart' as s_p03_capture_full;
import 'p04_defaults_test.dart' as s_p04_defaults;
import 'p05_map_point_gallery_test.dart' as s_p05_map_point_gallery;
import 'p06_offline_sync_test.dart' as s_p06_offline_sync;
import 'p07_edit_delete_test.dart' as s_p07_edit_delete;
import 'p08_map_test.dart' as s_p08_map;
import 'p09_join_test.dart' as s_p09_join;
import 'p10_vote_test.dart' as s_p10_vote;
import 'p11_profile_test.dart' as s_p11_profile;
import 'p12_nest_cycle_test.dart' as s_p12_nest_cycle;
import 'p13_nest_failure_test.dart' as s_p13_nest_failure;
import 'p14_stats_test.dart' as s_p14_stats;
import 'p15_csv_export_test.dart' as s_p15_csv_export;
import 'p18_export_data_test.dart' as s_p18_export_data;
import 'p19_delete_account_test.dart' as s_p19_delete_account;
import 'p20_roles_blur_test.dart' as s_p20_roles_blur;
import 'p21_errors_test.dart' as s_p21_errors;
import 'p22_conflict_test.dart' as s_p22_conflict;
import 'p23_display_test.dart' as s_p23_display;
import 'p24_video_test.dart' as s_p24_video;
import 'p25_video_limits_test.dart' as s_p25_video_limits;
import 'p25_video_quota_test.dart' as s_p25_video_quota;
import 'p26_media_visibility_test.dart' as s_p26_media_visibility;
import 'p27_photos_device_test.dart' as s_p27_photos_device;
import 'p28_account_approval_test.dart' as s_p28_account_approval;
import 'p29_recovery_test.dart' as s_p29_recovery;
import 'p30_two_factor_test.dart' as s_p30_two_factor;
import 'p31_trash_test.dart' as s_p31_trash;
import 'p33_rules_reports_test.dart' as s_p33_rules_reports;
import 'p52_membership_card_test.dart' as s_p52_membership_card;
import 'p57_onboarding_test.dart' as s_p57_onboarding;
import 'p60_push_test.dart' as s_p60_push;
import 'p66_history_test.dart' as s_p66_history;
import 'p61_feedback_test.dart' as s_p61_feedback;
import 'p68_field_days_test.dart' as s_p68_field_days;
import 'p64_national_export_test.dart' as s_p64_national_export;
import 'p70_admin_app_test.dart' as s_p70_admin_app;
import 'p74_grades_test.dart' as s_p74_grades;
import 'p81_territory_test.dart' as s_p81_territory;
import 'p84_admin_messages_test.dart' as s_p84_admin_messages;

final _scenarios = <String, void Function()>{
  'p00_smoke': s_p00_smoke.main,
  'p01_registration': s_p01_registration.main,
  'p02_login': s_p02_login.main,
  'p03_capture_full': s_p03_capture_full.main,
  'p04_defaults': s_p04_defaults.main,
  'p05_map_point_gallery': s_p05_map_point_gallery.main,
  'p06_offline_sync': s_p06_offline_sync.main,
  'p07_edit_delete': s_p07_edit_delete.main,
  'p08_map': s_p08_map.main,
  'p09_join': s_p09_join.main,
  'p10_vote': s_p10_vote.main,
  'p11_profile': s_p11_profile.main,
  'p12_nest_cycle': s_p12_nest_cycle.main,
  'p13_nest_failure': s_p13_nest_failure.main,
  'p14_stats': s_p14_stats.main,
  'p15_csv_export': s_p15_csv_export.main,
  'p18_export_data': s_p18_export_data.main,
  'p19_delete_account': s_p19_delete_account.main,
  'p20_roles_blur': s_p20_roles_blur.main,
  'p21_errors': s_p21_errors.main,
  'p22_conflict': s_p22_conflict.main,
  'p23_display': s_p23_display.main,
  'p24_video': s_p24_video.main,
  'p25_video_limits': s_p25_video_limits.main,
  'p25_video_quota': s_p25_video_quota.main,
  'p26_media_visibility': s_p26_media_visibility.main,
  'p27_photos_device': s_p27_photos_device.main,
  'p28_account_approval': s_p28_account_approval.main,
  'p29_recovery': s_p29_recovery.main,
  'p30_two_factor': s_p30_two_factor.main,
  'p31_trash': s_p31_trash.main,
  'p33_rules_reports': s_p33_rules_reports.main,
  'p52_membership_card': s_p52_membership_card.main,
  'p57_onboarding': s_p57_onboarding.main,
  'p60_push': s_p60_push.main,
  'p66_history': s_p66_history.main,
  'p61_feedback': s_p61_feedback.main,
  'p68_field_days': s_p68_field_days.main,
  'p64_national_export': s_p64_national_export.main,
  'p70_admin_app': s_p70_admin_app.main,
  'p74_grades': s_p74_grades.main,
  'p81_territory': s_p81_territory.main,
  'p84_admin_messages': s_p84_admin_messages.main,
};

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final wanted = Platform.environment['QA_SCENARIO_FILE'];
  final main = wanted == null ? null : _scenarios[wanted];
  if (main == null) {
    stderr.writeln('QA_SCENARIO_FILE inconnu : $wanted (${_scenarios.keys.join(", ")})');
    exit(2);
  }
  main();
  final done = Platform.environment['QA_DONE_FILE'];
  if (done != null && done.isNotEmpty) {
    unawaited(binding.allTestsPassed.future.then((ok) {
      File(done).writeAsStringSync(jsonEncode({'scenario': wanted, 'passed': ok}));
      exit(ok ? 0 : 1);
    }));
  }
}
