import '../../core/db/database.dart';
import '../../core/ui/ui.dart';

enum MineFilter {
  all('all'),
  pending('pending'),
  error('error'),
  season('season');

  const MineFilter(this.code);
  final String code;
}

enum MineSync { sent, pending, error }

class MineEntry {
  const MineEntry({
    required this.observation,
    required this.sync,
    required this.photoCount,
    this.videoCount = 0,
    this.waitingPhotos = 0,
    this.waitingVideos = 0,
  });

  final Observation observation;
  final MineSync sync;
  final int photoCount;
  final int videoCount;
  final int waitingPhotos;
  final int waitingVideos;

  String get id => observation.id;
}

class MineMediaCounts {
  const MineMediaCounts({this.total = const {}, this.waiting = const {}});

  final Map<String, int> total;
  final Map<String, int> waiting;
}

class MineDay {
  const MineDay({required this.label, required this.entries});

  final String label;
  final List<MineEntry> entries;
}

List<MineEntry> buildEntries(
  List<Observation> observations,
  Set<String> pending,
  Map<String, int> photoCounts, {
  Map<String, int> videoCounts = const {},
  Map<String, int> waitingPhotos = const {},
  Map<String, int> waitingVideos = const {},
}) => [
  for (final o in observations)
    MineEntry(
      observation: o,
      sync: o.syncError != null
          ? MineSync.error
          : pending.contains(o.id) ||
                (waitingPhotos[o.id] ?? 0) > 0 ||
                (waitingVideos[o.id] ?? 0) > 0
          ? MineSync.pending
          : MineSync.sent,
      photoCount: photoCounts[o.id] ?? 0,
      videoCount: videoCounts[o.id] ?? 0,
      waitingPhotos: waitingPhotos[o.id] ?? 0,
      waitingVideos: waitingVideos[o.id] ?? 0,
    ),
];

bool matchesFilter(MineEntry entry, MineFilter filter, DateTime now) =>
    switch (filter) {
      MineFilter.all => true,
      MineFilter.pending => entry.sync == MineSync.pending,
      MineFilter.error => entry.sync == MineSync.error,
      MineFilter.season =>
        entry.observation.observedAt.toLocal().year == now.year,
    };

List<MineDay> groupByDay(
  List<MineEntry> entries,
  DateTime now, {
  required String today,
  required String yesterday,
}) {
  final days = <MineDay>[];
  String? currentKey;
  for (final entry in entries) {
    final local = entry.observation.observedAt.toLocal();
    final key = '${local.year}-${local.month}-${local.day}';
    if (key != currentKey) {
      currentKey = key;
      days.add(
        MineDay(
          label: SbFormat.relativeDay(
            local,
            now,
            today: today,
            yesterday: yesterday,
          ),
          entries: [],
        ),
      );
    }
    days.last.entries.add(entry);
  }
  return days;
}
