import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/ui/sync_status_chip.dart';
import '../../i18n/strings.g.dart';
import '../capture/capture_keys.dart';
import '../map/map_keys.dart';
import '../nests/nests_keys.dart';
import '../settings/settings_keys.dart';
import 'onboarding_keys.dart';

enum StepAction { none, tap, tapOptional }

typedef StepText = String Function();

class TourStep {
  const TourStep({
    required this.id,
    required this.targets,
    required this.title,
    required this.body,
    this.action = StepAction.none,
    this.checkpoint = false,
    this.group,
    this.appliesTo,
  });

  final String id;
  final List<String> targets;
  final StepText title;
  final StepText body;
  final StepAction action;
  final bool checkpoint;
  final String? group;
  final bool Function(Me user)? appliesTo;
}

class ChapterDef {
  const ChapterDef({
    required this.id,
    required this.icon,
    required this.title,
    required this.summary,
    required this.steps,
    this.since = 1,
    this.startPath,
    this.available = _always,
  });

  final String id;
  final IconData icon;
  final StepText title;
  final StepText summary;
  final List<TourStep> steps;
  final int since;
  final String? startPath;
  final bool Function(Me user) available;

  String pathFor(Me user) => startPath ?? (user.isPending ? '/pending' : '/map');

  List<bool> get checkpoints => [for (final s in steps) s.checkpoint];

  Set<int> excludedFor(Me user) => {
    for (var i = 0; i < steps.length; i++)
      if (!(steps[i].appliesTo?.call(user) ?? true)) i,
  };

  int stepsFor(Me user) => steps.length - excludedFor(user).length;
}

bool _hasCard(Me user) => user.membershipCard.isRequired;

bool _always(Me user) => true;
bool _approved(Me user) => !user.isPending;
bool _admin(Me user) => user.isAdmin && !user.isPending;

abstract final class Chapters {
  static const capture = 'capture';
  static const map = 'map';
  static const nest = 'nest';
  static const sync = 'sync';
  static const account = 'account';
  static const report = 'report';
  static const admin = 'admin';
}

final List<ChapterDef> tutorialChapters = [
  ChapterDef(
    id: Chapters.capture,
    icon: Icons.add_location_alt_outlined,
    title: () => t.tutorial.chapters.capture.title,
    summary: () => t.tutorial.chapters.capture.summary,
    steps: [
      TourStep(
        id: 'fab',
        targets: const [CaptureKeys.fab],
        title: () => t.tutorial.steps.capture.fab.title,
        body: () => t.tutorial.steps.capture.fab.body,
        action: StepAction.tap,
        checkpoint: true,
      ),
      TourStep(
        id: 'practice',
        targets: const [OnboardingKeys.practiceBanner],
        title: () => t.tutorial.steps.capture.practice.title,
        body: () => t.tutorial.steps.capture.practice.body,
        group: 'form',
      ),
      TourStep(
        id: 'position',
        targets: const [CaptureKeys.locationSummary],
        title: () => t.tutorial.steps.capture.position.title,
        body: () => t.tutorial.steps.capture.position.body,
        group: 'form',
      ),
      TourStep(
        id: 'species',
        targets: const [CaptureKeys.species],
        title: () => t.tutorial.steps.capture.species.title,
        body: () => t.tutorial.steps.capture.species.body,
        action: StepAction.tapOptional,
        group: 'form',
      ),
      TourStep(
        id: 'sex',
        targets: const [CaptureKeys.sex],
        title: () => t.tutorial.steps.capture.sex.title,
        body: () => t.tutorial.steps.capture.sex.body,
        action: StepAction.tapOptional,
        group: 'form',
      ),
      TourStep(
        id: 'behaviour',
        targets: const [CaptureKeys.behaviour],
        title: () => t.tutorial.steps.capture.behaviour.title,
        body: () => t.tutorial.steps.capture.behaviour.body,
        action: StepAction.tapOptional,
        group: 'form',
      ),
      TourStep(
        id: 'media',
        targets: const [CaptureKeys.photoAdd, CaptureKeys.videoAdd],
        title: () => t.tutorial.steps.capture.media.title,
        body: () => t.tutorial.steps.capture.media.body,
        group: 'form',
      ),
      TourStep(
        id: 'save',
        targets: const [CaptureKeys.save],
        title: () => t.tutorial.steps.capture.save.title,
        body: () => t.tutorial.steps.capture.save.body,
        action: StepAction.tap,
        group: 'form',
      ),
      TourStep(
        id: 'after',
        targets: const [SyncChipKeys.syncNow],
        title: () => t.tutorial.steps.capture.after.title,
        body: () => t.tutorial.steps.capture.after.body,
      ),
    ],
  ),
  ChapterDef(
    id: Chapters.map,
    icon: Icons.map_outlined,
    title: () => t.tutorial.chapters.map.title,
    summary: () => t.tutorial.chapters.map.summary,
    startPath: '/map',
    available: _approved,
    steps: [
      TourStep(
        id: 'period',
        targets: const [MapKeys.periodAll, MapKeys.period30d, MapKeys.periodSeason],
        title: () => t.tutorial.steps.map.period.title,
        body: () => t.tutorial.steps.map.period.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'layers_quick',
        targets: const [MapKeys.layersQuick],
        title: () => t.tutorial.steps.map.layers_quick.title,
        body: () => t.tutorial.steps.map.layers_quick.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'layers_open',
        targets: const [MapKeys.layers],
        title: () => t.tutorial.steps.map.layers_open.title,
        body: () => t.tutorial.steps.map.layers_open.body,
        action: StepAction.tap,
        checkpoint: true,
      ),
      TourStep(
        id: 'details',
        targets: const [MapKeys.layerSectors],
        title: () => t.tutorial.steps.map.details.title,
        body: () => t.tutorial.steps.map.details.body,
        group: 'layers',
      ),
      TourStep(
        id: 'layers_close',
        targets: const [MapKeys.layersClose],
        title: () => t.tutorial.steps.map.layers_close.title,
        body: () => t.tutorial.steps.map.layers_close.body,
        action: StepAction.tap,
        group: 'layers',
      ),
      TourStep(
        id: 'legend_open',
        targets: const [MapKeys.legendToggle],
        title: () => t.tutorial.steps.map.legend_open.title,
        body: () => t.tutorial.steps.map.legend_open.body,
        action: StepAction.tap,
        checkpoint: true,
      ),
      TourStep(
        id: 'blur',
        targets: const [MapKeys.layerBlurCells],
        title: () => t.tutorial.steps.map.blur.title,
        body: () => t.tutorial.steps.map.blur.body,
        group: 'legend',
      ),
      TourStep(
        id: 'legend_close',
        targets: const [MapKeys.legendToggle],
        title: () => t.tutorial.steps.map.legend_close.title,
        body: () => t.tutorial.steps.map.legend_close.body,
        action: StepAction.tap,
        group: 'legend',
      ),
      TourStep(
        id: 'position',
        targets: const [MapKeys.myLocation],
        title: () => t.tutorial.steps.map.position.title,
        body: () => t.tutorial.steps.map.position.body,
        checkpoint: true,
      ),
    ],
  ),
  ChapterDef(
    id: Chapters.nest,
    icon: Icons.egg_outlined,
    title: () => t.tutorial.chapters.nest.title,
    summary: () => t.tutorial.chapters.nest.summary,
    startPath: '/nests',
    available: _approved,
    steps: [
      TourStep(
        id: 'create',
        targets: const [NestsKeys.create],
        title: () => t.tutorial.steps.nest.create.title,
        body: () => t.tutorial.steps.nest.create.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'filters',
        targets: const ['nests.filter.*'],
        title: () => t.tutorial.steps.nest.filters.title,
        body: () => t.tutorial.steps.nest.filters.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'open',
        targets: const ['nests.item.*'],
        title: () => t.tutorial.steps.nest.open.title,
        body: () => t.tutorial.steps.nest.open.body,
        action: StepAction.tap,
        checkpoint: true,
        group: 'detail',
      ),
      TourStep(
        id: 'lifecycle',
        targets: const [NestsKeys.detailLifecycle],
        title: () => t.tutorial.steps.nest.lifecycle.title,
        body: () => t.tutorial.steps.nest.lifecycle.body,
        group: 'detail',
      ),
      TourStep(
        id: 'next_action',
        targets: const [NestsKeys.detailNextAction],
        title: () => t.tutorial.steps.nest.next_action.title,
        body: () => t.tutorial.steps.nest.next_action.body,
        group: 'detail',
      ),
      TourStep(
        id: 'visits',
        targets: const [NestsKeys.visitAdd],
        title: () => t.tutorial.steps.nest.visits.title,
        body: () => t.tutorial.steps.nest.visits.body,
        group: 'detail',
      ),
      TourStep(
        id: 'chicks',
        targets: const [NestsKeys.chickAdd],
        title: () => t.tutorial.steps.nest.chicks.title,
        body: () => t.tutorial.steps.nest.chicks.body,
        group: 'detail',
      ),
    ],
  ),
  ChapterDef(
    id: Chapters.sync,
    icon: Icons.cloud_sync_outlined,
    title: () => t.tutorial.chapters.sync.title,
    summary: () => t.tutorial.chapters.sync.summary,
    steps: [
      TourStep(
        id: 'chip',
        targets: const [SyncChipKeys.syncNow],
        title: () => t.tutorial.steps.sync.chip.title,
        body: () => t.tutorial.steps.sync.chip.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'offline',
        targets: const [SyncChipKeys.syncNow],
        title: () => t.tutorial.steps.sync.offline.title,
        body: () => t.tutorial.steps.sync.offline.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'list',
        targets: const [OnboardingKeys.navMine],
        title: () => t.tutorial.steps.sync.list.title,
        body: () => t.tutorial.steps.sync.list.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'conflicts',
        targets: const [SyncChipKeys.syncNow],
        title: () => t.tutorial.steps.sync.conflicts.title,
        body: () => t.tutorial.steps.sync.conflicts.body,
        checkpoint: true,
      ),
    ],
  ),
  ChapterDef(
    id: Chapters.account,
    icon: Icons.shield_outlined,
    title: () => t.tutorial.chapters.account.title,
    summary: () => t.tutorial.chapters.account.summary,
    startPath: '/settings',
    steps: [
      TourStep(
        id: 'card',
        targets: const [SettingsKeys.membershipCard],
        title: () => t.tutorial.steps.account.card.title,
        body: () => t.tutorial.steps.account.card.body,
        checkpoint: true,
        appliesTo: _hasCard,
      ),
      TourStep(
        id: 'trash',
        targets: const [SettingsKeys.trash],
        title: () => t.tutorial.steps.account.trash.title,
        body: () => t.tutorial.steps.account.trash.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'export',
        targets: const [SettingsKeys.exportData],
        title: () => t.tutorial.steps.account.export.title,
        body: () => t.tutorial.steps.account.export.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'security',
        targets: const [SettingsKeys.security],
        title: () => t.tutorial.steps.account.security.title,
        body: () => t.tutorial.steps.account.security.body,
        action: StepAction.tap,
        checkpoint: true,
      ),
      TourStep(
        id: 'mfa',
        targets: const [SettingsKeys.mfaStatus, SettingsKeys.mfaEnable, SettingsKeys.mfaDisable],
        title: () => t.tutorial.steps.account.mfa.title,
        body: () => t.tutorial.steps.account.mfa.body,
        group: 'security',
      ),
      TourStep(
        id: 'codes',
        targets: const [SettingsKeys.recoveryRemaining, SettingsKeys.recoveryRegenerate],
        title: () => t.tutorial.steps.account.codes.title,
        body: () => t.tutorial.steps.account.codes.body,
        group: 'security',
      ),
    ],
  ),
  ChapterDef(
    id: Chapters.report,
    icon: Icons.flag_outlined,
    title: () => t.tutorial.chapters.report.title,
    summary: () => t.tutorial.chapters.report.summary,
    startPath: '/settings',
    steps: [
      TourStep(
        id: 'rules',
        targets: const [SettingsKeys.rules],
        title: () => t.tutorial.steps.report.rules.title,
        body: () => t.tutorial.steps.report.rules.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'how',
        targets: const [SettingsKeys.rules],
        title: () => t.tutorial.steps.report.how.title,
        body: () => t.tutorial.steps.report.how.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'reports',
        targets: const [SettingsKeys.myReports],
        title: () => t.tutorial.steps.report.reports.title,
        body: () => t.tutorial.steps.report.reports.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'blocked',
        targets: const [SettingsKeys.blockedUsers],
        title: () => t.tutorial.steps.report.blocked.title,
        body: () => t.tutorial.steps.report.blocked.body,
        checkpoint: true,
      ),
    ],
  ),
  ChapterDef(
    id: Chapters.admin,
    icon: Icons.admin_panel_settings_outlined,
    title: () => t.tutorial.chapters.admin.title,
    summary: () => t.tutorial.chapters.admin.summary,
    startPath: '/settings',
    available: _admin,
    steps: [
      TourStep(
        id: 'audit',
        targets: const [SettingsKeys.audit],
        title: () => t.tutorial.steps.admin.audit.title,
        body: () => t.tutorial.steps.admin.audit.body,
        checkpoint: true,
      ),
      TourStep(
        id: 'web',
        targets: const [SettingsKeys.audit],
        title: () => t.tutorial.steps.admin.web.title,
        body: () => t.tutorial.steps.admin.web.body,
        checkpoint: true,
      ),
    ],
  ),
];

ChapterDef? chapterById(String id) {
  for (final c in tutorialChapters) {
    if (c.id == id) return c;
  }
  return null;
}

List<ChapterDef> chaptersFor(Me user) => [
  for (final c in tutorialChapters)
    if (c.available(user)) c,
];

Map<String, int> chapterVersions() => {
  for (final c in tutorialChapters) c.id: c.since,
};

String? chapterForLocation(String location, {required bool pending}) {
  if (location == '/pending') return Chapters.capture;
  if (location == '/map') return pending ? Chapters.capture : Chapters.map;
  if (location == '/mine') return Chapters.sync;
  if (location == '/nests') return pending ? null : Chapters.nest;
  return null;
}
