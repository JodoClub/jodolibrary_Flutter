import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/student_invoice.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/receipt_pdf_service.dart';
import '../utils/safe_url.dart';

/// Opens the list of student invoices and payment history receipts in a modal bottom sheet.
Future<void> showStudentInvoicesModal(
  BuildContext context, {
  String? highlightInvoiceId,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _StudentInvoicesSheet(highlightInvoiceId: highlightInvoiceId),
  );
}

class _StudentInvoicesSheet extends StatefulWidget {
  final String? highlightInvoiceId;
  const _StudentInvoicesSheet({this.highlightInvoiceId});

  @override
  State<_StudentInvoicesSheet> createState() => _StudentInvoicesSheetState();
}

class _StudentInvoicesSheetState extends State<_StudentInvoicesSheet> {
  bool _isLoading = true;
  String? _error;
  List<StudentInvoiceItem> _invoices = [];
  String _filter = 'ALL'; // ALL | DUE | PAID

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService.getStudentInvoices();
      if (!mounted) return;
      if (res.success && res.data != null) {
        setState(() {
          _invoices = res.data!.map(StudentInvoiceItem.fromJson).toList();
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res.message ?? 'Failed to load invoices';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Network error loading invoices';
        _isLoading = false;
      });
    }
  }

  List<StudentInvoiceItem> get _filteredInvoices {
    if (_filter == 'DUE') {
      return _invoices.where((i) => i.isDue).toList();
    }
    if (_filter == 'PAID') {
      return _invoices.where((i) => i.isPaid).toList();
    }
    return _invoices;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Drag handle
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: AppColors.slate300,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Invoices & Receipts',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          'Payment history & official billing records',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.slate500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _buildFilterChip('ALL', 'All Invoices (${_invoices.length})'),
                const SizedBox(width: 8),
                _buildFilterChip('DUE', 'Due / Pending (${_invoices.where((i) => i.isDue).length})'),
                const SizedBox(width: 8),
                _buildFilterChip('PAID', 'Paid (${_invoices.where((i) => i.isPaid).length})'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.slate200),

          // Content body
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _error != null
                    ? _buildErrorView()
                    : _filteredInvoices.isEmpty
                        ? _buildEmptyView()
                        : _buildInvoiceListView(),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSel = _filter == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
          color: isSel ? Colors.white : AppColors.slate700,
        ),
      ),
      selected: isSel,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.slate100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      onSelected: (_) => setState(() => _filter = key),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.rose500),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Error loading invoices',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.slate800),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadInvoices,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.slate100,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.receipt_outlined, size: 42, color: AppColors.slate400),
            ),
            const SizedBox(height: 16),
            Text(
              _filter == 'ALL'
                  ? 'No invoices generated yet'
                  : (_filter == 'DUE' ? 'No pending due invoices' : 'No paid receipts found'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.slate800),
            ),
            const SizedBox(height: 6),
            const Text(
              'When the library owner records your membership plan or renewal, official invoices will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.slate500, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvoiceListView() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
      itemCount: _filteredInvoices.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, idx) {
        final item = _filteredInvoices[idx];
        final isHighlighted = widget.highlightInvoiceId == item.id;

        return InkWell(
          onTap: () => showStudentInvoiceDetailModal(
            context,
            invoiceId: item.id,
            invoiceNumber: item.invoiceNumber,
          ),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isHighlighted ? AppColors.orange50 : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isHighlighted ? AppColors.orange500 : AppColors.slate200,
                width: isHighlighted ? 1.8 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.description_outlined, size: 16, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Text(
                          item.invoiceNumber,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate900,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: item.statusBgColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.statusLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: item.statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate900,
                  ),
                ),
                if (item.formattedDate.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.event_outlined, size: 13, color: AppColors.slate400),
                      const SizedBox(width: 4),
                      Text(
                        'Date: ${item.formattedDate}',
                        style: const TextStyle(fontSize: 11, color: AppColors.slate500, fontWeight: FontWeight.w600),
                      ),
                      if (item.formattedDueDate.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        const Icon(Icons.timer_outlined, size: 13, color: AppColors.orange500),
                        const SizedBox(width: 4),
                        Text(
                          'Due: ${item.formattedDueDate}',
                          style: const TextStyle(fontSize: 11, color: AppColors.orange600, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.slate100),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TOTAL BILLED',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.slate400),
                        ),
                        Text(
                          item.formattedAmountDue,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.slate900),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Text(
                          'PAID',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.slate400),
                        ),
                        Text(
                          item.formattedAmountPaid,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.emerald700),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'BALANCE',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.slate400),
                        ),
                        Text(
                          item.formattedBalance,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: item.balance > 0 ? AppColors.orange600 : AppColors.slate600,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: const [
                        Text(
                          'Receipt',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.primary),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Detailed digital tax receipt & invoice dialog with itemized breakdown and UPI pay option.
Future<void> showStudentInvoiceDetailModal(
  BuildContext context, {
  required String invoiceId,
  String? invoiceNumber,
}) {
  return showDialog(
    context: context,
    builder: (ctx) => _StudentInvoiceDetailDialog(
      invoiceId: invoiceId,
      invoiceNumber: invoiceNumber,
    ),
  );
}

class _StudentInvoiceDetailDialog extends StatefulWidget {
  final String invoiceId;
  final String? invoiceNumber;

  const _StudentInvoiceDetailDialog({
    required this.invoiceId,
    this.invoiceNumber,
  });

  @override
  State<_StudentInvoiceDetailDialog> createState() => _StudentInvoiceDetailDialogState();
}

class _StudentInvoiceDetailDialogState extends State<_StudentInvoiceDetailDialog> {
  bool _isLoading = true;
  String? _error;
  StudentInvoiceDetail? _detail;
  Uint8List? _qrBytes;
  bool _isLoadingQr = false;

  @override
  void initState() {
    super.initState();
    _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService.getStudentInvoiceDetail(widget.invoiceId);
      if (!mounted) return;
      if (res.success && res.data != null) {
        final detail = StudentInvoiceDetail.fromJson(res.data!);
        setState(() {
          _detail = detail;
          _isLoading = false;
        });

        // If balance is outstanding and status != PAID, try loading owner's dynamic UPI QR code
        if (detail.balance > 0 && detail.status != 'PAID') {
          _fetchQrImage();
        }
      } else {
        setState(() {
          _error = res.message ?? 'Failed to load invoice receipt';
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Network error fetching invoice details';
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchQrImage() async {
    setState(() => _isLoadingQr = true);
    try {
      final qrRes = await ApiService.getInvoiceUpiQrBytes(widget.invoiceId);
      if (!mounted) return;
      setState(() {
        _isLoadingQr = false;
        if (qrRes.success && qrRes.data != null) {
          _qrBytes = qrRes.data;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingQr = false);
    }
  }

  Future<void> _payViaUpiApp(String? upiUri) async {
    if (upiUri == null || upiUri.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('UPI intent link not available for this invoice.')),
      );
      return;
    }
    final uri = SafeUrl.parseLaunchable(upiUri);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open UPI app on this device. Please scan the QR code.')),
        );
      }
    }
  }

  Future<void> _downloadReceiptPdf(StudentInvoiceDetail detail) async {
    try {
      await ReceiptPdfService.printOrSavePdf(FeeReceiptData.fromStudentInvoice(detail));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open PDF save/print dialog on this device')),
        );
      }
    }
  }

  Future<void> _shareReceiptPdf(StudentInvoiceDetail detail) async {
    try {
      await ReceiptPdfService.sharePdf(FeeReceiptData.fromStudentInvoice(detail));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share PDF on this device')),
        );
      }
    }
  }

  Future<void> _shareReceiptOnWhatsApp(StudentInvoiceDetail detail) async {
    final receipt = FeeReceiptData.fromStudentInvoice(detail);
    final ok = await ReceiptPdfService.launchWhatsAppReceipt(receipt, targetStudentPhone: false);
    if (!ok && mounted) {
      _copyToClipboard(ReceiptPdfService.buildWhatsAppReceiptText(receipt), 'Receipt summary');
    }
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: _isLoading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                )
              : _error != null
                  ? _buildErrorContent()
                  : _buildReceiptContent(),
        ),
      ),
    );
  }

  Widget _buildErrorContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.rose500),
        const SizedBox(height: 12),
        Text(
          _error ?? 'Error loading receipt',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.slate800),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: _fetchDetail,
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              child: const Text('Retry'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReceiptContent() {
    final detail = _detail!;
    final isPaid = detail.isPaid;
    final isPartial = detail.status == 'PARTIALLY_PAID' || (detail.amountPaid > 0 && detail.balance > 0.01);
    final statusColor = isPaid ? AppColors.emerald700 : (isPartial ? AppColors.amber800 : AppColors.orange600);
    final statusBg = isPaid ? AppColors.emerald50 : (isPartial ? AppColors.amber50 : AppColors.orange50);
    final statusLabel = isPaid ? 'PAID' : (isPartial ? 'PARTIALLY PAID' : 'DUE');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top branding & close button
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.indigo950,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'JodoLibrary',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Official Receipt',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate500,
                  ),
                ),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.slate500),
              onPressed: () => Navigator.pop(context),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Library & Invoice Header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.slate50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                detail.libraryName,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.slate900,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        detail.invoiceNumber,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => _copyToClipboard(detail.invoiceNumber, 'Invoice Number'),
                        child: const Icon(Icons.copy_rounded, size: 13, color: AppColors.primary),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Metadata grid (Date, Student Name, Due Date)
        Row(
          children: [
            Expanded(
              child: _buildMetaTile('Date Issued', detail.formattedDate.isNotEmpty ? detail.formattedDate : '--'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildMetaTile('Student', detail.studentName),
            ),
          ],
        ),
        if (detail.formattedDueDate.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildMetaTile('Due Date', detail.formattedDueDate),
              ),
              if (detail.studentPhone.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetaTile('Mobile', detail.studentPhone),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 14),

        // Itemized breakdown table
        const Text(
          'PAYMENT BREAKDOWN',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.slate400, letterSpacing: 0.8),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      detail.title,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate800),
                    ),
                  ),
                  Text(
                    '₹${detail.amountDue.toInt()}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate900),
                  ),
                ],
              ),
              const Divider(height: 16, color: AppColors.slate100),
              _buildTableRow('Amount Paid', '₹${detail.amountPaid.toInt()}', isPaid ? AppColors.emerald700 : AppColors.slate700),
              const SizedBox(height: 4),
              _buildTableRow('Outstanding Balance', '₹${detail.balance.toInt()}', detail.balance > 0 ? AppColors.orange600 : AppColors.slate700, isBold: true),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Outstanding balance UPI payment section
        if (detail.balance > 0 && detail.status != 'PAID') ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.orange50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.orange200),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.qr_code_2_rounded, size: 16, color: AppColors.orange600),
                    const SizedBox(width: 6),
                    Text(
                      'Pay Balance ₹${detail.balance.toInt()} via UPI',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: AppColors.orange600),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_isLoadingQr)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                  )
                else if (_qrBytes != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: Image.memory(_qrBytes!, width: 160, height: 160, fit: BoxFit.contain),
                  ),
                if (detail.upiId != null && detail.upiId!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'UPI: ${detail.upiId}',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.indigo950),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => _copyToClipboard(detail.upiId!, 'UPI ID'),
                        child: const Icon(Icons.copy_rounded, size: 13, color: AppColors.primary),
                      ),
                    ],
                  ),
                ],
                if (detail.dynamicUpiUri != null && detail.dynamicUpiUri!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _payViaUpiApp(detail.dynamicUpiUri),
                      icon: const Icon(Icons.account_balance_wallet_rounded, size: 15),
                      label: Text('Open UPI App to Pay ₹${detail.balance.toInt()}'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.orange500,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Action Buttons (PDF Save/Share + WhatsApp + Done)
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _downloadReceiptPdf(detail),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
                label: const Text('Save PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.indigo950,
                  side: const BorderSide(color: AppColors.slate300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _shareReceiptPdf(detail),
                icon: const Icon(Icons.share_rounded, size: 15),
                label: const Text('Share PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _shareReceiptOnWhatsApp(detail),
                icon: const Icon(Icons.chat_rounded, size: 15, color: AppColors.emerald700),
                label: const Text(
                  'WhatsApp',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.emerald700),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.emerald200),
                  backgroundColor: AppColors.emerald50,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Copy Receipt Summary',
              onPressed: () {
                final receipt = FeeReceiptData.fromStudentInvoice(detail);
                _copyToClipboard(ReceiptPdfService.buildWhatsAppReceiptText(receipt), 'Receipt summary');
              },
              icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.slate600),
            ),
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.slate700,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetaTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.slate100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.slate400),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.slate800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildTableRow(String title, String value, Color valueColor, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
            color: isBold ? AppColors.slate900 : AppColors.slate600,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
