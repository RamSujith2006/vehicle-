import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehicle/main.dart';

void main() {
  testWidgets(
    'Google & Gmail only VANET LiveTrack flow: Login, Map, Invite Gmail, Alerts, and Settings',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const VanetApp(skipFirebaseInit: true),
      );
      await tester.pump();

      // 1. Login screen has Continue with Google & Gmail only (no Phone Number field)
      expect(find.text('VANET LiveTrack'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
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

      // 2. Map shows ONLY your vehicle
      expect(find.text('VANET Secure'), findsOneWidget);
      expect(find.text('Satellite • Only You'), findsOneWidget);
      expect(find.text('No Connected Vehicles Yet'), findsOneWidget);
      expect(find.text('Connect Gmail & Ask Traffic'), findsOneWidget);

      // 3. Navigate to Connect tab & send a Gmail invitation
      await tester.tap(find.text('Connect Gmail & Ask Traffic'));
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

      // 4. Alerts tab starts empty
      await tester.tap(find.text('Alerts'));
      await tester.pumpAndSettle();
      expect(find.text('No real-time alerts yet'), findsOneWidget);

      // 5. Settings tab shows Gmail & real controls
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings & Profile'), findsOneWidget);
      expect(find.text('Two-Way GPS Location Sharing'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Rotate Session Keys'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Rotate Session Keys'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.widgetWithText(OutlinedButton, 'Log Out'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Log Out'));
      await tester.pumpAndSettle();

      // Confirm Log Out in dialog and verify return to Login screen
      await tester.tap(find.widgetWithText(ElevatedButton, 'Log Out'));
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
    },
  );
}
