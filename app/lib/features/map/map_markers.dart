import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_models.dart';
import 'map_providers.dart';

const markerBox = 48.0;
const clusterBox = 52.0;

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
  bool get blurred => observation?.blurred ?? nest!.blurred;
  String? get author => observation?.authorPseudonym ?? nest?.authorPseudonym;
}

@immutable
class MapGroup {
  const MapGroup(this.lat, this.lon, this.items);

  final double lat;
  final double lon;
  final List<MapItem> items;

  LatLng get point => LatLng(lat, lon);

  Map<String, int> get distribution {
    final counts = <String, int>{};
    for (final i in items) {
      counts.update(i.species, (n) => n + 1, ifAbsent: () => 1);
    }
    return counts;
  }
}

class MapGroups {
  const MapGroups({required this.exact, required this.blurred});

  final List<MapGroup> exact;
  final List<MapGroup> blurred;
}

MapGroups groupMapItems(VisibleMap visible) {
  final exact = <String, List<MapItem>>{};
  final blurred = <String, List<MapItem>>{};
  void add(MapItem item) {
    final digits = item.blurred ? 4 : 5;
    final key =
        '${item.lat.toStringAsFixed(digits)},${item.lon.toStringAsFixed(digits)}';
    (item.blurred ? blurred : exact).putIfAbsent(key, () => []).add(item);
  }

  final observations = [...visible.observations]
    ..sort((a, b) => b.observedAt.compareTo(a.observedAt));
  for (final o in observations) {
    add(MapItem.observation(o));
  }
  for (final n in visible.nests) {
    add(MapItem.nest(n));
  }
  List<MapGroup> build(Map<String, List<MapItem>> source) => [
    for (final items in source.values)
      MapGroup(items.first.lat, items.first.lon, items),
  ];
  return MapGroups(exact: build(exact), blurred: build(blurred));
}

class MapMarkerKey extends ValueKey<String> {
  const MapMarkerKey(super.value, this.distribution);

  final Map<String, int> distribution;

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

Marker exactMarker(
  MapGroup group, {
  required Set<String> pending,
  required String? me,
  required MapItemTap onItem,
  required MapGroupTap onStack,
}) {
  final distribution = group.distribution;
  if (group.items.length > 1) {
    final label = t.map.marker.stack(count: group.items.length);
    return Marker(
      key: MapMarkerKey('stack-${group.items.first.id}', distribution),
      point: group.point,
      width: clusterBox,
      height: clusterBox,
      child: QaId(
        MapKeys.marker('stack.${group.items.first.id}'),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onStack(group),
            child: Center(
              child: SbClusterBubble(
                count: group.items.length,
                distribution: distribution,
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
    key: MapMarkerKey(item.id, distribution),
    point: group.point,
    width: markerBox,
    height: markerBox,
    child: QaId(
      MapKeys.marker(item.id),
      child: Semantics(
        button: true,
        label: itemSemanticLabel(item),
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onItem(item),
          child: Center(
            child: PulseOnce(
              id: item.id,
              child: itemBadge(
                item,
                own: o != null && me != null && o.authorPseudonym == me,
                unsynced: o != null && pending.contains(o.id),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Marker blurMarker(
  MapGroup group, {
  required MapItemTap onItem,
  required MapGroupTap onStack,
}) {
  final single = group.items.length == 1;
  final id = single ? group.items.single.id : 'cell.${group.items.first.id}';
  return Marker(
    point: group.point,
    width: markerBox,
    height: markerBox,
    child: QaId(
      MapKeys.marker(id),
      child: Semantics(
        button: true,
        label: single
            ? itemSemanticLabel(group.items.single)
            : t.map.marker.cell(count: group.items.length),
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => single ? onItem(group.items.single) : onStack(group),
          child: Center(
            child: SbBlurCell(pill: true, count: group.items.length),
          ),
        ),
      ),
    ),
  );
}

Widget clusterBuilder(BuildContext context, List<Marker> markers) {
  final distribution = <String, int>{};
  var count = 0;
  for (final m in markers) {
    final key = m.key;
    if (key is MapMarkerKey) {
      count += key.weight;
      key.distribution.forEach(
        (code, n) => distribution.update(code, (v) => v + n, ifAbsent: () => n),
      );
    } else {
      count += 1;
    }
  }
  return SbClusterBubble(
    count: count,
    distribution: distribution,
    semanticLabel: t.map.marker.cluster(count: count),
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
