import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jodo_library/models/library_business_model.dart';
import 'package:jodo_library/screens/library_details_screen.dart';

void main() {
  testWidgets('LibraryDetailsScreen shows Request Seat CTA and opens seat request sheet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const lib = LibraryBusinessModel(
      id: 'lib-test-1',
      name: 'Achievers Study Library',
      address: 'Boring Road',
      city: 'Patna',
      totalSeats: 40,
      monthlyPrice: 1200,
      timing: '06:00 AM - 10:00 PM',
      operatingDays: 'Mon - Sun',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: LibraryDetailsScreen(
          initialData: lib,
          initialSeats: [
            {'seatNumber': 1, 'label': 'Seat 1', 'status': 'available'},
            {'seatNumber': 2, 'label': 'Seat 2', 'status': 'occupied'},
          ],
          isOwnerPreview: false,
        ),
      ),
    );

    expect(find.text('Request Seat'), findsOneWidget);
    await tester.tap(find.text('Request Seat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Request Seat / Admission'), findsOneWidget);
    expect(find.text('Any Available Desk (Owner assigns)'), findsOneWidget);
    expect(find.text('Send Admission Request'), findsOneWidget);
    expect(find.text('1 Month'), findsOneWidget);
    expect(find.text('3 Months'), findsOneWidget);
    expect(find.text('6 Months'), findsOneWidget);

    await tester.tap(find.text('Any Available Desk (Owner assigns)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Seat #1 (Vacant)'), findsWidgets);
    expect(find.text('Seat #2 (Vacant)'), findsNothing);
  });
}
