import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/services/api_service.dart';
import 'package:jodo_library/widgets/delete_account_sheet.dart';

void main() {
  testWidgets('DeleteAccountTile opens sheet for Student and requires non-empty reason', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeleteAccountTile(
            isOwner: false,
            onDeleted: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(find.text('Why are you deleting your account? *'), findsOneWidget);
    expect(find.text('Completed exam preparation'), findsOneWidget);

    // Attempt delete without filling any reason -> must show validation error
    await tester.tap(find.text('Delete Permanently'));
    await tester.pumpAndSettle();
    expect(
      find.text('Please select or enter a reason for deleting your account (min 3 characters).'),
      findsOneWidget,
    );

    // Selecting "Other" without custom text still blocks deletion
    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Permanently'));
    await tester.pumpAndSettle();
    expect(
      find.text('Please enter your specific reason for deleting your account.'),
      findsOneWidget,
    );

    // Selecting a valid preset populates reason field and clears error
    await tester.tap(find.text('Left the library'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Left the library'), findsOneWidget);
    expect(
      find.text('Please enter your specific reason for deleting your account.'),
      findsNothing,
    );

    // Valid reason opens final confirmation popup before calling backend
    bool calledDelete = false;
    await tester.tap(find.text('Delete Permanently'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm Account Deletion'), findsOneWidget);
    expect(find.textContaining('Are you sure you want to delete your account permanently?'), findsOneWidget);
    expect(calledDelete, isFalse);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm Account Deletion'), findsNothing);
  });

  testWidgets('DeleteAccountTile shows Library Owner presets and calls submitter only after confirmation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    String? deletedWithReason;
    bool onDeletedCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeleteAccountTile(
            isOwner: true,
            eligibilityChecker: () async => ApiResponse(success: true, data: {'canDelete': true}),
            deleteSubmitter: (reason) async {
              deletedWithReason = reason;
              return ApiResponse(success: true, message: 'Account deleted permanently.');
            },
            onDeleted: () => onDeletedCalled = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(find.text('Closing my library'), findsOneWidget);
    expect(find.text('Switching to another app'), findsOneWidget);

    await tester.tap(find.text('Delete Permanently'));
    await tester.pumpAndSettle();
    expect(
      find.text('Please select or enter a reason for deleting your account (min 3 characters).'),
      findsOneWidget,
    );

    await tester.tap(find.text('Closing my library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Permanently'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm Account Deletion'), findsOneWidget);
    expect(deletedWithReason, isNull);

    await tester.tap(find.text('Yes, Delete Permanently'));
    await tester.pumpAndSettle();

    expect(deletedWithReason, 'Closing my library');
    expect(onDeletedCalled, isTrue);
  });

  testWidgets('DeleteAccountTile blocks Student with active library membership and shows owner & admin links', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeleteAccountTile(
            isOwner: false,
            eligibilityChecker: () async => ApiResponse(
              success: true,
              data: {
                'canDelete': false,
                'code': 'ACTIVE_LIBRARY_MEMBERSHIP',
                'blockerRole': 'STUDENT',
                'libraryName': 'Achievers Hub',
                'ownerName': 'Rajesh',
                'ownerPhone': '+919876543210',
                'adminEmail': 'support@jodolibrary.in',
                'adminPhone': '+918171683939',
                'adminContactUrl': 'https://www.jodolibrary.in',
                'message': 'You are currently a member of Achievers Hub. Ask the library owner to remove your membership first or contact Admin support.',
              },
            ),
            onDeleted: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(find.text('Active Membership in Achievers Hub'), findsOneWidget);
    expect(find.text('Call Owner'), findsOneWidget);
    expect(find.text('WhatsApp Owner'), findsOneWidget);
    expect(find.text('support@jodolibrary.in'), findsOneWidget);
    expect(find.text('Delete Permanently'), findsNothing);
  });

  testWidgets('DeleteAccountTile blocks Library Owner with active members', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeleteAccountTile(
            isOwner: true,
            eligibilityChecker: () async => ApiResponse(
              success: true,
              data: {
                'canDelete': false,
                'code': 'ACTIVE_MEMBERS_EXIST',
                'blockerRole': 'ADMIN',
                'libraryName': 'Sunrise Library',
                'activeMemberCount': 4,
                'adminEmail': 'support@jodolibrary.in',
                'adminPhone': '+918171683939',
                'adminContactUrl': 'https://www.jodolibrary.in',
                'message': 'Remove all 4 member(s) before deleting your account.',
              },
            ),
            onDeleted: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(find.text('4 Active Member(s) Remaining'), findsOneWidget);
    expect(find.text('Call Support'), findsOneWidget);
    expect(find.text('Delete Permanently'), findsNothing);
  });
}
