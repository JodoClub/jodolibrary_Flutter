import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/widgets/owner_subscription_sheet.dart';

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
}
