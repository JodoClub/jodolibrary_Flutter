import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../utils/receipt_pdf_service.dart';

/// Opens a formatted Digital Fee Receipt sheet with PDF Save/Print, PDF Share, and 1-Tap WhatsApp actions.
Future<void> showDigitalReceiptPreviewSheet(
  BuildContext context, {
  required FeeReceiptData receipt,
  bool targetStudentOnWhatsApp = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _DigitalReceiptPreviewSheet(
      receipt: receipt,
      targetStudentOnWhatsApp: targetStudentOnWhatsApp,
    ),
  );
}

class _DigitalReceiptPreviewSheet extends StatefulWidget {
  final FeeReceiptData receipt;
  final bool targetStudentOnWhatsApp;

  const _DigitalReceiptPreviewSheet({
    required this.receipt,
    required this.targetStudentOnWhatsApp,
  });

  @override
  State<_DigitalReceiptPreviewSheet> createState() => _DigitalReceiptPreviewSheetState();
}

class _DigitalReceiptPreviewSheetState extends State<_DigitalReceiptPreviewSheet> {
  bool _busy = false;

  Future<void> _handleDownloadPdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ReceiptPdfService.printOrSavePdf(widget.receipt);
    } catch (_) {
      if (mounted) {
        _showToast('Could not open PDF print/save dialog on this device');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleSharePdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ReceiptPdfService.sharePdf(widget.receipt);
    } catch (_) {
      if (mounted) {
        _showToast('Could not share PDF on this device');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleWhatsApp() async {
    final launched = await ReceiptPdfService.launchWhatsAppReceipt(
      widget.receipt,
      targetStudentPhone: widget.targetStudentOnWhatsApp,
    );
    if (!launched && mounted) {
      await Clipboard.setData(
        ClipboardData(text: ReceiptPdfService.buildWhatsAppReceiptText(widget.receipt)),
      );
      _showToast('WhatsApp not available — receipt copied to clipboard');
    }
  }

  Future<void> _copySummary() async {
    await Clipboard.setData(
      ClipboardData(text: ReceiptPdfService.buildWhatsAppReceiptText(widget.receipt)),
    );
    if (mounted) _showToast('Receipt summary copied to clipboard');
  }

  void _showToast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.indigo950,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.receipt;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.slate300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Official Fee Receipt',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.slate900),
                  ),
                ),
                IconButton(
                  onPressed: _copySummary,
                  tooltip: 'Copy summary',
                  icon: const Icon(Icons.copy_rounded, size: 19, color: AppColors.slate600),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Branded Digital Receipt Card
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: AppColors.indigo950,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'JODOLIBRARY RECEIPT',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.indigo200,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                r.libraryName,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${r.receiptNumber} · ${r.receiptDate}',
                                style: const TextStyle(fontSize: 11, color: AppColors.indigo100),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: r.isPaid ? AppColors.emerald50 : AppColors.orange50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            r.statusLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: r.isPaid ? AppColors.emerald700 : AppColors.orange600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _rowItem('Student', r.studentName, isBold: true),
                        if (r.seatLabel != null && r.seatLabel!.trim().isNotEmpty)
                          _rowItem('Desk / Seat', r.seatLabel!),
                        if (r.studentPhone != null && r.studentPhone!.trim().isNotEmpty)
                          _rowItem('Phone', r.studentPhone!),
                        _rowItem('Plan', r.planTitle),
                        _rowItem('Payment Mode', r.paymentMode),
                        const Divider(height: 18, color: AppColors.slate200),
                        if (r.discountAmount > 0) ...[
                          _rowItem('Original Fee', '₹${r.originalAmount.toInt()}'),
                          _rowItem('Concession / Discount', '- ₹${r.discountAmount.toInt()}', valueColor: AppColors.emerald700),
                        ],
                        _rowItem(
                          'Amount Paid',
                          '₹${r.amountPaid.toInt()}',
                          isBold: true,
                          valueColor: AppColors.emerald700,
                        ),
                        if (r.balanceDue > 0)
                          _rowItem(
                            'Balance Due',
                            '₹${r.balanceDue.toInt()}',
                            isBold: true,
                            valueColor: AppColors.orange600,
                          ),
                        if (r.remarks != null && r.remarks!.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Remarks: ${r.remarks}',
                            style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.slate500),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // PDF Save/Print + Share PDF
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _handleDownloadPdf,
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                    label: const Text('Save / Print PDF', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.indigo950,
                      side: const BorderSide(color: AppColors.slate300),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _handleSharePdf,
                    icon: const Icon(Icons.share_rounded, size: 17),
                    label: const Text('Share PDF', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _busy ? null : _handleWhatsApp,
              icon: const Icon(Icons.chat_rounded, size: 18),
              label: Text(
                widget.targetStudentOnWhatsApp ? 'Send Receipt on WhatsApp' : 'Share Receipt on WhatsApp',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.emerald600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rowItem(String label, String value, {bool isBold = false, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate500),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: isBold ? 13.5 : 12.5,
                fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
                color: valueColor ?? AppColors.slate900,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
