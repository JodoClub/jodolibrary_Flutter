import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/student_invoice.dart';

void main() {
  group('StudentInvoiceItem', () {
    test('parses JSON accurately and computes paid and due status', () {
      final item = StudentInvoiceItem.fromJson({
        'id': 'inv-101',
        'invoiceNumber': 'INV-202611-0001',
        'title': 'Monthly Membership Renewal - Dedicated Desk',
        'amountDue': 1200,
        'amountPaid': 1200,
        'balance': 0,
        'currency': 'INR',
        'status': 'PAID',
        'dueDate': '2026-12-15',
        'createdAt': '2026-11-28T10:30:00Z',
      });

      expect(item.id, 'inv-101');
      expect(item.invoiceNumber, 'INV-202611-0001');
      expect(item.isPaid, isTrue);
      expect(item.isDue, isFalse);
      expect(item.statusLabel, 'PAID');
      expect(item.formattedAmountDue, '₹1200');
      expect(item.formattedAmountPaid, '₹1200');
      expect(item.formattedBalance, '₹0');
      expect(item.formattedDate, '28 Nov 2026');
      expect(item.formattedDueDate, '15 Dec 2026');
    });

    test('handles partially paid and outstanding due invoices', () {
      final item = StudentInvoiceItem.fromJson({
        'id': 'inv-102',
        'invoiceNumber': 'INV-202611-0002',
        'title': 'Quarterly Renewal',
        'amountDue': 3000,
        'amountPaid': 1000,
        'balance': 2000,
        'status': 'PARTIALLY_PAID',
        'dueDate': '2026-12-05',
      });

      expect(item.isPaid, isFalse);
      expect(item.isPartial, isTrue);
      expect(item.isDue, isTrue);
      expect(item.statusLabel, 'PARTIALLY PAID');
      expect(item.formattedAmountDue, '₹3000');
      expect(item.formattedAmountPaid, '₹1000');
      expect(item.formattedBalance, '₹2000');
    });
  });

  group('StudentInvoiceDetail', () {
    test('parses full receipt details including payment profile and UPI links', () {
      final detail = StudentInvoiceDetail.fromJson({
        'id': 'inv-detail-1',
        'invoiceNumber': 'INV-202611-0003',
        'libraryId': 'lib-uuid',
        'libraryName': 'Achievers 24x7 Study Library',
        'studentName': 'Sobhit Upadhyay',
        'studentPhone': '+918171683939',
        'membershipId': 'mem-uuid',
        'title': '6 Months Full Day Plan',
        'amountDue': 5400,
        'amountPaid': 0,
        'balance': 5400,
        'status': 'ISSUED',
        'dueDate': '2026-12-01',
        'dynamicUpiUri': 'upi://pay?pa=owner@okhdfcbank&pn=Achievers&am=5400',
        'paymentProfile': {
          'upiId': 'owner@okhdfcbank',
          'payeeName': 'Achievers Study Hub',
        },
      });

      expect(detail.libraryName, 'Achievers 24x7 Study Library');
      expect(detail.studentName, 'Sobhit Upadhyay');
      expect(detail.isPaid, isFalse);
      expect(detail.isDue, isTrue);
      expect(detail.balance, 5400);
      expect(detail.upiId, 'owner@okhdfcbank');
      expect(detail.dynamicUpiUri, contains('owner@okhdfcbank'));
    });
  });
}
