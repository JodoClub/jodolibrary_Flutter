import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
  });

  testWidgets('DeleteAccountTile shows Library Owner presets and requires reason', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DeleteAccountTile(
            isOwner: true,
            onDeleted: () {},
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
  });
}
