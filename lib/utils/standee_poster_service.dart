import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Builds, previews/prints, and shares a permanent A4 printable entrance Standee QR poster
/// for library owners so 100+ students can scan independently without owner phone interaction.
class StandeePosterService {
  StandeePosterService._();

  static Future<Uint8List> buildStandeePosterPdf({
    required String libraryName,
    required String qrPayload,
    String? libraryAddress,
  }) async {
    final doc = pw.Document(
      title: 'JodoLibrary Gate Standee QR - $libraryName',
      author: 'JodoLibrary',
    );

    final primary = PdfColor.fromInt(0xFF0F4DD2);
    final emerald = PdfColor.fromInt(0xFF10B981);
    final slate900 = PdfColor.fromInt(0xFF0F172A);
    final slate600 = PdfColor.fromInt(0xFF475569);
    final slate200 = PdfColor.fromInt(0xFFE2E8F0);
    final indigoSoft = PdfColor.fromInt(0xFFEEF3FF);
    final emeraldSoft = PdfColor.fromInt(0xFFECFDF5);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(26),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(18),
              border: pw.Border.all(color: primary, width: 2.2),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                // Top Brand Header
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  decoration: pw.BoxDecoration(
                    color: primary,
                    borderRadius: pw.BorderRadius.circular(14),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'JODOLIBRARY ATTENDANCE STANDEE',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.8,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        libraryName.trim().isEmpty ? 'Study Library' : libraryName.trim(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 22,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (libraryAddress != null && libraryAddress.trim().isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text(
                          libraryAddress.trim(),
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            color: PdfColor.fromInt(0xFFDBEAFE),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                pw.SizedBox(height: 22),

                pw.Text(
                  'SCAN TO CHECK IN & TRACK STUDY HOURS',
                  style: pw.TextStyle(
                    color: slate900,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'Open JodoLibrary App -> Home -> Scan Attendance QR',
                  style: pw.TextStyle(
                    color: slate600,
                    fontSize: 11.5,
                  ),
                ),

                pw.SizedBox(height: 22),

                // High-Resolution Vector QR Card
                pw.Container(
                  padding: const pw.EdgeInsets.all(20),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(18),
                    border: pw.Border.all(color: slate200, width: 1.8),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrPayload.trim(),
                    width: 240,
                    height: 240,
                    color: slate900,
                  ),
                ),

                pw.SizedBox(height: 22),

                // 3-Step Instructions
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(16),
                  decoration: pw.BoxDecoration(
                    color: indigoSoft,
                    borderRadius: pw.BorderRadius.circular(12),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _stepLine('1. Arrive at Library:', 'Scan this standee at the gate to start your daily study timer.', slate900, slate600),
                      pw.SizedBox(height: 8),
                      _stepLine('2. Track Productivity:', 'Log daily hours, Present/Half-Day status & study streaks automatically.', slate900, slate600),
                      pw.SizedBox(height: 8),
                      _stepLine('3. Break or Exit:', 'Tap Punch Out in the app or scan again before leaving.', slate900, slate600),
                    ],
                  ),
                ),

                pw.Spacer(),

                // Footer Verification Pill
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: pw.BoxDecoration(
                    color: emeraldSoft,
                    borderRadius: pw.BorderRadius.circular(10),
                    border: pw.Border.all(color: emerald, width: 0.8),
                  ),
                  child: pw.Text(
                    'Cryptographically Signed Standee QR  |  GPS Geofence Protected (Anti-Proxy)  |  Print Once, Works Daily',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      color: PdfColor.fromInt(0xFF065F46),
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _stepLine(
    String boldPrefix,
    String text,
    PdfColor titleColor,
    PdfColor bodyColor,
  ) {
    return pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(
            text: '$boldPrefix ',
            style: pw.TextStyle(
              color: titleColor,
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.TextSpan(
            text: text,
            style: pw.TextStyle(
              color: bodyColor,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> printStandeePoster({
    required String libraryName,
    required String qrPayload,
    String? libraryAddress,
  }) async {
    final bytes = await buildStandeePosterPdf(
      libraryName: libraryName,
      qrPayload: qrPayload,
      libraryAddress: libraryAddress,
    );
    await Printing.layoutPdf(
      name: 'JodoLibrary_Standee_QR.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> shareStandeePoster({
    required String libraryName,
    required String qrPayload,
    String? libraryAddress,
  }) async {
    final bytes = await buildStandeePosterPdf(
      libraryName: libraryName,
      qrPayload: qrPayload,
      libraryAddress: libraryAddress,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'JodoLibrary_Standee_QR.pdf',
    );
  }
}
