import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/db/database.dart';
import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/sync_status_chip.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'geo.dart' show bearingDegrees, distanceMeters;
import 'map_keys.dart';

class JoinTarget {
  const JoinTarget({
    required this.lat,
    required this.lon,
    required this.species,
    this.observedAt,
    this.seasonYear,
    this.nest = false,
  });

  final double lat;
  final double lon;
  final String species;
  final DateTime? observedAt;
  final int? seasonYear;
  final bool nest;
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
    }, retry: (_, _) => null);

final joinNestTargetProvider = FutureProvider.autoDispose
    .family<JoinTarget?, String>((ref, id) async {
      final local = await ref.read(nestsDaoProvider).nestById(id);
      if (local != null) {
        return JoinTarget(
          lat: local.lat,
          lon: local.lon,
          species: local.species,
          seasonYear: local.seasonYear,
          nest: true,
        );
      }
      final db = ref.read(appDatabaseProvider);
      final cached = await (db.select(
        db.publicNestsCache,
      )..where((c) => c.id.equals(id))).getSingleOrNull();
      if (cached != null) {
        return _nestFromJson(jsonDecode(cached.json) as Map<String, dynamic>);
      }
      final json = await ref
          .read(apiClientProvider)
          .get(
            '/nests/$id',
            (d) => (d is String ? jsonDecode(d) : d) as Map<String, dynamic>,
          );
      return _nestFromJson(json);
    }, retry: (_, _) => null);

JoinTarget _nestFromJson(Map<String, dynamic> json) => JoinTarget(
  lat: (json['lat'] as num).toDouble(),
  lon: (json['lon'] as num).toDouble(),
  species: json['species'] as String? ?? 'unknown',
  seasonYear: (json['season_year'] as num?)?.toInt(),
  nest: true,
);

JoinTarget _fromRow(Observation o) => JoinTarget(
  lat: o.lat,
  lon: o.lon,
  species: o.species,
  observedAt: o.observedAt,
);

JoinTarget _fromJson(Map<String, dynamic> json) => JoinTarget(
  lat: (json['lat'] as num).toDouble(),
  lon: (json['lon'] as num).toDouble(),
  species: json['species'] as String? ?? 'unknown',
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
  const JoinScreen({super.key, required this.id, this.nest = false});

  final String id;
  final bool nest;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  GeoFix? _fix;
  bool _permissionDenied = false;
  bool _locating = true;
  StreamSubscription<GeoFix>? _sub;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    await _sub?.cancel();
    _sub = null;
    if (mounted) {
      setState(() {
        _permissionDenied = false;
        _locating = true;
      });
    }
    final service = ref.read(locationServiceProvider);
    if (await service.ensurePermission() != LocationPermissionState.granted) {
      if (mounted) {
        setState(() {
          _permissionDenied = true;
          _locating = false;
        });
      }
      return;
    }
    final first = await service.current();
    if (!mounted) return;
    setState(() {
      if (first != null) _fix = first;
      _locating = first == null;
    });
    _sub = service.watch().listen((fix) {
      if (mounted) {
        setState(() {
          _fix = fix;
          _locating = false;
        });
      }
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
    final provider = widget.nest
        ? joinNestTargetProvider(widget.id)
        : joinTargetProvider(widget.id);
    final target = ref.watch(provider);
    final data = target.value;
    final ready = data != null;
    return QaId(
      MapKeys.joinScreen,
      child: Column(
        children: [
          SbAppBar(
            title: t.map.join.title,
            leading: SbLeading.back,
            leadingLabel: t.common.back,
            onLeading: _back,
            actions: const [SyncStatusChip(), SizedBox(width: 8)],
          ),
          Expanded(
            child: target.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: SbSkeleton(kind: SbSkeletonKind.card),
              ),
              error: (error, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: SbErrorState(
                  title: error is ApiException && error.isNetwork
                      ? t.common.error_network
                      : t.common.error_generic,
                  retryLabel: t.common.retry,
                  retryQaKey: MapKeys.joinRetry,
                  onRetry: () => ref.invalidate(provider),
                ),
              ),
              data: (data) {
                if (data == null) {
                  return SbEmptyState(
                    icon: Icons.search_off_rounded,
                    title: widget.nest
                        ? t.map.join.not_found_nest
                        : t.map.join.not_found,
                    actionLabel: t.map.join.back_to_map,
                    actionQaKey: MapKeys.joinBackToMap,
                    onAction: () => context.go('/map'),
                  );
                }
                return _Compass(
                  target: data,
                  fix: _fix,
                  permissionDenied: _permissionDenied,
                  locating: _locating,
                  onRetryPosition: _start,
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
    required this.locating,
    required this.onRetryPosition,
  });

  final JoinTarget target;
  final GeoFix? fix;
  final bool permissionDenied;
  final bool locating;
  final VoidCallback onRetryPosition;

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
              target.nest
                  ? '${t.map.popup.nest} · ${speciesLabel(target.species)}'
                  : speciesLabel(target.species),
              style: sb.text.titleSmall,
              textAlign: TextAlign.center,
            ),
            if (target.observedAt != null)
              Text(
                SbFormat.dateTime(target.observedAt!.toLocal()),
                style: sb.text.bodySmall.copyWith(color: c.inkMuted),
              )
            else if (target.seasonYear != null)
              Text(
                t.map.popup.season(year: target.seasonYear!),
                style: sb.text.bodySmall.copyWith(color: c.inkMuted),
              ),
            const SizedBox(height: 24),
            if (distance == null || bearing == null) ...[
              if (locating && !permissionDenied)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
              if (locating && !permissionDenied) const SizedBox(height: 12),
              Text(
                permissionDenied ? t.map.join.no_position : t.map.join.locating,
                textAlign: TextAlign.center,
                style: sb.text.body.copyWith(color: c.inkMuted),
              ),
              if (permissionDenied || !locating) ...[
                const SizedBox(height: 12),
                SbButton(
                  qaKey: MapKeys.joinRetryPosition,
                  label: t.map.join.retry_position,
                  kind: SbButtonKind.tonal,
                  leading: const Icon(Icons.refresh_rounded),
                  onPressed: onRetryPosition,
                ),
              ],
            ] else ...[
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
