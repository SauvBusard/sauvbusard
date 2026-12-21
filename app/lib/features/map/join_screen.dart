import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/db/database.dart';
import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';
import 'geo.dart';
import 'map_keys.dart';

class JoinTarget {
  const JoinTarget({
    required this.lat,
    required this.lon,
    required this.species,
    required this.joinable,
  });

  final double lat;
  final double lon;
  final String species;
  final bool joinable;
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
);

JoinTarget _fromJson(Map<String, dynamic> json) => JoinTarget(
  lat: (json['lat'] as num).toDouble(),
  lon: (json['lon'] as num).toDouble(),
  species: json['species'] as String? ?? 'unknown',
  joinable:
      !((json['sensitive'] as bool? ?? false) &&
          json['location_precision'] == 'blurred'),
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

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(joinTargetProvider(widget.id));
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.map.join.title)),
      body: QaId(
        MapKeys.joinScreen,
        child: target.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(child: Text(t.common.error_generic)),
          data: (data) {
            if (data == null) {
              return Center(child: Text(t.map.join.not_found));
            }
            if (!data.joinable) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(t.map.join.blurred, textAlign: TextAlign.center),
                ),
              );
            }
            final fix = _fix;
            final distance = fix == null
                ? null
                : distanceMeters(fix.lat, fix.lon, data.lat, data.lon);
            final bearing = fix == null
                ? null
                : bearingDegrees(fix.lat, fix.lon, data.lat, data.lon);
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  speciesLabel(data.species),
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (distance == null || bearing == null)
                  Center(
                    child: Text(
                      _permissionDenied
                          ? t.map.join.no_position
                          : t.map.join.locating,
                      textAlign: TextAlign.center,
                    ),
                  )
                else ...[
                  QaId(
                    MapKeys.joinBearing,
                    child: Semantics(
                      label: t.map.join.arrow_hint,
                      child: Transform.rotate(
                        angle: bearing * math.pi / 180,
                        child: Icon(
                          Icons.navigation,
                          size: 120,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Text(
                      t.map.join.bearing(
                        degrees: bearing.round().toString(),
                        direction: _directionLabel(directionCode(bearing)),
                      ),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: QaId(
                      MapKeys.joinDistance,
                      child: Text(
                        t.map.join.distance(value: formatDistance(distance)),
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                QaId(
                  MapKeys.joinOpenExternal,
                  child: FilledButton.icon(
                    onPressed: () => _openExternal(data),
                    icon: const Icon(Icons.directions),
                    label: Text(t.map.join.open_external),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

String _directionLabel(String code) => switch (code) {
  'n' => t.map.direction.n,
  'ne' => t.map.direction.ne,
  'e' => t.map.direction.e,
  'se' => t.map.direction.se,
  's' => t.map.direction.s,
  'sw' => t.map.direction.sw,
  'w' => t.map.direction.w,
  _ => t.map.direction.nw,
};
