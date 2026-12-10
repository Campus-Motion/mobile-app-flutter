import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:geolocator/geolocator.dart';

import '../models/waypoint.dart';

/// Device position for recording a workout route. Screens never call the
/// location plugin directly, so tests can pass a fake.
class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  /// Minimum movement in metres between two recorded points.
  static const int distanceFilterM = 5;

  /// Fixes less precise than this are dropped, so a coarse first fix does not
  /// add a jump to the distance.
  static const double maxAccuracyM = 30;

  /// Returns true when the app may read the position while it is in use.
  /// Asks the user only if they have not answered yet. Any failure, such as a
  /// platform without location support, counts as a denial.
  Future<bool> requestPermission() => _checkPermission(ask: true);

  /// Returns true when location services are on and the app already has the
  /// permission, without ever asking the user.
  Future<bool> hasPermission() => _checkPermission(ask: false);

  Future<bool> _checkPermission({required bool ask}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var permission = await Geolocator.checkPermission();
      // Browsers without the Permissions API report unableToDetermine, but
      // can still show their own prompt.
      if (ask &&
          (permission == LocationPermission.denied ||
              permission == LocationPermission.unableToDetermine)) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (e) {
      debugPrint('[LocationService] Permission check failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Accurate position fixes as unnumbered waypoints; the caller sets
  /// `sequenceOrder`. Transient fix errors (such as a temporary signal loss)
  /// are ignored so tracking continues; the stream reports an error only when
  /// permission is revoked, missing, or location services are turned off.
  Stream<Waypoint> positionStream() {
    final positions = Geolocator.getPositionStream(
      locationSettings: _settings(),
    );
    return positions
        .handleError((Object e) {
          debugPrint(
            '[LocationService] Transient position error: ${e.runtimeType}',
          );
        }, test: (e) => !_isFatalStreamError(e))
        .where((p) => p.accuracy >= 0 && p.accuracy <= maxAccuracyM)
        .map(
          (p) => Waypoint(
            id: 0,
            sequenceOrder: 0,
            recordedAt: p.timestamp,
            latitude: p.latitude,
            longitude: p.longitude,
            // Platforms without an altitude report 0 with no accuracy.
            altitudeM: p.altitudeAccuracy > 0 && p.altitude.isFinite
                ? p.altitude
                : null,
          ),
        );
  }

  static bool _isFatalStreamError(Object error) =>
      error is PermissionDeniedException ||
      error is LocationServiceDisabledException ||
      error is PermissionDefinitionsNotFoundException;

  LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // Android's own LocationManager instead of Google Play Services.
      return AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: distanceFilterM,
        forceLocationManager: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: distanceFilterM,
    );
  }
}
