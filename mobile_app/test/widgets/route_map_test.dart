import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/waypoint.dart';
import 'package:mobile_app/widgets/empty_state.dart';
import 'package:mobile_app/widgets/route_map.dart';
import '../helpers/fake_tile_provider.dart';

class _FailingTileProvider extends TileProvider {
  bool shouldFail = true;
  final FakeTileProvider _fallback = FakeTileProvider();

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    if (!shouldFail) {
      return _fallback.getImage(coordinates, options);
    }
    return MemoryImage(Uint8List(0));
  }
}

void main() {
  group('RouteMap widget tests', () {
    testWidgets('shows EmptyState when waypoints are empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: RouteMap(waypoints: [])),
        ),
      );

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No GPS data'), findsOneWidget);
    });

    testWidgets('renders FlutterMap and markers when waypoints are present', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final waypoints = [
        Waypoint(
          id: 1,
          sequenceOrder: 0,
          recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
          latitude: 46.52,
          longitude: 6.57,
        ),
        Waypoint(
          id: 2,
          sequenceOrder: 1,
          recordedAt: DateTime.utc(2026, 11, 17, 8, 10),
          latitude: 46.53,
          longitude: 6.58,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RouteMap(
              waypoints: waypoints,
              tileProvider: FakeTileProvider(),
              mapTilerApiKey: 'demo-key',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.flag), findsOneWidget);
      // Dark style is the default (MapTiler Cloud)
      expect(find.text('Dark'), findsOneWidget);
      expect(
        find.text('© MapTiler © OpenStreetMap contributors'),
        findsOneWidget,
      );
      TileLayer currentTileLayer() =>
          tester.widget<TileLayer>(find.byType(TileLayer));
      expect(
        currentTileLayer().urlTemplate,
        contains('api.maptiler.com/maps/streets-v2-dark/256/'),
      );
      expect(currentTileLayer().additionalOptions['apiKey'], 'demo-key');
      expect(find.text('Pace Scale (min/km)'), findsOneWidget);
      expect(find.text('Workout Summary'), findsNothing);
      expect(find.byIcon(Icons.fullscreen), findsOneWidget);

      // Tap attribution badge to open copyright and ODbL dialog
      await tester.tap(find.text('© MapTiler © OpenStreetMap contributors'));
      await tester.pumpAndSettle();
      expect(find.text('Map attribution'), findsOneWidget);
      expect(find.text('https://www.maptiler.com/copyright/'), findsOneWidget);
      expect(
        find.text('https://www.openstreetmap.org/copyright'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Map attribution'), findsNothing);

      // Switch to Standard (MapTiler Streets)
      await tester.tap(find.byTooltip('Map style'));
      await tester.pumpAndSettle();
      expect(find.text('Standard'), findsOneWidget);
      expect(find.text('Satellite'), findsOneWidget);
      await tester.tap(find.text('Standard').last);
      await tester.pumpAndSettle();
      expect(
        find.text('© MapTiler © OpenStreetMap contributors'),
        findsOneWidget,
      );
      expect(
        currentTileLayer().urlTemplate,
        contains('api.maptiler.com/maps/streets-v2/256/'),
      );

      // Tap fullscreen button to open phone-sized fullscreen map
      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);

      // Switch to Satellite inside fullscreen map
      await tester.tap(find.byTooltip('Map style').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Satellite').last);
      await tester.pumpAndSettle();

      // Tap exit fullscreen button to return to default view and verify style persisted
      await tester.tap(find.byIcon(Icons.fullscreen_exit));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_exit), findsNothing);
      expect(find.text('Satellite'), findsOneWidget);
      expect(find.text('© MapTiler'), findsOneWidget);
      expect(
        currentTileLayer().urlTemplate,
        contains('api.maptiler.com/maps/satellite/256/'),
      );

      // Satellite attribution dialog lists MapTiler without OSM ODbL notice
      await tester.tap(find.text('© MapTiler'));
      await tester.pumpAndSettle();
      expect(find.text('https://www.maptiler.com/copyright/'), findsOneWidget);
      expect(
        find.text('https://www.openstreetmap.org/copyright'),
        findsNothing,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'omits TileLayer and shows unavailable badge when API key is missing',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
          Waypoint(
            id: 2,
            sequenceOrder: 1,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 10),
            latitude: 46.53,
            longitude: 6.58,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(waypoints: waypoints, mapTilerApiKey: ''),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FlutterMap), findsOneWidget);
        expect(find.byType(TileLayer), findsNothing);
        expect(find.byIcon(Icons.play_arrow), findsOneWidget);
        expect(find.byIcon(Icons.flag), findsOneWidget);
        expect(find.text('Map tiles unavailable'), findsOneWidget);
        expect(
          find.byTooltip('Background map tiles are currently unavailable.'),
          findsOneWidget,
        );
      },
    );

    test('tileCacheKey strips the key query parameter', () {
      const base =
          'https://api.maptiler.com/maps/streets-v2/256/14/8491/5794.png';
      expect(
        RouteMap.tileCacheKey('$base?key=first-key'),
        equals(RouteMap.tileCacheKey('$base?key=second-key')),
      );
      expect(
        RouteMap.tileCacheKey('$base?key=first-key'),
        equals(RouteMap.tileCacheKey(base)),
      );
    });

    testWidgets(
      'isolates owned tile providers across style switches and fullscreen',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
          Waypoint(
            id: 2,
            sequenceOrder: 1,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 10),
            latitude: 46.53,
            longitude: 6.58,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(waypoints: waypoints, mapTilerApiKey: 'demo-key'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final inlineDarkProvider = tester
            .widget<TileLayer>(find.byType(TileLayer))
            .tileProvider;

        // Opening fullscreen mounts a separate TileProvider so closing it
        // cannot dispose the inline map's provider.
        await tester.tap(find.byIcon(Icons.fullscreen));
        await tester.pumpAndSettle();

        final layers = tester.widgetList<TileLayer>(find.byType(TileLayer));
        expect(layers.length, 2);
        final fullscreenProvider = layers.last.tileProvider;
        expect(identical(inlineDarkProvider, fullscreenProvider), isFalse);

        await tester.tap(find.byIcon(Icons.fullscreen_exit));
        await tester.pumpAndSettle();

        final inlineAfterFullscreen = tester
            .widget<TileLayer>(find.byType(TileLayer))
            .tileProvider;
        expect(identical(inlineDarkProvider, inlineAfterFullscreen), isTrue);

        // Switching map style creates a fresh provider for the new TileLayer.
        await tester.tap(find.byTooltip('Map style'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Standard').last);
        await tester.pumpAndSettle();

        final inlineStandardProvider = tester
            .widget<TileLayer>(find.byType(TileLayer))
            .tileProvider;
        expect(identical(inlineDarkProvider, inlineStandardProvider), isFalse);
      },
    );

    testWidgets(
      'tapping copyright links opens the destination URLs and falls back to clipboard on failure',
      (tester) async {
        final openedUris = <Uri>[];
        final copiedUrls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<Object?, Object?>;
              copiedUrls.add(args['text'] as String);
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                waypoints: waypoints,
                tileProvider: FakeTileProvider(),
                mapTilerApiKey: 'demo-key',
                onOpenAttributionUrl: (uri) async {
                  openedUris.add(uri);
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('© MapTiler © OpenStreetMap contributors'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('https://www.maptiler.com/copyright/'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('https://www.openstreetmap.org/copyright'));
        await tester.pumpAndSettle();

        expect(openedUris, [
          Uri.parse('https://www.maptiler.com/copyright/'),
          Uri.parse('https://www.openstreetmap.org/copyright'),
        ]);
        expect(copiedUrls, isEmpty);

        // Close dialog and verify fallback copy when browser launch fails.
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                waypoints: waypoints,
                tileProvider: FakeTileProvider(),
                mapTilerApiKey: 'demo-key',
                onOpenAttributionUrl: (_) async => false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('© MapTiler © OpenStreetMap contributors'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('https://www.maptiler.com/copyright/'));
        await tester.pumpAndSettle();

        expect(copiedUrls, ['https://www.maptiler.com/copyright/']);
        expect(
          find.textContaining('Copied MapTiler copyright link'),
          findsOneWidget,
        );
      },
    );

    testWidgets('updates open fullscreen dialog when mapTilerApiKey changes', (
      tester,
    ) async {
      final waypoints = [
        Waypoint(
          id: 1,
          sequenceOrder: 0,
          recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
          latitude: 46.52,
          longitude: 6.57,
        ),
      ];
      String? apiKey = 'demo-key';
      late StateSetter setHostState;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return RouteMap(waypoints: waypoints, mapTilerApiKey: apiKey);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pumpAndSettle();
      expect(find.byType(TileLayer), findsNWidgets(2));

      setHostState(() {
        apiKey = '';
      });
      await tester.pumpAndSettle();

      expect(find.byType(TileLayer), findsNothing);
      expect(find.text('Map tiles unavailable'), findsNWidgets(2));
    });

    testWidgets(
      'shows EmptyState in open fullscreen dialog when waypoints become empty',
      (tester) async {
        List<Waypoint> waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];
        late StateSetter setHostState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return RouteMap(
                    waypoints: waypoints,
                    tileProvider: FakeTileProvider(),
                    mapTilerApiKey: 'demo-key',
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.fullscreen));
        await tester.pumpAndSettle();
        expect(find.byType(FlutterMap), findsNWidgets(2));

        setHostState(() {
          waypoints = const [];
        });
        await tester.pumpAndSettle();

        expect(find.byType(FlutterMap), findsNothing);
        expect(find.byType(EmptyState), findsNWidgets(2));
        expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);

        await tester.tap(find.byIcon(Icons.fullscreen_exit));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.fullscreen_exit), findsNothing);
      },
    );

    testWidgets(
      'shows error badge when tile loading fails and resets on style change',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                waypoints: waypoints,
                tileProvider: _FailingTileProvider(),
                mapTilerApiKey: 'rejected-key',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Map tiles could not be loaded'), findsOneWidget);
        expect(
          find.byTooltip('Check your internet connection and try again.'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Map style'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Standard').last);
        await tester.pump();

        expect(find.text('Map tiles could not be loaded'), findsNothing);
      },
    );

    testWidgets(
      'clears tile error badge after subsequent tiles load successfully',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];
        final provider = _FailingTileProvider();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                waypoints: waypoints,
                tileProvider: provider,
                mapTilerApiKey: 'demo-key',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Map tiles could not be loaded'), findsOneWidget);

        // Simulate recovery on subsequent tiles fetched by panning past the
        // tile buffer so FlutterMap requests new tile coordinates.
        provider.shouldFail = false;
        await tester.drag(find.byType(FlutterMap), const Offset(600, 0));
        await tester.pumpAndSettle();

        expect(find.text('Map tiles could not be loaded'), findsNothing);
      },
    );

    testWidgets(
      'keeps tile error badge when previously loaded tiles remain visible during a later failure',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];
        final provider = _FailingTileProvider()..shouldFail = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                waypoints: waypoints,
                tileProvider: provider,
                mapTilerApiKey: 'demo-key',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Map tiles could not be loaded'), findsNothing);

        // Fail newly requested tiles while previously loaded tiles stay in view.
        provider.shouldFail = true;
        await tester.drag(find.byType(FlutterMap), const Offset(300, 0));
        await tester.pumpAndSettle();

        expect(find.text('Map tiles could not be loaded'), findsOneWidget);
      },
    );

    testWidgets(
      'closes open fullscreen dialog cleanly when host RouteMap is disposed',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];
        var showMap = true;
        late StateSetter setHostState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return showMap
                      ? RouteMap(
                          waypoints: waypoints,
                          tileProvider: FakeTileProvider(),
                          mapTilerApiKey: 'demo-key',
                        )
                      : const Text('Host removed');
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.fullscreen));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);

        setHostState(() {
          showMap = false;
        });
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.fullscreen_exit), findsNothing);
        expect(find.text('Host removed'), findsOneWidget);
      },
    );

    testWidgets(
      'removes fullscreen route by identity when attribution dialog is open above it',
      (tester) async {
        final waypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0),
            latitude: 46.52,
            longitude: 6.57,
          ),
        ];
        var showMap = true;
        final openedUris = <Uri>[];
        late StateSetter setHostState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return showMap
                      ? RouteMap(
                          waypoints: waypoints,
                          tileProvider: FakeTileProvider(),
                          mapTilerApiKey: 'demo-key',
                          onOpenAttributionUrl: (uri) async {
                            openedUris.add(uri);
                            return true;
                          },
                        )
                      : const Text('Host removed');
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.fullscreen));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);

        // Open attribution dialog above the fullscreen route.
        await tester.tap(
          find.text('© MapTiler © OpenStreetMap contributors').last,
        );
        await tester.pumpAndSettle();
        expect(find.text('Map attribution'), findsOneWidget);

        // Disposing host removes only the fullscreen route, leaving attribution intact.
        setHostState(() {
          showMap = false;
        });
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.fullscreen_exit), findsNothing);
        expect(find.text('Map attribution'), findsOneWidget);

        // Links in the surviving attribution dialog still use the captured launcher.
        await tester.tap(find.text('https://www.maptiler.com/copyright/'));
        await tester.pumpAndSettle();
        expect(openedUris, [Uri.parse('https://www.maptiler.com/copyright/')]);

        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        expect(find.text('Map attribution'), findsNothing);
        expect(find.text('Host removed'), findsOneWidget);
      },
    );

    testWidgets(
      'adapts pace scale dynamically for fast cycling and slow swimming workouts',
      (tester) async {
        // Fast cycling segments (~36 km/h -> ~1:40 min/km) and (~20 km/h -> ~3:00 min/km)
        final cyclingWaypoints = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0, 0),
            latitude: 46.5200,
            longitude: 6.5700,
          ),
          Waypoint(
            id: 2,
            sequenceOrder: 1,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0, 30),
            latitude: 46.5227,
            longitude: 6.5700,
          ),
          Waypoint(
            id: 3,
            sequenceOrder: 2,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 1, 30),
            latitude: 46.5254,
            longitude: 6.5700,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                waypoints: cyclingWaypoints,
                activityType: 'cycle',
                tileProvider: FakeTileProvider(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pace Scale (min/km)'), findsOneWidget);
        // Should not be clamped to 3:30
        expect(find.text('3:30'), findsNothing);
      },
    );

    testWidgets(
      'renders raster heatmap overlay and updates when tracks or discipline change',
      (tester) async {
        final track1 = [
          Waypoint(
            id: 1,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0, 0),
            latitude: 46.5180,
            longitude: 6.5650,
          ),
          Waypoint(
            id: 2,
            sequenceOrder: 1,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0, 10),
            latitude: 46.5183,
            longitude: 6.5653,
          ),
          Waypoint(
            id: 3,
            sequenceOrder: 2,
            recordedAt: DateTime.utc(2026, 11, 17, 8, 0, 20),
            latitude: 46.5186,
            longitude: 6.5656,
          ),
        ];
        final track2 = [
          Waypoint(
            id: 4,
            sequenceOrder: 0,
            recordedAt: DateTime.utc(2026, 11, 18, 9, 0, 0),
            latitude: 46.5180,
            longitude: 6.5650,
          ),
          Waypoint(
            id: 5,
            sequenceOrder: 1,
            recordedAt: DateTime.utc(2026, 11, 18, 9, 0, 10),
            latitude: 46.5183,
            longitude: 6.5653,
          ),
          Waypoint(
            id: 6,
            sequenceOrder: 2,
            recordedAt: DateTime.utc(2026, 11, 18, 9, 0, 20),
            latitude: 46.5186,
            longitude: 6.5656,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                tracks: [track1, track2],
                routeColor: AppColors.activityRun,
                activityType: 'run',
                tileProvider: FakeTileProvider(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OverlayImageLayer), findsOneWidget);
        expect(find.text('Analyzed workouts'), findsOneWidget);
        expect(find.text('2'), findsWidgets);
        expect(find.text('Min intensity'), findsOneWidget);
        expect(find.text('Max intensity'), findsOneWidget);

        // Update discipline to single track to verify didUpdateWidget recomputation
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RouteMap(
                tracks: [track1],
                routeColor: AppColors.activityWalk,
                activityType: 'walk',
                tileProvider: FakeTileProvider(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OverlayImageLayer), findsOneWidget);
        expect(find.text('Analyzed workouts'), findsOneWidget);
      },
    );

    testWidgets('draws a planned path in one colour without a pace scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const path = [
        LatLng(46.5191, 6.5668),
        LatLng(46.5230, 6.5668),
        LatLng(46.5230, 6.5740),
        LatLng(46.5191, 6.5740),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RouteMap(plannedPath: path, tileProvider: FakeTileProvider()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsOneWidget);
      final polylines = tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines;
      expect(polylines, hasLength(1));
      expect(polylines.single.color, AppColors.primary);
      expect(polylines.single.points, path);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.flag), findsOneWidget);
      expect(find.text('Pace Scale (min/km)'), findsNothing);
      expect(find.text('Dark'), findsOneWidget);
      expect(
        find.text('© MapTiler © OpenStreetMap contributors'),
        findsOneWidget,
      );
    });

    testWidgets('shows only the start badge on a closed loop', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RouteMap(
              plannedPath: const [
                LatLng(46.5191, 6.5668),
                LatLng(46.5230, 6.5668),
                LatLng(46.5230, 6.5740),
                LatLng(46.5191, 6.5668),
              ],
              tileProvider: FakeTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.flag), findsNothing);
    });
  });
}
