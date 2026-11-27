// Basic Flutter widget test for truck_booking_drivers.

import 'package:flutter_test/flutter_test.dart';
import 'package:truck_booking_drivers/main.dart';

void main() {
  testWidgets('DriverApp initial render smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const DriverApp());
    expect(find.byType(DriverApp), findsOneWidget);
  });
}
