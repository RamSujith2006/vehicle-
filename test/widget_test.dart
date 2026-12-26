import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehicle/main.dart';
import 'package:vehicle/models/traffic_models.dart';
import 'package:vehicle/screens/connections_screen.dart';
import 'package:vehicle/screens/notifications_screen.dart';
import 'package:vehicle/screens/profile_screen.dart';
import 'package:vehicle/services/clustering_service.dart';
import 'package:vehicle/services/gps_dataset_service.dart';
import 'package:vehicle/state/vanet_controller.dart';

void main() {
  test('DBSCAN ClusteringService detects slow congestion clusters and ignores fast noise', () {
    final service = ClusteringService();
    final now = DateTime.now();

    final points = <GpsTrajectoryPoint>[
      // Tight slow-moving cluster (6 vehicles around ~13.0827, 80.2707)
      for (var i = 0; i < 6; i++)
        GpsTrajectoryPoint(
          id: 'slow_$i',
          vehicleId: 'VEH-S$i',
          latitude: 13.08270 + (i * 0.00010),
          longitude: 80.27070 + ((i % 3) * 0.00010),
          speedKmh: 6.5 + (i * 0.4),
          timestamp: now.subtract(Duration(minutes: 10 - i)),
          source: TrajectorySource.publicDataset,
          roadName: 'Anna Salai Junction',
        ),
      // Fast free-flow scattered points far away
      GpsTrajectoryPoint(
        id: 'fast_1',
        vehicleId: 'VEH-F1',
        latitude: 13.0950,
        longitude: 80.2850,
        speedKmh: 48.0,
        timestamp: now.subtract(const Duration(minutes: 5)),
        source: TrajectorySource.publicDataset,
        roadName: 'Outer Ring',
      ),
      GpsTrajectoryPoint(
        id: 'fast_2',
        vehicleId: 'VEH-F2',
        latitude: 13.0980,
        longitude: 80.2890,
        speedKmh: 52.0,
        timestamp: now.subtract(const Duration(minutes: 4)),
        source: TrajectorySource.publicDataset,
        roadName: 'Outer Ring',
      ),
    ];

    final result = service.analyze(
      points: points,
      epsilonMeters: 120,
      minPoints: 4,
      slowSpeedThresholdKmh: 25,
    );

    expect(result.zones.length, 1);
    final zone = result.zones.first;
    expect(zone.vehicleCount, 6);
    expect(zone.roadName, 'Anna Salai Junction');
    expect(zone.avgSpeedKmh, lessThan(10));
    expect(zone.severity, TrafficSeverity.severe);
    expect(zone.densityPerKm2, greaterThan(0));
    expect(result.summary.uniqueVehicles, 8);
  });

  test('GpsDatasetService parses custom CSV and JSON trajectory data', () {
    final service = GpsDatasetService();

    final csvRes = service.parseCustomData(GpsDatasetService.sampleCsvTemplate);
    expect(csvRes.success, isTrue);
    expect(csvRes.points.length, 7);
    expect(csvRes.skippedRows, 0);

    final jsonRes = service.parseCustomData('''
      [
        {"vehicle_id":"J1","lat":13.081,"lng":80.271,"speed_kmh":9.2,"road_name":"Mount Rd"},
        {"vehicle_id":"J2","lat":999,"lng":80.271,"speed_kmh":12}
      ]
    ''');
    expect(jsonRes.success, isTrue);
    expect(jsonRes.points.length, 1);
    expect(jsonRes.skippedRows, 1);

    final exportedCsv = service.toCsv(csvRes.points);
    expect(exportedCsv, contains('vehicle_id,latitude,longitude,speed_kmh'));
    expect(exportedCsv, contains('VEH-101'));
  });

  test('Controller replay mode slices GPS trajectory points over time', () {
    final controller = VanetController(
      skipFirebaseInit: true,
      autoLoadDefaultDataset: true,
    );

    final totalPts = controller.allTrajectoryPoints.length;
    expect(totalPts, greaterThan(50));
    expect(controller.congestionZones, isNotEmpty);

    controller.setReplayProgress(0.30);
    expect(controller.isReplayMode, isTrue);
    expect(controller.activeTrajectoryPoints.length, lessThan(totalPts));

    controller.toggleReplayMode();
    expect(controller.isReplayMode, isFalse);
    expect(controller.activeTrajectoryPoints.length, totalPts);
    controller.dispose();
  });

  testWidgets(
    'TrafficSense GPS end-to-end flow: Login, Map, Analyze/Datasets/Peers, Alerts, Settings',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const VanetApp(skipFirebaseInit: true),
      );
      await tester.pump();

      // 1. Login screen shows TrafficSense GPS branding & consent message
      expect(find.text('TrafficSense GPS'), findsOneWidget);
      expect(find.text('No CCTV Needed'), findsOneWidget);
      expect(find.text('DBSCAN Clustering'), findsOneWidget);
      expect(find.text('Explore Public GPS Datasets (Demo)'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Gmail'),
        'driver.a@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'secret123',
      );
      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Sign In'),
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
      await tester.pumpAndSettle();

      // 2. Map tab shows TrafficSense GPS legend & ready state
      expect(find.text('TrafficSense GPS'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Heavy'), findsOneWidget);
      expect(find.text('Severe'), findsOneWidget);
      expect(find.text('Ready for GPS Traffic Analysis'), findsOneWidget);

      // 3. Navigate to Analyze tab -> switch through Datasets & Peer GPS
      await tester.tap(find.text('Analyze'));
      await tester.pumpAndSettle();
      expect(find.text('Traffic Analysis & Data'), findsOneWidget);
      expect(find.text('Avg Vehicle Speed'), findsOneWidget);
      expect(find.text('Traffic Density'), findsOneWidget);

      // Load a public GPS dataset from Datasets sub-tab
      await tester.tap(find.text('Datasets'));
      await tester.pumpAndSettle();
      expect(find.text('Public GPS Trajectory Datasets'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Load & Analyze').first,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Load & Analyze').first);
      await tester.pumpAndSettle();

      // Returned automatically to AI Analytics showing detected clusters
      expect(find.text('DBSCAN Clustering Controls'), findsOneWidget);

      // Switch to Peer GPS sub-tab and invite a peer
      await tester.tap(find.text('Peer GPS'));
      await tester.pumpAndSettle();
      expect(find.text('Your Gmail: driver.a@gmail.com'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Peer Gmail'),
        'friend@gmail.com',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Name (optional)'),
        'Priya Car',
      );
      await tester.tap(find.text('Send Invitation'));
      await tester.pumpAndSettle();
      expect(find.text('Priya Car'), findsOneWidget);

      // 4. Alerts tab shows auto-generated congestion alerts from loaded dataset
      await tester.tap(find.text('Alerts'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('AI Zones'), findsOneWidget);

      // 5. Settings tab shows consent controls, camera-free card, Download App & Log Out
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings & Profile'), findsOneWidget);
      expect(find.text('GPS Trajectory Data Consent'), findsOneWidget);
      expect(find.text('Auto Congestion Alerts'), findsOneWidget);

      final cameraFreeTitle = find.text('Camera-Free Traffic Analysis');
      await tester.scrollUntilVisible(
        cameraFreeTitle,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(cameraFreeTitle, findsOneWidget);

      final logoutButton = find.widgetWithText(OutlinedButton, 'Log Out');
      await tester.scrollUntilVisible(
        logoutButton,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(logoutButton);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Log Out'));
      await tester.pumpAndSettle();
      expect(find.text('TrafficSense GPS'), findsOneWidget);
    },
  );

  testWidgets(
    'Ask All button on ConnectionsScreen broadcasts traffic question to every connected peer',
    (WidgetTester tester) async {
      final controller = VanetController(skipFirebaseInit: true);
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectionsScreen(
            controller: controller,
            onOpenMap: () {},
            onOpenAlerts: () {},
          ),
        ),
      );
      await controller.invitePeerByEmail(email: 'ram@gmail.com', name: 'Ram');
      await controller.invitePeerByEmail(email: 'sam@gmail.com', name: 'Sam');
      for (final conn in List.of(controller.connections)) {
        await controller.acceptConnection(conn.id);
      }
      await tester.pumpAndSettle();

      expect(find.text('Ask All (2)'), findsOneWidget);
      await tester.tap(find.text('Ask All (2)'));
      await tester.pumpAndSettle();

      expect(controller.outgoingTrafficRequests.length, 2);
      expect(
        find.text('Asked all 2 connected vehicle(s): "Traffic or not?"'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Settings Download App button opens phone and desktop download options',
    (WidgetTester tester) async {
      final controller = VanetController(skipFirebaseInit: true);
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      final downloadButton = find.widgetWithText(FilledButton, 'Download App');
      await tester.scrollUntilVisible(
        downloadButton,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(downloadButton, findsOneWidget);

      await tester.tap(downloadButton);
      await tester.pumpAndSettle();

      expect(find.text('Download TrafficSense GPS'), findsOneWidget);
      expect(find.text('Phone (Android & iPhone)'), findsOneWidget);
      expect(find.text('Desktop (Windows / Mac / Linux)'), findsOneWidget);
    },
  );

  testWidgets(
    'NotificationsScreen supports deleting single alerts and clearing all alerts',
    (WidgetTester tester) async {
      final controller = VanetController(skipFirebaseInit: true);
      await controller.invitePeerByEmail(email: 'ram@gmail.com', name: 'Ram');
      await controller.invitePeerByEmail(email: 'sam@gmail.com', name: 'Sam');
      for (final conn in List.of(controller.connections)) {
        await controller.acceptConnection(conn.id);
      }
      await controller.sendTrafficRequestToAllPeers();
      controller.applyTrafficAnswerForTest(
        0,
        hasTraffic: true,
        roadName: 'Court Road',
      );
      controller.applyTrafficAnswerForTest(
        1,
        hasTraffic: true,
        roadName: 'Main Street',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            controller: controller,
            onSelectTab: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.alerts.length, 2);
      expect(find.text('Traffic Alert Confirmed'), findsNWidgets(2));
      expect(find.text('Clear all'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete alert').first);
      await tester.pumpAndSettle();

      expect(controller.alerts.length, 1);
      expect(find.text('Traffic Alert Confirmed'), findsOneWidget);
      expect(find.text('Alert deleted'), findsOneWidget);

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Clear All'));
      await tester.pumpAndSettle();

      expect(controller.alerts, isEmpty);
      expect(find.text('No congestion alerts yet'), findsOneWidget);
    },
  );
}
