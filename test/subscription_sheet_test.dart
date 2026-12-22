import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/library_plan.dart';
import 'package:jodo_library/widgets/owner_plans_widgets.dart';
import 'package:jodo_library/widgets/owner_subscription_sheet.dart';
import 'package:jodo_library/widgets/payment_verification_widgets.dart';

void main() {
  testWidgets('OwnerSubscriptionSheet shows all plan tiers and calculates Rs 10/seat pricing', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showOwnerSubscriptionSheet(
                  context,
                  triggerReason: '10 free member limit reached',
                  initialData: {
                    'status': 'FREE_TIER',
                    'planLabel': 'Free Tier (Up to 10 Members)',
                    'activeMembers': 10,
                    'pendingInvites': 0,
                    'totalAllowedMembers': 10,
                    'paidExtraSeats': 0,
                    'isUnlimited': false,
                    'autoRenew': false,
                    'payments': const [],
                  },
                );
              },
              child: const Text('Open Upgrade'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Upgrade'));
    await tester.pumpAndSettle();

    expect(find.text('Library Subscription & Seats'), findsOneWidget);
    expect(find.text('10 free member limit reached'), findsOneWidget);
    expect(find.text('Buy Extra Seats (Rs 10 / seat / mo)'), findsOneWidget);
    expect(find.text('Unlimited Seats (>50 Members)'), findsOneWidget);
    expect(find.text('6 Months + 1 Month Free (7 Months)'), findsOneWidget);
    expect(find.text('12 Months Annual Unlimited'), findsOneWidget);

    await tester.fling(find.byType(ListView), const Offset(0, -800), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Pay Rs 50 via Razorpay'), findsOneWidget);

    // Switch to 6-month offer -> Rs 3,000 for 7 months
    await tester.ensureVisible(find.text('6 Months + 1 Month Free (7 Months)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6 Months + 1 Month Free (7 Months)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pay Rs 3000 via Razorpay'));
    await tester.pumpAndSettle();
    expect(find.text('Pay Rs 3000 via Razorpay'), findsOneWidget);

    // Switch to 12-month offer -> Rs 4,800
    await tester.ensureVisible(find.text('12 Months Annual Unlimited'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12 Months Annual Unlimited'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pay Rs 4800 via Razorpay'));
    await tester.pumpAndSettle();
    expect(find.text('Pay Rs 4800 via Razorpay'), findsOneWidget);
  });

  testWidgets('openOwnerSubscriptionPage opens dedicated App Subscription full page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                openOwnerSubscriptionPage(
                  context,
                  initialData: {
                    'status': 'FREE_TIER',
                    'planLabel': 'Free Tier (Up to 10 Members)',
                    'activeMembers': 4,
                    'pendingInvites': 0,
                    'totalAllowedMembers': 10,
                    'paidExtraSeats': 0,
                    'isUnlimited': false,
                    'autoRenew': false,
                    'payments': const [],
                  },
                );
              },
              child: const Text('App Subscription'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('App Subscription'));
    await tester.pumpAndSettle();

    expect(find.text('App Subscription'), findsOneWidget);
    expect(find.text('Buy Extra Seats (Rs 10 / seat / mo)'), findsOneWidget);
  });

  testWidgets('openStudentMembershipPlansPage opens dedicated Student Membership Seat Fee page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                openStudentMembershipPlansPage(
                  context,
                  initialPlans: const [
                    LibraryPlanItem(
                      id: 'p1',
                      libraryId: 'lib1',
                      name: 'Morning Shift',
                      description: 'AC silent reading hall',
                      shiftTiming: '06:00 AM - 02:00 PM',
                      price1m: 1000,
                      price3m: 2800,
                      price6m: 5400,
                      hasLocker: true,
                      hasReservedSeat: true,
                      isActive: true,
                    ),
                  ],
                );
              },
              child: const Text('Open Seat Fees'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Seat Fees'));
    await tester.pumpAndSettle();

    expect(find.text('Student Membership Seat Fee'), findsOneWidget);
    expect(find.text('Morning Shift'), findsOneWidget);
    expect(find.text('06:00 AM - 02:00 PM'), findsOneWidget);
    expect(find.text('AC silent reading hall'), findsNothing);
    expect(find.byType(Switch), findsNothing);

    await tester.tap(find.text('Add Plan'));
    await tester.pumpAndSettle();

    expect(find.text('Create Shift Plans'), findsOneWidget);
    expect(find.text('PLAN #1'), findsOneWidget);
    expect(find.text('Day / Night'), findsOneWidget);
    expect(find.text('3–24 hrs'), findsOneWidget);
    expect(find.text('3 Month Plan'), findsOneWidget);
    expect(find.text('6 Month Plan'), findsOneWidget);
    expect(find.text('Add More'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '500');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('3 Month Plan'));
    await tester.tap(find.text('3 Month Plan'));
    await tester.pumpAndSettle();

    final dropdown3m = find.byType(DropdownButton<int>).first;
    await tester.ensureVisible(dropdown3m);
    await tester.tap(dropdown3m);
    await tester.pumpAndSettle();
    await tester.tap(find.text('50% off').last);
    await tester.pumpAndSettle();

    expect(find.text('1 Month: ₹500/mo', findRichText: true), findsOneWidget);
    expect(find.text('₹250/mo (Total ₹750)'), findsOneWidget);
    expect(find.text('3 Month (50% off): ₹250/mo · Total ₹750', findRichText: true), findsOneWidget);

    await tester.ensureVisible(find.text('Add More'));
    await tester.tap(find.text('Add More'));
    await tester.pumpAndSettle();

    expect(find.text('PLAN #2'), findsOneWidget);
    expect(find.text('Save 2 Shift Plans'), findsOneWidget);
  });

  testWidgets('openOwnerDirectPaymentsPage opens dedicated Direct Student Payments page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                openOwnerDirectPaymentsPage(
                  context,
                  initialProfile: const {
                    'upiId': 'library@okicici',
                    'payeeName': 'JodoLibrary Owner',
                  },
                  defaultPayeeName: 'JodoLibrary Owner',
                );
              },
              child: const Text('Open Direct Payments'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Direct Payments'));
    await tester.pumpAndSettle();

    expect(find.text('Direct Student Payments'), findsOneWidget);
    expect(find.text('library@okicici'), findsOneWidget);
    expect(find.text('Save Payment Settings'), findsOneWidget);
  });
}
