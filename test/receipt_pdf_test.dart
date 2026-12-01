import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/app_models.dart';
import 'package:jodo_library/utils/receipt_pdf_service.dart';
import 'package:jodo_library/widgets/digital_receipt_sheet.dart';

void main() {
  test('FeeReceiptData.fromFeeCollection and generatePdfBytes produce valid PDF bytes', () async {
    const col = FeeCollectionItem(
      id: 'abc12345-6789',
      studentId: 'stu-1',
      studentName: 'Rohan Sharma',
      studentPhone: '9876543210',
      studentCode: 'STU-042',
      seatLabel: 'Seat #14',
      planName: 'Morning Shift (1M)',
      originalAmount: 1500,
      collectedAmount: 1200,
      collectionDate: '2026-12-01',
      paymentMode: 'UPI',
      remarks: 'Festival discount applied',
    );

    final receipt = FeeReceiptData.fromFeeCollection(
      col,
      libraryName: 'Takshashila Study Hub',
      libraryAddress: 'Boring Road, Patna',
    );

    expect(receipt.receiptNumber, 'RCT-20261201-ABC123');
    expect(receipt.discountAmount, 300.0);
    expect(receipt.isPaid, isTrue);

    final pdfBytes = await ReceiptPdfService.generatePdfBytes(receipt);
    expect(pdfBytes.length, greaterThan(500));
    expect(ascii.decode(pdfBytes.sublist(0, 5)), '%PDF-');

    final waText = ReceiptPdfService.buildWhatsAppReceiptText(receipt);
    expect(waText, contains('Takshashila Study Hub'));
    expect(waText, contains('Rohan Sharma'));
    expect(waText, contains('₹1200'));
    expect(waText, contains('Discount Applied: ₹300'));
  });

  testWidgets('showDigitalReceiptPreviewSheet displays receipt details and PDF/WhatsApp actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const receipt = FeeReceiptData(
      receiptNumber: 'INV-202612-001',
      libraryName: 'Takshashila Study Hub',
      studentName: 'Ananya Verma',
      studentPhone: '9988776655',
      seatLabel: 'Seat #08',
      planTitle: 'Full Day Dedicated Desk',
      originalAmount: 1500,
      amountBilled: 1200,
      amountPaid: 1200,
      balanceDue: 0,
      paymentMode: 'UPI',
      statusLabel: 'PAID',
      receiptDate: '2026-12-01',
      remarks: 'Verified receipt',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDigitalReceiptPreviewSheet(
                context,
                receipt: receipt,
                targetStudentOnWhatsApp: true,
              ),
              child: const Text('Open Receipt'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Receipt'));
    await tester.pumpAndSettle();

    expect(find.text('Official Fee Receipt'), findsOneWidget);
    expect(find.text('Takshashila Study Hub'), findsOneWidget);
    expect(find.text('Ananya Verma'), findsOneWidget);
    expect(find.text('Save / Print PDF'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
    expect(find.text('Send Receipt on WhatsApp'), findsOneWidget);
  });
}
