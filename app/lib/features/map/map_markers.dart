import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_cluster.dart';
import 'map_keys.dart';
import 'map_models.dart';
import 'map_providers.dart';

const markerBox = 48.0;
const clusterBox = 48.0;
const markerGlyph = 36.0;

double markerBoxFor(bool sun) => sun ? 56.0 : 48.0;

class _SelectedRing extends StatelessWidget {
  const _SelectedRing({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    return Container(
      width: size + 8,
      height: size + 8,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: c.ink, width: 3),
        boxShadow: [BoxShadow(color: c.surface, spreadRadius: 2)],
      ),
      child: child,
    );
  }
}

@immutable
class MapItem {
  const MapItem.observation(MapObservation this.observation) : nest = null;
  const MapItem.nest(MapNest this.nest) : observation = null;

  final MapObservation? observation;
  final MapNest? nest;

  String get id => observation?.id ?? nest!.id;
  double get lat => observation?.lat ?? nest!.lat;
  double get lon => observation?.lon ?? nest!.lon;
  String get species => observation?.species ?? nest!.species;
  String? get author => observation?.authorPseudonym ?? nest?.authorPseudonym;
}

@immutable
class MapGroup {
  const MapGroup(this.lat, this.lon, this.items);

  final double lat;
  final double lon;
  final List<MapItem> items;

  LatLng get point => LatLng(lat, lon);

  int get nestCount => items.where((i) => i.nest != null).length;

  Map<String, int> get distribution {
    final counts = <String, int>{};
    for (final i in items) {
      counts.update(i.species, (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }
}

List<MapGroup> groupMapItems(VisibleMap visible) {
  final groups = <String, List<MapItem>>{};
  void add(MapItem item) {
    final key = '${item.lat.toStringAsFixed(5)},${item.lon.toStringAsFixed(5)}';
    groups.putIfAbsent(key, () => []).add(item);
  }

  final observations = [...visible.observations]
    ..sort((a, b) => b.observedAt.compareTo(a.observedAt));
  for (final o in observations) {
    add(MapItem.observation(o));
  }
  for (final n in visible.nests) {
    add(MapItem.nest(n));
  }
  return [
    for (final items in groups.values)
      MapGroup(items.first.lat, items.first.lon, items),
  ];
}

class MapMarkerKey extends ValueKey<String> {
  const MapMarkerKey(super.value, this.distribution, {this.nests = 0});

  final Map<String, int> distribution;
  final int nests;

  int get weight => distribution.values.fold(0, (a, b) => a + b);
}

typedef MapItemTap = void Function(MapItem item);
typedef MapGroupTap = void Function(MapGroup group);

String itemSemanticLabel(MapItem item) {
  final o = item.observation;
  if (o != null) {
    return t.map.marker.observation(
      species: speciesLabel(o.species),
      date: SbFormat.date(o.observedAt.toLocal()),
    );
  }
  final n = item.nest!;
  return t.map.marker.nest(
    species: speciesLabel(n.species),
    status: nestStatusLabel(n.status),
  );
}

Widget itemBadge(
  MapItem item, {
  double size = 36,
  bool own = false,
  bool unsynced = false,
}) {
  final o = item.observation;
  if (o != null) {
    return SbSpeciesBadge(
      species: o.species,
      size: size,
      own: own,
      unsynced: unsynced,
    );
  }
  final n = item.nest!;
  return SbNestBadge(status: n.status, species: n.species, size: size);
}

Widget itemMarkerGlyph(
  MapItem item, {
  bool own = false,
  bool unsynced = false,
}) {
  final o = item.observation;
  if (o != null) {
    return SbMapGlyph(
      species: o.species,
      size: markerGlyph,
      own: own,
      unsynced: unsynced,
    );
  }
  final n = item.nest!;
  return SbMapGlyph(
    species: n.species,
    nestStatus: n.status,
    size: markerGlyph,
  );
}

Widget _ringed(bool selected, double size, Widget child) =>
    selected ? _SelectedRing(size: size, child: child) : child;

Marker exactMarker(
  MapGroup group, {
  required Set<String> pending,
  required String? me,
  required MapItemTap onItem,
  required MapGroupTap onStack,
  String? selectedId,
  bool sun = false,
}) {
  final distribution = group.distribution;
  final box = markerBoxFor(sun);
  final selected =
      selectedId != null && group.items.any((i) => i.id == selectedId);
  if (group.items.length > 1) {
    final nests = group.nestCount;
    final label = nests == 0
        ? t.map.marker.stack(count: group.items.length)
        : t.map.marker.stack_with_nests(
            count: group.items.length,
            nests: nests,
          );
    return Marker(
      key: MapMarkerKey(
        'stack-${group.items.first.id}',
        distribution,
        nests: nests,
      ),
      point: group.point,
      width: box,
      height: box,
      child: QaId(
        MapKeys.marker('stack.${group.items.first.id}'),
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onStack(group),
            child: Center(
              child: _ringed(
                selected,
                MapClusterBubble.sizeFor(group.items.length),
                MapClusterBubble(
                  count: group.items.length,
                  distribution: distribution,
                  nests: nests,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
  final item = group.items.single;
  final o = item.observation;
  return Marker(
    key: MapMarkerKey(item.id, distribution, nests: item.nest != null ? 1 : 0),
    point: group.point,
    width: box,
    height: box,
    child: QaId(
      MapKeys.marker(item.id),
      child: Semantics(
        button: true,
        selected: selected,
        label: itemSemanticLabel(item),
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onItem(item),
          child: Center(
            child: _ringed(
              selected,
              markerGlyph,
              PulseOnce(
                id: item.id,
                child: itemMarkerGlyph(
                  item,
                  own: o != null && me != null && o.authorPseudonym == me,
                  unsynced: o != null && pending.contains(o.id),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget clusterBuilder(BuildContext context, List<Marker> markers) {
  final distribution = <String, int>{};
  var count = 0;
  var nests = 0;
  for (final m in markers) {
    final key = m.key;
    if (key is MapMarkerKey) {
      count += key.weight;
      nests += key.nests;
      key.distribution.forEach(
        (code, n) => distribution.update(code, (v) => v + n, ifAbsent: () => n),
      );
    } else {
      count += 1;
    }
  }
  return MapClusterBubble(
    count: count,
    distribution: distribution,
    nests: nests,
    semanticLabel: nests == 0
        ? t.map.marker.cluster(count: count)
        : t.map.marker.cluster_with_nests(count: count, nests: nests),
  );
}

class PulseOnce extends ConsumerStatefulWidget {
  const PulseOnce({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  ConsumerState<PulseOnce> createState() => _PulseOnceState();
}

class _PulseOnceState extends ConsumerState<PulseOnce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(newMarkerProvider) == widget.id) _play();
    });
  }

  void _play() {
    final notifier = ref.read(newMarkerProvider.notifier);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      notifier.clear(widget.id);
      return;
    }
    _controller.forward().whenComplete(() {
      if (mounted) notifier.clear(widget.id);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(newMarkerProvider, (_, next) {
      if (next == widget.id && !_controller.isAnimating) {
        _controller.reset();
        _play();
      }
    });
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final scale = 1 + 0.35 * (1 - (2 * t - 1) * (2 * t - 1));
        return Transform.scale(scale: t == 0 ? 1 : scale, child: child);
      },
    );
  }
}
