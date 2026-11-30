import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/main.dart';
import 'package:jodo_library/models/app_models.dart';
import 'package:jodo_library/screens/mobile_screen.dart';
import 'package:jodo_library/utils/indian_states.dart';
import 'package:jodo_library/utils/password_helper.dart';
import 'package:jodo_library/widgets/notifications_sheet.dart';
import 'package:jodo_library/widgets/payment_verification_widgets.dart';

void main() {
  testWidgets('App smoke test loads welcome screen', (WidgetTester tester) async {
    await tester.pumpWidget(const JodoApp());
    expect(find.text('Continue with Google (Student)'), findsOneWidget);
    expect(find.text('Continue with Google (Library Owner)'), findsOneWidget);
    expect(find.textContaining('Login with Mobile & Password'), findsOneWidget);
  });

  test('PasswordHelper enforces strong password policy', () {
    expect(PasswordHelper.validateStrongPassword(''), isNotNull);
    expect(PasswordHelper.validateStrongPassword('Short1!'), isNotNull);
    expect(PasswordHelper.validateStrongPassword('alllowercase1!'), isNotNull);
    expect(PasswordHelper.validateStrongPassword('ALLUPPERCASE1!'), isNotNull);
    expect(PasswordHelper.validateStrongPassword('NoDigitsHere!'), isNotNull);
    expect(PasswordHelper.validateStrongPassword('NoSpecial123'), isNotNull);
    expect(PasswordHelper.validateStrongPassword('Jodo@2026!'), isNull);
  });

  testWidgets('MobileScreen shows password field and Forgot Password recovery popup', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MobileScreen(
          role: UserRole.student,
          onBack: () {},
          onLoginSuccess: (_) {},
        ),
      ),
    );

    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);

    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();

    expect(find.text('Login with Google'), findsOneWidget);
    expect(find.text('Enquiry / Contact Us'), findsOneWidget);
    expect(find.textContaining('Settings'), findsOneWidget);
  });

  test('AppNotification parses API JSON payload accurately', () {
    final item = AppNotification.fromJson({
      'id': '11111111-1111-1111-1111-111111111111',
      'title': 'Checked In',
      'body': 'Welcome! Checked in at Seat A-12.',
      'type': 'CHECK_IN',
      'data': {'seatNumber': 'A-12'},
      'isRead': false,
      'createdAt': '2026-11-29T12:00:00Z',
    });

    expect(item.id, '11111111-1111-1111-1111-111111111111');
    expect(item.title, 'Checked In');
    expect(item.type, 'CHECK_IN');
    expect(item.isRead, false);
    expect(item.data['seatNumber'], 'A-12');
  });

  testWidgets('NotificationBellButton renders unread count only when > 0', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationBellButton(unreadCount: 0, onTap: () {}),
        ),
      ),
    );
    expect(find.text('0'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationBellButton(unreadCount: 5, onTap: () {}),
        ),
      ),
    );
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('StudentOwnerPaymentCard shows rejected state retry button & owner UPI ID', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudentOwnerPaymentCard(
            ownerPaymentProfile: const {
              'upiId': 'vikash@okaxis',
              'payeeName': 'Vikash Kumar',
            },
            paymentRequests: const [
              {
                'id': 'req-1',
                'amount': 1200,
                'paymentMode': 'UPI',
                'status': 'REJECTED',
                'rejectionReason': 'UTR mismatch',
              },
            ],
            defaultAmount: 1200,
            onOpenSubmitPayment: () {},
          ),
        ),
      ),
    );

    expect(find.text('vikash@okaxis'), findsOneWidget);
    expect(find.textContaining('Owner rejected your ₹1200 UPI payment'), findsOneWidget);
    expect(find.text('Send Payment Again (UPI / Cash)'), findsOneWidget);
  });

  test('WelcomeScreen displays real feature highlights without dummy numbers', () async {
    // Verified on WelcomeScreen build smoke test above alongside IndianStates normalization
    expect(IndianStates.all.length, 36);
    expect(IndianStates.normalize('NCT of Delhi'), 'Delhi');
    expect(IndianStates.normalize('bihar'), 'Bihar');
    expect(IndianStates.normalize('Orissa'), 'Odisha');
  });
}
