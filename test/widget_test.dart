import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehicle/main.dart';
import 'package:vehicle/screens/connections_screen.dart';
import 'package:vehicle/screens/notifications_screen.dart';
import 'package:vehicle/screens/profile_screen.dart';
import 'package:vehicle/state/vanet_controller.dart';

void main() {
  testWidgets(
    'Google & Gmail only VANET LiveTrack flow: Login, Map, Invite Gmail, Alerts, and Settings',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const VanetApp(skipFirebaseInit: true),
      );
      await tester.pump();

      // 1. Login screen uses Gmail & Password only (no Google button or Phone Number field)
      expect(find.text('VANET LiveTrack'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('OR SIGN IN WITH GMAIL'), findsNothing);
      expect(find.text('Phone Number'), findsNothing);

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

      // 2. Map shows ONLY your vehicle (no extra bottom action button)
      expect(find.text('VANET Secure'), findsOneWidget);
      expect(find.text('Satellite • Only You'), findsOneWidget);
      expect(find.text('No Connected Vehicles Yet'), findsOneWidget);
      expect(find.text('Connect Gmail & Ask Traffic'), findsNothing);

      // 3. Navigate to Connect tab & send a Gmail invitation
      await tester.tap(find.text('Connect'));
      await tester.pumpAndSettle();
      expect(find.text('Connections & Traffic'), findsOneWidget);
      expect(find.text('Your Gmail: driver.a@gmail.com'), findsOneWidget);
      expect(find.text('Peer Phone Number'), findsNothing);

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
      expect(
        find.text('friend@gmail.com • Waiting for peer to accept'),
        findsOneWidget,
      );

      // 4. Alerts tab starts empty (allow invitation SnackBar to dismiss)
      await tester.tap(find.text('Alerts'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('No real-time alerts yet'), findsOneWidget);

      // 5. Settings tab shows Gmail & real controls
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings & Profile'), findsOneWidget);
      expect(find.text('Two-Way GPS Location Sharing'), findsOneWidget);
      expect(find.text('VANET Security Status'), findsNothing);
      expect(
        find.text('Firebase Cloud Sync: active (Auth + Realtime Database)'),
        findsNothing,
      );
      expect(find.text('Live V2V Security Log'), findsNothing);
      final downloadBtn = find.widgetWithText(FilledButton, 'Download App');
      await tester.scrollUntilVisible(
        downloadBtn,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(downloadBtn, findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Rotate Session Keys'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Rotate Session Keys'), findsOneWidget);
      final logoutButton = find.widgetWithText(OutlinedButton, 'Log Out');
      await tester.scrollUntilVisible(
        logoutButton,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(logoutButton);
      await tester.pumpAndSettle();
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      // Confirm Log Out in dialog and verify return to Login screen
      await tester.tap(find.widgetWithText(ElevatedButton, 'Log Out'));
      await tester.pumpAndSettle();
      expect(find.text('VANET LiveTrack'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Sign In'), findsOneWidget);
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
      expect(find.text('Install on Phone'), findsOneWidget);
      expect(find.text('Android APK'), findsOneWidget);
      expect(find.text('Install Desktop App'), findsOneWidget);
      expect(find.text('Windows App'), findsOneWidget);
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
