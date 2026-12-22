import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/library_business_model.dart';
import 'package:jodo_library/screens/owner_business_profile_screen.dart';

void main() {
  testWidgets('OwnerBusinessProfileScreen prefills https:// URLs, syncs WhatsApp checkbox, and uses bottomNavigationBar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const profile = LibraryBusinessModel(
      id: 'lib-edit-1',
      name: 'Scholar Hub Library',
      address: 'Boring Road',
      city: 'Patna',
      totalSeats: 50,
      monthlyPrice: 800,
      timing: '06:00 AM - 11:00 PM',
      operatingDays: 'Mon - Sun (All 7 Days Open)',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: OwnerBusinessProfileScreen(initialProfile: profile),
      ),
    );
    await tester.pumpAndSettle();

    // All 5 optional URL fields start with https:// by default.
    expect(find.widgetWithText(TextField, 'https://'), findsNWidgets(5));

    // Uses bottomNavigationBar instead of floating bottomSheet so keyboard does not hide bottom inputs.
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.bottomSheet, isNull);
    expect(scaffold.bottomNavigationBar, isNotNull);

    // Scroll to Contact section and verify Same as WhatsApp number checkbox sync.
    final checkboxFinder = find.text('Same as WhatsApp number');
    await tester.scrollUntilVisible(checkboxFinder, 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();

    final callingField = find.widgetWithText(TextField, '10-digit calling number');
    final waField = find.widgetWithText(TextField, '10-digit WhatsApp number');

    await tester.enterText(callingField, '9876543210');
    await tester.pumpAndSettle();

    await tester.ensureVisible(checkboxFinder);
    await tester.tap(checkboxFinder);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(waField).controller?.text, '9876543210');
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

    // Updating contact calling number syncs WhatsApp automatically while checked.
    await tester.enterText(callingField, '9876500000');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(waField).controller?.text, '9876500000');

    // Editing WhatsApp manually to a different number unchecks the box.
    await tester.enterText(waField, '9111111111');
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);

    // Untouched https:// fields do not block Save/Preview validation (tapping Live Preview opens preview without link error).
    await tester.tap(find.text('Live Preview'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Invalid'), findsNothing);
    expect(find.text('Scholar Hub Library'), findsWidgets);
  });
}
