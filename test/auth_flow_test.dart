import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/app_models.dart';
import 'package:jodo_library/screens/mobile_screen.dart';
import 'package:jodo_library/screens/owner_setup_screen.dart';
import 'package:jodo_library/screens/role_selection_screen.dart';
import 'package:jodo_library/screens/student_setup_screen.dart';
import 'package:jodo_library/screens/welcome_screen.dart';
import 'package:jodo_library/services/google_auth_service.dart';

void main() {
  testWidgets('WelcomeScreen animates logo and shows single Google & Mobile login CTAs', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    bool mobileTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeScreen(
          onMobileLogin: () => mobileTapped = true,
          onLoginSuccess: (_, _) {},
          onNeedsRoleSelection: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.textContaining('One app for study', findRichText: true), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Login with Mobile & Password'), findsOneWidget);
    expect(find.text('Are you a Library Owner?'), findsOneWidget);
    expect(find.text('List Library →'), findsOneWidget);
    expect(find.text('Continue with Google (Student)'), findsNothing);
    expect(find.text('Continue with Google (Library Owner)'), findsNothing);

    await tester.tap(find.text('Login with Mobile & Password'));
    await tester.pump();
    expect(mobileTapped, isTrue);
  });

  testWidgets('RoleSelectionScreen lets new Gmail user pick Student or Library Owner', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const googleUser = GoogleAuthResult(
      idToken: 'fake-token',
      email: 'aarav.sharma@gmail.com',
      displayName: 'Aarav Sharma',
      photoUrl: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RoleSelectionScreen(
          googleUser: googleUser,
          onBack: () {},
          onRoleConfirmed: (_, _) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('aarav.sharma@gmail.com'), findsOneWidget);
    expect(find.text('As Student'), findsOneWidget);
    expect(find.text('As Library Owner'), findsOneWidget);
    expect(find.text('Continue as Student'), findsOneWidget);

    await tester.tap(find.text('As Library Owner'));
    await tester.pumpAndSettle();
    expect(find.text('Continue as Library Owner'), findsOneWidget);
  });

  testWidgets('MobileScreen renders unified password login without preselected role', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: MobileScreen(
          onBack: () {},
          onLoginSuccess: (UserRole _, AccountType _) {},
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Sign in with your registered mobile number and password.'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('StudentSetupScreen starts with empty exam, DOB, and gender selections', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: StudentSetupScreen(
          onBack: () {},
          onComplete: () {},
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Select target exam'), findsOneWidget);
    expect(find.text('Select date of birth'), findsOneWidget);
    expect(find.text('UPSC'), findsNothing);
    expect(find.text('15 May 2002'), findsNothing);
    expect(find.text('Your Address (for Near Me Libraries)'), findsOneWidget);
    expect(find.text('Auto-Detect My Location'), findsOneWidget);
    expect(find.text('Current Address / Area *'), findsOneWidget);
    expect(find.text('City / Town *'), findsOneWidget);
    expect(find.text('PIN Code *'), findsOneWidget);
    expect(find.text('Select State'), findsOneWidget);
  });

  test('SeatInfo formats default A-1 style and custom Alt seat labels', () {
    final defaultSeat = SeatInfo.fromJson({'seatNumber': 1, 'label': 'Seat #A-1', 'status': 'available'});
    expect(defaultSeat.displayLabel, 'Seat #A-1');
    expect(defaultSeat.shortLabel, 'A-1');

    final customSeat = SeatInfo.fromJson({'seatNumber': 1, 'label': 'VIP-Corner', 'status': 'occupied'});
    expect(customSeat.displayLabel, 'VIP-Corner');
    expect(customSeat.shortLabel, 'VIP-Corner');
  });

  testWidgets('OwnerSetupScreen starts with empty opening date and no prefilled library details', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: OwnerSetupScreen(
          onBack: () {},
          onComplete: () {},
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Select opening date (optional)'), findsOneWidget);
    expect(find.text('Select State'), findsOneWidget);
  });
}
