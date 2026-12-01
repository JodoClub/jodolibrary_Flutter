import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/widgets/owner_announcements_page.dart';

void main() {
  testWidgets('OwnerAnnouncementsScreen renders presets, history, and validates empty submit', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: OwnerAnnouncementsScreen(
          initialAnnouncements: [
            {
              'id': 'n1',
              'title': 'Wi-Fi Upgraded',
              'message': '100 Mbps fiber installed in Hall A',
              'recipientCount': 18,
              'createdAt': '2026-12-01T10:00:00Z',
            },
          ],
        ),
      ),
    );

    expect(find.text('Library Notices & Announcements'), findsOneWidget);
    expect(find.text('Holiday / Closed'), findsOneWidget);
    expect(find.text('Wi-Fi Upgraded'), findsOneWidget);
    expect(find.text('18 students'), findsOneWidget);

    // Submitting blank title shows validation error
    await tester.tap(find.text('Send Notice to Students'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a notice title (minimum 3 characters).'), findsOneWidget);

    // Tapping a quick template populates Title & Message fields and clears error
    await tester.tap(find.text('Holiday / Closed'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Library Holiday Notice'), findsOneWidget);
    expect(find.text('Please enter a notice title (minimum 3 characters).'), findsNothing);
  });
}
