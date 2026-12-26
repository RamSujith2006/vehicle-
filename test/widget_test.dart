import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehicle/main.dart';
import 'package:vehicle/models/vanet_data.dart';
import 'package:vehicle/screens/connections_screen.dart';
import 'package:vehicle/screens/notifications_screen.dart';
import 'package:vehicle/screens/profile_screen.dart';
import 'package:vehicle/services/vanet_security_pipeline_service.dart';
import 'package:vehicle/state/vanet_controller.dart';

void main() {
  test('SHA-256 and HSOA pipeline routes Low vs High threat accurately', () {
    // Known FIPS 180-4 SHA-256 vector for "abc"
    expect(
      VanetSecurityPipelineService.sha256Hex('abc'),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );

    final service = VanetSecurityPipelineService();
    final telemetry = VehicleTelemetryRecord(
      vehicleId: 'VEH001',
      speedKmh: 65,
      accelerationMs2: 2.5,
      brakeActivated: false,
      trafficInfo: 'Clear road',
      emergencyMessage: 'None',
      timestamp: DateTime.now(),
      latitude: 13.0827,
      longitude: 80.2707,
      roadName: 'Anna Salai',
    );

    final lowRes = service.executePipeline(
      telemetry: telemetry,
      totalPackets: 20,
      successfulMessages: 20,
      failedMessages: 0,
      anomalousPackets: 0,
      emergencyActive: false,
    );
    expect(lowRes.isHighThreat, isFalse);
    expect(lowRes.threatLevel, ThreatLevel.low);
    expect(lowRes.authAlgorithmLabel, 'ASCON-AEAD 128');
    expect(lowRes.selectedSessionKey.length, 32);

    final highRes = service.executePipeline(
      telemetry: telemetry,
      totalPackets: 20,
      successfulMessages: 12,
      failedMessages: 6,
      anomalousPackets: 4,
      emergencyActive: true,
    );
    expect(highRes.isHighThreat, isTrue);
    expect(highRes.threatLevel, ThreatLevel.high);
    expect(highRes.authAlgorithmLabel, 'Hybrid FrodoKEM-AEGIS-256X');
    expect(highRes.serverVerified, isTrue);
    expect(highRes.keyRetrieved, isTrue);
    expect(highRes.decryptionSuccess, isTrue);
    expect(highRes.messageDelivered, isTrue);
  });

  test('Controller tracks background lifecycle state cleanly', () {
    final controller = VanetController(skipFirebaseInit: true);
    expect(controller.backgroundMonitoringEnabled, isTrue);
    expect(controller.isAppInBackground, isFalse);

    controller.onAppLifecycleChanged(AppLifecycleState.paused);
    expect(controller.isAppInBackground, isTrue);

    controller.onAppLifecycleChanged(AppLifecycleState.resumed);
    expect(controller.isAppInBackground, isFalse);

    controller.toggleBackgroundMonitoring();
    expect(controller.backgroundMonitoringEnabled, isFalse);
    controller.dispose();
  });

  testWidgets(
    'VANET LiveTrack real-road flow: Login, Map, Pipeline/Roads/Peers, Alerts, Settings',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const VanetApp(skipFirebaseInit: true),
      );
      await tester.pump();

      // 1. Login screen shows real-road, background, and SHA-256 + HSOA highlights
      expect(find.text('VANET LiveTrack'), findsOneWidget);
      expect(find.text('Real OSM Roads'), findsOneWidget);
      expect(find.text('Background Active'), findsOneWidget);
      expect(find.text('SHA-256 + HSOA'), findsOneWidget);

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

      // 2. Map shows BG LIVE & active lightweight auth badge
      expect(find.text('BG LIVE'), findsOneWidget);
      expect(find.text('ASCON-AEAD 128'), findsOneWidget);

      // 3. Navigate to Roads tab -> verify full architecture pipeline stages
      await tester.tap(find.text('Roads'));
      await tester.pumpAndSettle();
      expect(find.text('Real Roads & Security'), findsOneWidget);
      expect(find.text('1. Data Collection (Live Vehicle Telemetry)'), findsOneWidget);
      expect(find.text('2. Trust Score Calculation'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('3. SHA-256 & HSOA Key Generation'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('3. SHA-256 & HSOA Key Generation'), findsOneWidget);

      // Test switching to High Threat -> Hybrid FrodoKEM-AEGIS-256X
      await tester.scrollUntilVisible(
        find.text('Test High Threat'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Test High Threat'));
      await tester.pumpAndSettle();
      expect(find.text('Hybrid FrodoKEM-AEGIS-256X'), findsOneWidget);

      // Switch to Real Roads sub-tab
      await tester.tap(find.text('Real Roads (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No real road segments loaded yet'), findsOneWidget);

      // Switch to Peers sub-tab and send an invitation
      await tester.tap(find.text('Peers'));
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

      // 4. Alerts tab starts empty
      await tester.tap(find.text('Alerts'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('No real-time alerts yet'), findsOneWidget);

      // 5. Settings tab shows background toggle & security architecture card
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Run Monitoring in Background'), findsOneWidget);

      final infoTitle = find.text('Real-Road VANET Security');
      await tester.scrollUntilVisible(
        infoTitle,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(infoTitle, findsOneWidget);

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
      expect(find.text('VANET LiveTrack'), findsOneWidget);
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

      expect(find.text('Download VANET LiveTrack'), findsOneWidget);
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
      expect(find.text('No real-time alerts yet'), findsOneWidget);
    },
  );
}
