import 'dart:async';

import 'package:geolocator/geolocator.dart';

enum LocationPermissionState { granted, denied, deniedForever, serviceDisabled }

class GeoFix {
  const GeoFix({required this.lat, required this.lon, this.accuracyM});

  final double lat;
  final double lon;
  final double? accuracyM;
}

abstract class LocationService {
  Future<LocationPermissionState> ensurePermission();
  Future<GeoFix?> current();
  Stream<GeoFix> watch();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationPermissionState> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationPermissionState.serviceDisabled;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse =>
        LocationPermissionState.granted,
      LocationPermission.deniedForever => LocationPermissionState.deniedForever,
      _ => LocationPermissionState.denied,
    };
  }

  @override
  Future<GeoFix?> current() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return GeoFix(
        lat: position.latitude,
        lon: position.longitude,
        accuracyM: position.accuracy,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<GeoFix> watch() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).map(
      (p) => GeoFix(lat: p.latitude, lon: p.longitude, accuracyM: p.accuracy),
    );
  }
}

class FakeLocationService implements LocationService {
  FakeLocationService({
    this.permission = LocationPermissionState.granted,
    this.position = const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8),
  });

  LocationPermissionState permission;
  GeoFix? position;
  final _controller = StreamController<GeoFix>.broadcast();

  void setPosition(GeoFix? fix) {
    position = fix;
    if (fix != null) _controller.add(fix);
  }

  void setPermission(LocationPermissionState state) => permission = state;

  @override
  Future<LocationPermissionState> ensurePermission() async => permission;

  @override
  Future<GeoFix?> current() async {
    if (permission != LocationPermissionState.granted) return null;
    return position;
  }

  @override
  Stream<GeoFix> watch() async* {
    if (permission != LocationPermissionState.granted) return;
    final first = position;
    if (first != null) yield first;
    yield* _controller.stream;
  }
}
