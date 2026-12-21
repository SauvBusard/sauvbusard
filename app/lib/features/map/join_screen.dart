import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/db/database.dart';
import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'geo.dart' show bearingDegrees, distanceMeters;
import 'map_keys.dart';

class JoinTarget {
  const JoinTarget({
    required this.lat,
    required this.lon,
    required this.species,
    required this.joinable,
    required this.observedAt,
  });

  final double lat;
  final double lon;
  final String species;
  final bool joinable;
  final DateTime observedAt;
}

final joinTargetProvider = FutureProvider.autoDispose
    .family<JoinTarget?, String>((ref, id) async {
      final local = await ref.read(observationsDaoProvider).byId(id);
      if (local != null) return _fromRow(local);
      final db = ref.read(appDatabaseProvider);
      final cached = await (db.select(
        db.publicObservationsCache,
      )..where((c) => c.id.equals(id))).getSingleOrNull();
      if (cached != null) {
        return _fromJson(jsonDecode(cached.json) as Map<String, dynamic>);
      }
      final json = await ref
          .read(apiClientProvider)
          .get(
            '/observations/$id',
            (d) => (d is String ? jsonDecode(d) : d) as Map<String, dynamic>,
          );
      return _fromJson(json);
    });

JoinTarget _fromRow(Observation o) => JoinTarget(
  lat: o.lat,
  lon: o.lon,
  species: o.species,
  joinable: !(o.sensitive && o.locationPrecision == 'blurred'),
  observedAt: o.observedAt,
);

JoinTarget _fromJson(Map<String, dynamic> json) => JoinTarget(
  lat: (json['lat'] as num).toDouble(),
  lon: (json['lon'] as num).toDouble(),
  species: json['species'] as String? ?? 'unknown',
  joinable:
      !((json['sensitive'] as bool? ?? false) &&
          json['location_precision'] == 'blurred'),
  observedAt: DateTime.parse(json['observed_at'] as String),
);

Uri externalNavigationUri(double lat, double lon, TargetPlatform platform) {
  final point = '${lat.toStringAsFixed(5)},${lon.toStringAsFixed(5)}';
  return switch (platform) {
    TargetPlatform.android => Uri.parse('geo:$point?q=$point'),
    TargetPlatform.iOS => Uri.parse('https://maps.apple.com/?daddr=$point'),
    _ => Uri.parse(
      'https://www.openstreetmap.org/directions?engine=fossgis_osrm_foot&route=%3B$point',
    ),
  };
}

class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  GeoFix? _fix;
  bool _permissionDenied = false;
  StreamSubscription<GeoFix>? _sub;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final service = ref.read(locationServiceProvider);
    if (await service.ensurePermission() != LocationPermissionState.granted) {
      if (mounted) setState(() => _permissionDenied = true);
      return;
    }
    final first = await service.current();
    if (mounted && first != null) setState(() => _fix = first);
    _sub = service.watch().listen((fix) {
      if (mounted) setState(() => _fix = fix);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _openExternal(JoinTarget target) async {
    final uri = externalNavigationUri(
      target.lat,
      target.lon,
      defaultTargetPlatform,
    );
    await ref.read(externalNavigatorProvider).open(uri);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: QaId(
          MapKeys.joinExternalOpened,
          child: Text(t.map.join.external_opened),
        ),
      ),
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/map');
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(joinTargetProvider(widget.id));
    final sb = context.sb;
    final c = sb.colors;
    final data = target.value;
    final ready = data != null && data.joinable;
    return QaId(
      MapKeys.joinScreen,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
            child: Row(
              children: [
                SbPressable(
                  onTap: _back,
                  radius: 24,
                  semanticLabel: t.common.back,
                  excludeChildSemantics: true,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(Icons.arrow_back_rounded, color: c.ink),
                  ),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(t.map.join.title, style: sb.text.title),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: target.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: SbSkeleton(kind: SbSkeletonKind.card),
              ),
              error: (_, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: SbErrorState(
                  title: t.common.error_generic,
                  retryLabel: t.common.retry,
                  onRetry: () => ref.invalidate(joinTargetProvider(widget.id)),
                ),
              ),
              data: (data) {
                if (data == null) {
                  return SbEmptyState(
                    icon: Icons.search_off_rounded,
                    title: t.map.join.not_found,
                  );
                }
                if (!data.joinable) {
                  return SbEmptyState(
                    icon: Icons.blur_on_rounded,
                    title: t.map.join.blurred,
                  );
                }
                return _Compass(
                  target: data,
                  fix: _fix,
                  permissionDenied: _permissionDenied,
                );
              },
            ),
          ),
          if (ready)
            SbStickyActionBar(
              primary: SbButton(
                qaKey: MapKeys.joinOpenExternal,
                label: t.map.join.open_external,
                expanded: true,
                leading: const Icon(Icons.directions_rounded),
                onPressed: () => _openExternal(data),
              ),
            ),
        ],
      ),
    );
  }
}

class _Compass extends StatelessWidget {
  const _Compass({
    required this.target,
    required this.fix,
    required this.permissionDenied,
  });

  final JoinTarget target;
  final GeoFix? fix;
  final bool permissionDenied;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final fix = this.fix;
    final distance = fix == null
        ? null
        : distanceMeters(fix.lat, fix.lon, target.lat, target.lon);
    final bearing = fix == null
        ? null
        : bearingDegrees(fix.lat, fix.lon, target.lat, target.lon);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(sb.margin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SbSpeciesBadge(species: target.species, size: 36),
            const SizedBox(height: 8),
            Text(
              speciesLabel(target.species),
              style: sb.text.titleSmall,
              textAlign: TextAlign.center,
            ),
            Text(
              SbFormat.longDate(target.observedAt.toLocal()),
              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: 24),
            if (distance == null || bearing == null)
              Text(
                permissionDenied ? t.map.join.no_position : t.map.join.locating,
                textAlign: TextAlign.center,
                style: sb.text.body.copyWith(color: c.inkMuted),
              )
            else ...[
              QaId(
                MapKeys.joinBearing,
                child: Semantics(
                  label: t.map.join.arrow_hint,
                  child: Transform.rotate(
                    angle: bearing * math.pi / 180,
                    child: Icon(
                      Icons.navigation_rounded,
                      size: 160,
                      color: c.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              QaId(
                MapKeys.joinDistance,
                child: Text(
                  SbFormat.distance(distance),
                  style: sb.text.display,
                ),
              ),
              const SizedBox(height: 4),
              Text(SbFormat.bearing(bearing), style: sb.text.title),
            ],
          ],
        ),
      ),
    );
  }
}
