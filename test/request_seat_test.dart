import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jodo_library/models/library_business_model.dart';
import 'package:jodo_library/models/library_plan.dart';
import 'package:jodo_library/screens/library_details_screen.dart';
import 'package:jodo_library/widgets/whatsapp_icon.dart';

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

    const plans = [
      LibraryPlanItem(
        id: 'plan-day-3h',
        libraryId: 'lib-test-1',
        name: 'Day Shift · 3 hrs',
        description: '',
        shiftTiming: '3 hrs · Monthly',
        price1m: 199,
        price3m: 567,
        price6m: 1075,
        hasLocker: false,
        hasReservedSeat: true,
        isActive: true,
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: LibraryDetailsScreen(
          initialData: lib,
          initialSeats: [
            {'seatNumber': 1, 'label': 'Seat 1', 'status': 'available'},
            {'seatNumber': 2, 'label': 'Seat 2', 'status': 'occupied'},
          ],
          initialPlans: plans,
          isOwnerPreview: false,
        ),
      ),
    );

    expect(find.text('Day Shift · 3 hrs'), findsOneWidget);
    expect(find.text('1M: ₹199/mo'), findsOneWidget);
    expect(find.text('For more offers & multi-month packages, please contact the library.'), findsOneWidget);

    expect(find.text('Request Seat'), findsOneWidget);
    await tester.tap(find.text('Request Seat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Request Seat / Admission'), findsOneWidget);
    expect(find.text('For more offers & multi-month packages, please contact the library.'), findsWidgets);
    expect(find.text('Any Available Desk (Owner assigns)'), findsOneWidget);
    expect(find.text('Send Admission Request'), findsOneWidget);
    expect(find.text('1 Month'), findsOneWidget);
    expect(find.text('3 Months'), findsOneWidget);
    expect(find.text('6 Months'), findsOneWidget);

    await tester.tap(find.text('Any Available Desk (Owner assigns)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Seat 1 (Vacant)'), findsWidgets);
    expect(find.text('Seat 2 (Vacant)'), findsNothing);
  });

  testWidgets('LibraryDetailsScreen hides disabled 6M and shows discounted 3M rate in student view & modal', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const lib = LibraryBusinessModel(
      id: 'lib-test-2',
      name: 'Focus Study Hall',
      address: 'Kankarbagh',
      city: 'Patna',
      totalSeats: 30,
      monthlyPrice: 500,
      timing: '06:00 AM - 10:00 PM',
      operatingDays: 'Mon - Sun',
    );

    const plans = [
      LibraryPlanItem(
        id: 'plan-day-8h',
        libraryId: 'lib-test-2',
        name: 'Day Shift · 8 hrs',
        description: '',
        shiftTiming: '8 hrs · Monthly',
        price1m: 500,
        price3m: 750,
        price6m: 0,
        hasLocker: false,
        hasReservedSeat: true,
        isActive: true,
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: LibraryDetailsScreen(
          initialData: lib,
          initialSeats: [
            {'seatNumber': 1, 'label': 'Seat 1', 'status': 'available'},
          ],
          initialPlans: plans,
          isOwnerPreview: false,
        ),
      ),
    );

    expect(find.text('1M: ₹500/mo'), findsOneWidget);
    expect(find.text('3M: ₹250/mo (-50%)'), findsOneWidget);
    expect(find.byType(WhatsAppIcon), findsWidgets);
    expect(find.byIcon(Icons.chat_bubble_rounded), findsNothing);
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsNothing);
    expect(find.text('Operating Hours & Schedule'), findsNothing);

    await tester.tap(find.text('Request Seat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('1 Month'), findsOneWidget);
    expect(find.text('3 Months'), findsOneWidget);
    expect(find.text('6 Months'), findsNothing);
    expect(find.text('₹250/mo (-50%)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map?)?['text']?.toString();
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.ensureVisible(find.text('Share'));
    await tester.pump();
    await tester.tap(find.text('Share'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Share Library'), findsOneWidget);

    await tester.tap(find.text('Copy Details'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(copiedText, isNotNull);
    expect(copiedText!, contains('https://www.jodolibrary.in'));
    expect(copiedText!, isNot(contains('jodolibrary.com')));
    expect('Address:'.allMatches(copiedText!).length, 1);
  });
}
