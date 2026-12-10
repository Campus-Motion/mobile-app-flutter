import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/services/location_service.dart';

class _FakeGeolocatorPlatform extends GeolocatorPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  Object? checkError;
  int requestCalls = 0;
  final StreamController<Position> controller =
      StreamController<Position>.broadcast();

  @override
  Future<bool> isLocationServiceEnabled() async {
    if (checkError != null) throw checkError!;
    return serviceEnabled;
  }

  @override
  Future<LocationPermission> checkPermission() async {
    if (checkError != null) throw checkError!;
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    requestCalls++;
    return requestedPermission;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      controller.stream;
}

Position _position({
  double latitude = 46.519,
  double longitude = 6.566,
  double accuracy = 10,
  double altitude = 400,
  double altitudeAccuracy = 5,
}) => Position(
  longitude: longitude,
  latitude: latitude,
  timestamp: DateTime.utc(2026, 12, 7, 10),
  accuracy: accuracy,
  altitude: altitude,
  altitudeAccuracy: altitudeAccuracy,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  late GeolocatorPlatform originalPlatform;
  late _FakeGeolocatorPlatform fakePlatform;
  final service = LocationService();

  setUp(() {
    originalPlatform = GeolocatorPlatform.instance;
    fakePlatform = _FakeGeolocatorPlatform();
    GeolocatorPlatform.instance = fakePlatform;
  });

  tearDown(() async {
    GeolocatorPlatform.instance = originalPlatform;
    await fakePlatform.controller.close();
  });

  group('LocationService permissions', () {
    test('hasPermission checks without asking the user', () async {
      fakePlatform.permission = LocationPermission.denied;

      expect(await service.hasPermission(), isFalse);
      expect(fakePlatform.requestCalls, 0);

      fakePlatform.permission = LocationPermission.whileInUse;
      expect(await service.hasPermission(), isTrue);
      expect(fakePlatform.requestCalls, 0);

      fakePlatform.permission = LocationPermission.always;
      expect(await service.hasPermission(), isTrue);
      expect(fakePlatform.requestCalls, 0);
    });

    test('returns false when location services are disabled', () async {
      fakePlatform.serviceEnabled = false;
      fakePlatform.permission = LocationPermission.whileInUse;

      expect(await service.hasPermission(), isFalse);
      expect(await service.requestPermission(), isFalse);
      expect(fakePlatform.requestCalls, 0);
    });

    test('requestPermission asks only when permission is denied', () async {
      fakePlatform.permission = LocationPermission.denied;
      fakePlatform.requestedPermission = LocationPermission.whileInUse;

      expect(await service.requestPermission(), isTrue);
      expect(fakePlatform.requestCalls, 1);

      fakePlatform.permission = LocationPermission.deniedForever;
      expect(await service.requestPermission(), isFalse);
      expect(fakePlatform.requestCalls, 1);
    });

    test('requestPermission asks when the browser cannot tell', () async {
      fakePlatform.permission = LocationPermission.unableToDetermine;
      fakePlatform.requestedPermission = LocationPermission.whileInUse;

      expect(await service.hasPermission(), isFalse);
      expect(fakePlatform.requestCalls, 0);
      expect(await service.requestPermission(), isTrue);
      expect(fakePlatform.requestCalls, 1);
    });

    test('returns false when permission check throws', () async {
      fakePlatform.checkError = const PermissionDefinitionsNotFoundException(
        'Missing manifest permission',
      );

      expect(await service.hasPermission(), isFalse);
      expect(await service.requestPermission(), isFalse);
    });
  });

  group('LocationService.positionStream', () {
    test('filters invalid and coarse horizontal accuracy', () async {
      final emitted = <Waypoint>[];
      final sub = service.positionStream().listen(emitted.add);

      fakePlatform.controller.add(_position(latitude: 46.511, accuracy: -1));
      fakePlatform.controller.add(
        _position(latitude: 46.512, accuracy: double.nan),
      );
      fakePlatform.controller.add(
        _position(latitude: 46.513, accuracy: double.infinity),
      );
      fakePlatform.controller.add(_position(latitude: 46.514, accuracy: 30.1));
      fakePlatform.controller.add(_position(latitude: 46.515, accuracy: 0));
      fakePlatform.controller.add(_position(latitude: 46.516, accuracy: 30));
      await Future<void>.delayed(Duration.zero);

      expect(emitted.map((w) => w.latitude), [46.515, 46.516]);
      await sub.cancel();
    });

    test('drops missing or non-finite altitude values', () async {
      final emitted = <Waypoint>[];
      final sub = service.positionStream().listen(emitted.add);

      fakePlatform.controller.add(
        _position(altitude: 412.5, altitudeAccuracy: 5),
      );
      fakePlatform.controller.add(
        _position(altitude: 412.5, altitudeAccuracy: 0),
      );
      fakePlatform.controller.add(
        _position(altitude: 412.5, altitudeAccuracy: -1),
      );
      fakePlatform.controller.add(
        _position(altitude: double.nan, altitudeAccuracy: 5),
      );
      fakePlatform.controller.add(
        _position(altitude: double.infinity, altitudeAccuracy: 5),
      );
      fakePlatform.controller.add(
        _position(altitude: double.negativeInfinity, altitudeAccuracy: 5),
      );
      await Future<void>.delayed(Duration.zero);

      expect(emitted.map((w) => w.altitudeM), [
        412.5,
        null,
        null,
        null,
        null,
        null,
      ]);
      await sub.cancel();
    });

    test(
      'ignores transient stream errors and keeps emitting later fixes',
      () async {
        final emitted = <Waypoint>[];
        final errors = <Object>[];
        final sub = service.positionStream().listen(
          emitted.add,
          onError: errors.add,
        );

        fakePlatform.controller.add(_position(latitude: 46.519));
        fakePlatform.controller.addError(
          const PositionUpdateException('Position unavailable'),
        );
        fakePlatform.controller.addError(TimeoutException('Timed out'));
        fakePlatform.controller.add(_position(latitude: 46.520));
        await Future<void>.delayed(Duration.zero);

        expect(errors, isEmpty);
        expect(emitted.map((w) => w.latitude), [46.519, 46.520]);
        await sub.cancel();
      },
    );

    test('forwards permission and disabled-service errors', () async {
      final errors = <Object>[];
      final sub = service.positionStream().listen((_) {}, onError: errors.add);

      fakePlatform.controller.addError(
        const PermissionDeniedException('Revoked'),
      );
      fakePlatform.controller.addError(
        const LocationServiceDisabledException(),
      );
      fakePlatform.controller.addError(
        const PermissionDefinitionsNotFoundException('Missing'),
      );
      await Future<void>.delayed(Duration.zero);

      expect(errors, [
        isA<PermissionDeniedException>(),
        isA<LocationServiceDisabledException>(),
        isA<PermissionDefinitionsNotFoundException>(),
      ]);
      await sub.cancel();
    });
  });
}
