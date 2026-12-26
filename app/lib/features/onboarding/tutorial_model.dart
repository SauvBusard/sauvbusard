import 'dart:convert';

import 'package:flutter/foundation.dart';

const tutorialVersion = 1;

enum ChapterStatus { notStarted, inProgress, done }

enum WelcomeKind { pending, full }

enum FirstStepTask { practice, observation, sync, legend, rules, twoFactor }

@immutable
class ChapterProgress {
  const ChapterProgress(this.status, [this.step = 0]);

  static const none = ChapterProgress(ChapterStatus.notStarted);

  final ChapterStatus status;
  final int step;

  @override
  bool operator ==(Object other) =>
      other is ChapterProgress && other.status == status && other.step == step;

  @override
  int get hashCode => Object.hash(status, step);
}

@immutable
class TutorialData {
  const TutorialData({
    this.version = 0,
    this.welcome = const {},
    this.chapters = const {},
    this.tasks = const {},
    this.checklistDismissed = false,
    this.newsSeen,
  });

  final int version;
  final Set<WelcomeKind> welcome;
  final Map<String, ChapterProgress> chapters;
  final Set<FirstStepTask> tasks;
  final bool checklistDismissed;
  final String? newsSeen;

  ChapterProgress progress(String chapter) => chapters[chapter] ?? ChapterProgress.none;

  bool get checklistComplete => tasks.containsAll(FirstStepTask.values);

  bool get showChecklist => !checklistDismissed && !checklistComplete;

  TutorialData copyWith({
    int? version,
    Set<WelcomeKind>? welcome,
    Map<String, ChapterProgress>? chapters,
    Set<FirstStepTask>? tasks,
    bool? checklistDismissed,
    String? newsSeen,
  }) => TutorialData(
    version: version ?? this.version,
    welcome: welcome ?? this.welcome,
    chapters: chapters ?? this.chapters,
    tasks: tasks ?? this.tasks,
    checklistDismissed: checklistDismissed ?? this.checklistDismissed,
    newsSeen: newsSeen ?? this.newsSeen,
  );

  TutorialData _chapter(String id, ChapterProgress value) =>
      copyWith(chapters: {...chapters, id: value});

  TutorialData reached(String chapter, int step) {
    if (progress(chapter).status == ChapterStatus.done) return this;
    return _chapter(chapter, ChapterProgress(ChapterStatus.inProgress, step));
  }

  TutorialData restarted(String chapter) =>
      _chapter(chapter, const ChapterProgress(ChapterStatus.inProgress));

  TutorialData completed(String chapter) =>
      _chapter(chapter, const ChapterProgress(ChapterStatus.done));

  TutorialData welcomed(WelcomeKind kind) => copyWith(
    welcome: {...welcome, kind},
    version: kind == WelcomeKind.full ? tutorialVersion : version,
  );

  TutorialData acknowledged() => copyWith(version: tutorialVersion);

  TutorialData newsAcknowledged(String version) => copyWith(newsSeen: version);

  TutorialData ticked(FirstStepTask task) =>
      tasks.contains(task) ? this : copyWith(tasks: {...tasks, task});

  TutorialData dismissChecklist() => copyWith(checklistDismissed: true);

  TutorialData resetTips() => TutorialData(version: version, tasks: tasks, newsSeen: newsSeen);

  Map<String, Object?> toJson() => {
    'version': version,
    'welcome': [for (final w in welcome) w.name],
    'chapters': {
      for (final e in chapters.entries)
        e.key: {'status': e.value.status.name, 'step': e.value.step},
    },
    'tasks': [for (final t in tasks) t.name],
    'checklist_dismissed': checklistDismissed,
    if (newsSeen != null) 'news_seen': newsSeen,
  };

  String encode() => jsonEncode(toJson());

  static TutorialData decode(String? raw) {
    if (raw == null || raw.isEmpty) return const TutorialData();
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return const TutorialData();
      return fromJson(json);
    } on FormatException {
      return const TutorialData();
    }
  }

  static TutorialData fromJson(Map<String, dynamic> json) {
    T? byName<T extends Enum>(List<T> values, Object? name) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return null;
    }

    final chapters = <String, ChapterProgress>{};
    final rawChapters = json['chapters'];
    if (rawChapters is Map<String, dynamic>) {
      for (final e in rawChapters.entries) {
        final value = e.value;
        if (value is! Map<String, dynamic>) continue;
        final status = byName(ChapterStatus.values, value['status']);
        if (status == null) continue;
        final step = value['step'];
        chapters[e.key] = ChapterProgress(status, step is int && step >= 0 ? step : 0);
      }
    }
    return TutorialData(
      version: json['version'] is int ? json['version'] as int : 0,
      welcome: {
        for (final w in json['welcome'] as List<dynamic>? ?? const [])
          ?byName(WelcomeKind.values, w),
      },
      chapters: chapters,
      tasks: {
        for (final t in json['tasks'] as List<dynamic>? ?? const [])
          ?byName(FirstStepTask.values, t),
      },
      checklistDismissed: json['checklist_dismissed'] == true,
      newsSeen: json['news_seen'] is String ? json['news_seen'] as String : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TutorialData &&
      other.version == version &&
      setEquals(other.welcome, welcome) &&
      mapEquals(other.chapters, chapters) &&
      setEquals(other.tasks, tasks) &&
      other.checklistDismissed == checklistDismissed &&
      other.newsSeen == newsSeen;

  @override
  int get hashCode => Object.hash(
    version,
    Object.hashAllUnordered(welcome),
    Object.hashAllUnordered(chapters.entries.map((e) => Object.hash(e.key, e.value))),
    Object.hashAllUnordered(tasks),
    checklistDismissed,
    newsSeen,
  );
}

int resumeStep(ChapterProgress progress, List<bool> checkpoints) {
  if (progress.status != ChapterStatus.inProgress) return 0;
  for (var i = progress.step.clamp(0, checkpoints.length - 1); i > 0; i--) {
    if (checkpoints[i]) return i;
  }
  return 0;
}

List<String> chaptersNewSince(int version, Map<String, int> since) => [
  for (final e in since.entries)
    if (e.value > version) e.key,
];
