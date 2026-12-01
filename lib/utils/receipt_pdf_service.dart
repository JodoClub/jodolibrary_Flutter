import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../models/student_invoice.dart';

/// Normalized receipt payload used across both Student Invoices and Owner Fee Collections
/// to render visual cards, export A4/A5 PDFs, and share formatted WhatsApp receipts.
class FeeReceiptData {
  final String receiptNumber;
  final String libraryName;
  final String? libraryAddress;
  final String studentName;
  final String? studentPhone;
  final String? studentCode;
  final String? seatLabel;
  final String planTitle;
  final double originalAmount;
  final double amountBilled;
  final double amountPaid;
  final double balanceDue;
  final String paymentMode;
  final String statusLabel;
  final String receiptDate;
  final String? remarks;

  const FeeReceiptData({
    required this.receiptNumber,
    required this.libraryName,
    this.libraryAddress,
    required this.studentName,
    this.studentPhone,
    this.studentCode,
    this.seatLabel,
    required this.planTitle,
    required this.originalAmount,
    required this.amountBilled,
    required this.amountPaid,
    required this.balanceDue,
    required this.paymentMode,
    required this.statusLabel,
    required this.receiptDate,
    this.remarks,
  });

  double get discountAmount =>
      originalAmount > amountBilled ? (originalAmount - amountBilled) : 0.0;

  bool get isPaid => balanceDue <= 0.01 && amountPaid > 0;

  factory FeeReceiptData.fromStudentInvoice(
    StudentInvoiceDetail detail, {
    String? seatLabel,
    String? paymentMode,
  }) {
    final isPaid = detail.status == 'PAID' || detail.balance <= 0.01;
    final isPartial = !isPaid && detail.amountPaid > 0;
    final status = isPaid ? 'PAID' : (isPartial ? 'PARTIAL' : 'DUE');

    String dateLabel = detail.dueDate ?? '';
    if (detail.createdAt != null && detail.createdAt!.isNotEmpty) {
      dateLabel = detail.createdAt!.split('T').first;
    }

    return FeeReceiptData(
      receiptNumber: detail.invoiceNumber,
      libraryName: detail.libraryName,
      studentName: detail.studentName,
      studentPhone: detail.studentPhone,
      seatLabel: seatLabel,
      planTitle: detail.title,
      originalAmount: detail.amountDue,
      amountBilled: detail.amountDue,
      amountPaid: detail.amountPaid,
      balanceDue: detail.balance,
      paymentMode: paymentMode ?? (detail.upiId != null && detail.upiId!.isNotEmpty ? 'UPI / DIRECT' : 'DIRECT'),
      statusLabel: status,
      receiptDate: dateLabel.isNotEmpty ? dateLabel : _todayIso(),
      remarks: detail.notes,
    );
  }

  factory FeeReceiptData.fromFeeCollection(
    FeeCollectionItem col, {
    required String libraryName,
    String? libraryAddress,
    String? fallbackPhone,
    String? fallbackStudentCode,
  }) {
    final idChunk = col.id.replaceAll('-', '');
    final shortRef = idChunk.length >= 6
        ? idChunk.substring(0, 6).toUpperCase()
        : (col.id.isNotEmpty ? col.id.toUpperCase() : '000001');
    final cleanDate = col.collectionDate.replaceAll('-', '');
    final receiptNo = 'RCT-${cleanDate.isNotEmpty ? cleanDate : 'FEE'}-$shortRef';

    return FeeReceiptData(
      receiptNumber: receiptNo,
      libraryName: libraryName,
      libraryAddress: libraryAddress,
      studentName: col.studentName,
      studentPhone: (col.studentPhone != null && col.studentPhone!.trim().isNotEmpty)
          ? col.studentPhone
          : fallbackPhone,
      studentCode: (col.studentCode != null && col.studentCode!.trim().isNotEmpty)
          ? col.studentCode
          : fallbackStudentCode,
      seatLabel: col.seatLabel,
      planTitle: (col.planName != null && col.planName!.trim().isNotEmpty)
          ? col.planName!
          : 'Library Membership Fee',
      originalAmount: col.originalAmount.toDouble() > 0
          ? col.originalAmount.toDouble()
          : col.collectedAmount.toDouble(),
      amountBilled: col.collectedAmount.toDouble(),
      amountPaid: col.collectedAmount.toDouble(),
      balanceDue: 0.0,
      paymentMode: col.paymentMode,
      statusLabel: 'PAID',
      receiptDate: col.collectionDate.isNotEmpty ? col.collectionDate : _todayIso(),
      remarks: col.remarks,
    );
  }

  static String _todayIso() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }
}

/// Pure-Dart digital fee receipt PDF generator & share launcher.
class ReceiptPdfService {
  ReceiptPdfService._();

  static const PdfColor _indigo = PdfColor.fromInt(0xFF1E1B4B);
  static const PdfColor _primary = PdfColor.fromInt(0xFF4F46E5);
  static const PdfColor _slate900 = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _slate600 = PdfColor.fromInt(0xFF475569);
  static const PdfColor _slate200 = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _slate50 = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor _emeraldBg = PdfColor.fromInt(0xFFECFDF5);
  static const PdfColor _emeraldText = PdfColor.fromInt(0xFF047857);
  static const PdfColor _orangeBg = PdfColor.fromInt(0xFFFFF7ED);
  static const PdfColor _orangeText = PdfColor.fromInt(0xFFC2410C);

  /// Generates crisp A4 PDF bytes using built-in PDF Helvetica fonts and ASCII `Rs.`
  /// currency labels so receipts never render missing-glyph boxes on any device.
  static Future<Uint8List> generatePdfBytes(FeeReceiptData data) async {
    final doc = pw.Document(
      title: 'JodoLibrary Receipt ${data.receiptNumber}',
      author: data.libraryName,
      creator: 'JodoLibrary',
    );

    final statusBg = data.isPaid ? _emeraldBg : _orangeBg;
    final statusFg = data.isPaid ? _emeraldText : _orangeText;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Header Banner
            pw.Container(
              padding: const pw.EdgeInsets.all(20),
              decoration: pw.BoxDecoration(
                color: _indigo,
                borderRadius: pw.BorderRadius.circular(10),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'OFFICIAL FEE RECEIPT',
                          style: pw.TextStyle(
                            color: PdfColors.indigo100,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          data.libraryName,
                          style: pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        if (data.libraryAddress != null && data.libraryAddress!.trim().isNotEmpty) ...[
                          pw.SizedBox(height: 3),
                          pw.Text(
                            data.libraryAddress!,
                            style: const pw.TextStyle(color: PdfColors.indigo100, fontSize: 10),
                          ),
                        ],
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: pw.BoxDecoration(
                          color: statusBg,
                          borderRadius: pw.BorderRadius.circular(6),
                        ),
                        child: pw.Text(
                          data.statusLabel,
                          style: pw.TextStyle(
                            color: statusFg,
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        data.receiptNumber,
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Date: ${data.receiptDate}',
                        style: const pw.TextStyle(color: PdfColors.indigo100, fontSize: 9.5),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),

            // Student & Payment Metadata Grid
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: _slate50,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: _slate200),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _pdfLabel('STUDENT DETAILS'),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          data.studentName,
                          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _slate900),
                        ),
                        if (data.studentCode != null && data.studentCode!.trim().isNotEmpty) ...[
                          pw.SizedBox(height: 2),
                          pw.Text('Member ID: ${data.studentCode}', style: const pw.TextStyle(fontSize: 10, color: _slate600)),
                        ],
                        if (data.studentPhone != null && data.studentPhone!.trim().isNotEmpty) ...[
                          pw.SizedBox(height: 2),
                          pw.Text('Phone: ${data.studentPhone}', style: const pw.TextStyle(fontSize: 10, color: _slate600)),
                        ],
                        if (data.seatLabel != null && data.seatLabel!.trim().isNotEmpty) ...[
                          pw.SizedBox(height: 2),
                          pw.Text('Assigned Seat: ${data.seatLabel}', style: const pw.TextStyle(fontSize: 10, color: _slate600)),
                        ],
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 20),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _pdfLabel('PAYMENT INFORMATION'),
                        pw.SizedBox(height: 5),
                        pw.Text('Mode: ${data.paymentMode}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _slate900)),
                        pw.SizedBox(height: 2),
                        pw.Text('Plan / Item: ${data.planTitle}', style: const pw.TextStyle(fontSize: 10, color: _slate600)),
                        pw.SizedBox(height: 2),
                        pw.Text('Receipt Ref: ${data.receiptNumber}', style: const pw.TextStyle(fontSize: 10, color: _slate600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),

            // Itemized Fee Table
            pw.Table(
              border: pw.TableBorder.all(color: _slate200),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1.2),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _slate50),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Text('DESCRIPTION', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _slate600)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text('AMOUNT', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _slate600)),
                      ),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Text(data.planTitle, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _slate900)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text(
                          'Rs. ${(data.discountAmount > 0 ? data.originalAmount : data.amountBilled).toInt()}',
                          style: const pw.TextStyle(fontSize: 11, color: _slate900),
                        ),
                      ),
                    ),
                  ],
                ),
                if (data.discountAmount > 0)
                  pw.TableRow(
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text('Owner Concession / Discount', style: const pw.TextStyle(fontSize: 10.5, color: _emeraldText)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Align(
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text('- Rs. ${data.discountAmount.toInt()}', style: const pw.TextStyle(fontSize: 10.5, color: _emeraldText)),
                        ),
                      ),
                    ],
                  ),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _emeraldBg),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Text('Total Paid', style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _emeraldText)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text(
                          'Rs. ${data.amountPaid.toInt()}',
                          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _emeraldText),
                        ),
                      ),
                    ),
                  ],
                ),
                if (data.balanceDue > 0)
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: _orangeBg),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Text('Balance Due', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _orangeText)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(10),
                        child: pw.Align(
                          alignment: pw.Alignment.centerRight,
                          child: pw.Text(
                            'Rs. ${data.balanceDue.toInt()}',
                            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _orangeText),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),

            if (data.remarks != null && data.remarks!.trim().isNotEmpty) ...[
              pw.SizedBox(height: 14),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: _slate50,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: _slate200),
                ),
                child: pw.Text('Remarks: ${data.remarks}', style: const pw.TextStyle(fontSize: 10, color: _slate600)),
              ),
            ],

            pw.Spacer(),
            pw.Divider(color: _slate200),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Generated via JodoLibrary Digital Ledger',
                  style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _primary),
                ),
                pw.Text(
                  'System-verified receipt | No signature required',
                  style: const pw.TextStyle(fontSize: 9, color: _slate600),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  static pw.Widget _pdfLabel(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: _slate600,
        letterSpacing: 0.7,
      ),
    );
  }

  static String _safeFilename(String raw) {
    final sanitized = raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return sanitized.isNotEmpty ? sanitized : 'JodoLibrary_Receipt';
  }

  static Future<void> sharePdf(FeeReceiptData data) async {
    final bytes = await generatePdfBytes(data);
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${_safeFilename(data.receiptNumber)}.pdf',
    );
  }

  static Future<void> printOrSavePdf(FeeReceiptData data) async {
    final bytes = await generatePdfBytes(data);
    await Printing.layoutPdf(
      name: 'JodoLibrary Receipt ${data.receiptNumber}',
      onLayout: (_) async => bytes,
    );
  }

  static String buildWhatsAppReceiptText(FeeReceiptData data) {
    final lines = <String>[
      '*JodoLibrary — Official Fee Receipt*',
      'Library: *${data.libraryName}*',
      'Receipt No: ${data.receiptNumber}',
      'Date: ${data.receiptDate}',
      'Student: *${data.studentName}*'
          '${(data.seatLabel != null && data.seatLabel!.trim().isNotEmpty) ? " (${data.seatLabel})" : ""}',
      'Plan: ${data.planTitle}',
      'Paid Amount: *₹${data.amountPaid.toInt()}* (${data.paymentMode})',
    ];
    if (data.discountAmount > 0) {
      lines.add('Discount Applied: ₹${data.discountAmount.toInt()} (Orig: ₹${data.originalAmount.toInt()})');
    }
    if (data.balanceDue > 0) {
      lines.add('Balance Due: ₹${data.balanceDue.toInt()}');
    }
    lines.add('Status: *${data.statusLabel}*');
    if (data.remarks != null && data.remarks!.trim().isNotEmpty) {
      lines.add('Note: ${data.remarks}');
    }
    lines.add('\nThank you for studying with ${data.libraryName}!');
    return lines.join('\n');
  }

  /// Launches WhatsApp with prefilled fee receipt text.
  /// When [targetStudentPhone] is true and a valid phone exists, opens direct chat with that student.
  static Future<bool> launchWhatsAppReceipt(
    FeeReceiptData data, {
    bool targetStudentPhone = true,
  }) async {
    final msg = buildWhatsAppReceiptText(data);
    final encoded = Uri.encodeComponent(msg);

    String phoneWithCode = '';
    if (targetStudentPhone && data.studentPhone != null && data.studentPhone!.trim().isNotEmpty) {
      final clean = data.studentPhone!.replaceAll(RegExp(r'\D'), '');
      if (clean.length == 10) {
        phoneWithCode = '91$clean';
      } else if (clean.length > 10) {
        phoneWithCode = clean;
      }
    }

    final primary = phoneWithCode.isNotEmpty
        ? Uri.parse('whatsapp://send?phone=$phoneWithCode&text=$encoded')
        : Uri.parse('whatsapp://send?text=$encoded');
    final fallback = phoneWithCode.isNotEmpty
        ? Uri.parse('https://wa.me/$phoneWithCode?text=$encoded')
        : Uri.parse('https://wa.me/?text=$encoded');

    try {
      if (await canLaunchUrl(primary)) {
        return await launchUrl(primary, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(fallback, mode: LaunchMode.externalApplication);
    } catch (_) {
      try {
        return await launchUrl(fallback, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }
  }
}
