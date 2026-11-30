import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'custom_button.dart';
import 'qr_code_widget.dart';

String? resolvePaymentImageUrl(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final trimmed = raw.trim();
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('/')) {
    final host = ApiConfig.baseUrl.replaceAll('/api/v1', '');
    return '$host$trimmed';
  }
  return trimmed;
}

class OwnerPaymentProfileCard extends StatelessWidget {
  final Map<String, dynamic>? paymentProfile;
  final bool loading;
  final VoidCallback onConfigureTap;

  const OwnerPaymentProfileCard({
    super.key,
    required this.paymentProfile,
    required this.loading,
    required this.onConfigureTap,
  });

  @override
  Widget build(BuildContext context) {
    final upiId = paymentProfile?['upiId']?.toString().trim() ?? '';
    final payeeName = paymentProfile?['payeeName']?.toString().trim() ?? '';
    final qrUrl = resolvePaymentImageUrl(paymentProfile?['customQrImageUrl']?.toString());
    final hasAny = upiId.isNotEmpty || (qrUrl != null && qrUrl.isNotEmpty);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OWNER UPI & QR PROFILE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate400,
                        letterSpacing: 1,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Direct Student Payments',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate900,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: loading ? null : onConfigureTap,
                icon: Icon(
                  hasAny ? Icons.edit_rounded : Icons.add_circle_outline_rounded,
                  size: 16,
                  color: AppColors.orange500,
                ),
                label: Text(
                  hasAny ? 'Edit UPI / QR' : 'Setup UPI / QR',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: AppColors.orange500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(child: CircularProgressIndicator(color: AppColors.orange500)),
            )
          else if (!hasAny)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.amber50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.amber500.withValues(alpha: 0.3)),
              ),
              child: const Text(
                'Add your UPI ID and/or upload your payment QR code so enrolled students can pay their monthly fees directly to you.',
                style: TextStyle(fontSize: 12, color: AppColors.slate700, height: 1.4),
              ),
            )
          else
            Row(
              children: [
                if (qrUrl != null && qrUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      qrUrl,
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 72,
                        height: 72,
                        color: AppColors.slate100,
                        alignment: Alignment.center,
                        child: const Icon(Icons.qr_code_2_rounded, color: AppColors.slate400, size: 32),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.indigo50,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.qr_code_rounded, color: AppColors.indigo600, size: 30),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (upiId.isNotEmpty)
                        Text(
                          upiId,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate900,
                          ),
                        )
                      else
                        const Text(
                          'Uploaded QR Code Active',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.emerald700,
                          ),
                        ),
                      if (payeeName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Payee: $payeeName',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.slate600),
                        ),
                      ],
                      const SizedBox(height: 4),
                      const Text(
                        'Visible only to your enrolled students',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.emerald600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

Future<void> showOwnerPaymentProfileModal(
  BuildContext context, {
  required Map<String, dynamic>? initialProfile,
  required String defaultPayeeName,
  required VoidCallback onSaved,
}) async {
  final upiCtrl = TextEditingController(text: initialProfile?['upiId']?.toString() ?? '');
  final payeeCtrl = TextEditingController(
    text: (initialProfile?['payeeName']?.toString().trim().isNotEmpty ?? false)
        ? initialProfile!['payeeName'].toString()
        : defaultPayeeName,
  );
  String? customQrUrl = initialProfile?['customQrImageUrl']?.toString();
  bool uploadingQr = false;
  bool saving = false;
  String? errorMsg;
  final picker = ImagePicker();

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        Future<void> pickAndUploadQr(ImageSource source) async {
          try {
            final picked = await picker.pickImage(source: source, imageQuality: 88, maxWidth: 1200);
            if (picked == null) return;
            setModalState(() {
              uploadingQr = true;
              errorMsg = null;
            });
            final res = await ApiService.uploadOwnerPaymentQr(File(picked.path));
            if (!ctx.mounted) return;
            setModalState(() {
              uploadingQr = false;
              if (res.success && res.data != null) {
                customQrUrl = res.data;
              } else {
                errorMsg = res.message ?? 'Could not upload QR image';
              }
            });
          } catch (_) {
            if (ctx.mounted) {
              setModalState(() {
                uploadingQr = false;
                errorMsg = 'Failed to pick QR image';
              });
            }
          }
        }

        Future<void> save() async {
          final upi = upiCtrl.text.trim();
          final payee = payeeCtrl.text.trim();
          final qr = customQrUrl?.trim() ?? '';
          if (upi.isEmpty && qr.isEmpty) {
            setModalState(() => errorMsg = 'Enter a UPI ID or upload a payment QR code image.');
            return;
          }
          if (upi.isNotEmpty && !RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$').hasMatch(upi)) {
            setModalState(() => errorMsg = 'Enter a valid UPI ID (e.g. name@okaxis)');
            return;
          }
          setModalState(() {
            saving = true;
            errorMsg = null;
          });
          final res = await ApiService.updateOwnerPaymentProfile(
            upiId: upi,
            payeeName: payee.isNotEmpty ? payee : defaultPayeeName,
            customQrImageUrl: qr.isNotEmpty ? qr : null,
          );
          if (!ctx.mounted) return;
          setModalState(() => saving = false);
          if (res.success) {
            onSaved();
            Navigator.of(ctx).pop();
          } else {
            setModalState(() => errorMsg = res.message ?? 'Failed to save payment settings');
          }
        }

        final resolvedQr = resolvePaymentImageUrl(customQrUrl);

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Owner Payment Profile',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.slate900),
                      ),
                    ),
                    IconButton(
                      onPressed: (saving || uploadingQr) ? null : () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Text(
                  'Shown only to students currently enrolled in your library.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.slate500),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: upiCtrl,
                  decoration: InputDecoration(
                    labelText: 'UPI ID (e.g. yourname@okicici)',
                    filled: true,
                    fillColor: AppColors.slate50,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: payeeCtrl,
                  decoration: InputDecoration(
                    labelText: 'Payee / Account Holder Name',
                    filled: true,
                    fillColor: AppColors.slate50,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'UPLOAD PAYMENT QR CODE (PHONEPE / GPAY / PAYTM)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: AppColors.slate500,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.slate50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Column(
                    children: [
                      if (uploadingQr)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: CircularProgressIndicator(color: AppColors.orange500),
                        )
                      else if (resolvedQr != null && resolvedQr.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(resolvedQr, height: 150, fit: BoxFit.contain),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () => setModalState(() => customQrUrl = null),
                          icon: const Icon(Icons.delete_outline, size: 16, color: AppColors.rose600),
                          label: const Text('Remove QR Image', style: TextStyle(color: AppColors.rose600, fontSize: 11)),
                        ),
                      ] else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'No custom QR uploaded yet',
                            style: TextStyle(fontSize: 12, color: AppColors.slate500),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: uploadingQr ? null : () => pickAndUploadQr(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_outlined, size: 16),
                              label: const Text('Gallery', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: uploadingQr ? null : () => pickAndUploadQr(ImageSource.camera),
                              icon: const Icon(Icons.camera_alt_outlined, size: 16),
                              label: const Text('Camera', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(errorMsg!, style: const TextStyle(color: AppColors.rose600, fontSize: 12, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 16),
                CustomButton(
                  label: saving ? 'Saving...' : 'Save Payment Settings',
                  onPressed: (saving || uploadingQr) ? null : save,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class OwnerPendingPaymentRequestsCard extends StatelessWidget {
  final List<Map<String, dynamic>> requests;
  final bool loading;
  final Future<void> Function(String requestId) onApprove;
  final Future<void> Function(String requestId, String? reason) onReject;
  final VoidCallback onRefresh;

  const OwnerPendingPaymentRequestsCard({
    super.key,
    required this.requests,
    required this.loading,
    required this.onApprove,
    required this.onReject,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final pending = requests.where((r) => (r['status']?.toString() ?? '') == 'PENDING').toList();
    if (pending.isEmpty && !loading) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.orange400.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text(
                    'PAYMENT APPROVALS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: AppColors.orange600,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (pending.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.orange500,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${pending.length} Pending',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                    ),
                ],
              ),
              IconButton(
                onPressed: loading ? null : onRefresh,
                icon: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.orange500),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18, color: AppColors.slate500),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...pending.map((req) {
            final id = req['id']?.toString() ?? '';
            final name = req['studentName']?.toString() ?? 'Student';
            final seat = req['seatLabel']?.toString() ?? 'Desk';
            final amount = (req['amount'] as num?)?.toInt() ?? 0;
            final mode = req['paymentMode']?.toString() ?? 'UPI';
            final note = req['referenceNote']?.toString() ?? '';

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '$name · $seat',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: mode == 'UPI' ? AppColors.indigo50 : AppColors.emerald50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '₹$amount · $mode',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: mode == 'UPI' ? AppColors.indigo800 : AppColors.emerald700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Ref / Note: $note', style: const TextStyle(fontSize: 11, color: AppColors.slate600)),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final reason = await _promptRejectReason(context);
                            if (reason != null) {
                              await onReject(id, reason);
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.rose600,
                            side: const BorderSide(color: AppColors.rose200),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Reject', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: () => onApprove(id),
                          icon: const Icon(Icons.check_circle_outline, size: 16),
                          label: const Text('Accept & Mark Paid', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.emerald600,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<String?> _promptRejectReason(BuildContext context) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reject Payment Request?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'Reason (e.g. Payment not received yet)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.rose600, foregroundColor: Colors.white),
            child: const Text('Reject & Notify'),
          ),
        ],
      ),
    );
  }
}

class StudentOwnerPaymentCard extends StatelessWidget {
  final Map<String, dynamic>? ownerPaymentProfile;
  final List<Map<String, dynamic>> paymentRequests;
  final num defaultAmount;
  final VoidCallback onOpenSubmitPayment;
  final VoidCallback? onOpenInvoices;

  const StudentOwnerPaymentCard({
    super.key,
    required this.ownerPaymentProfile,
    required this.paymentRequests,
    required this.defaultAmount,
    required this.onOpenSubmitPayment,
    this.onOpenInvoices,
  });

  @override
  Widget build(BuildContext context) {
    final upiId = ownerPaymentProfile?['upiId']?.toString().trim() ?? '';
    final payeeName = ownerPaymentProfile?['payeeName']?.toString().trim() ?? '';
    final qrUrl = resolvePaymentImageUrl(ownerPaymentProfile?['customQrImageUrl']?.toString());
    final genericUri = ownerPaymentProfile?['genericUpiUri']?.toString();
    final latest = paymentRequests.isNotEmpty ? paymentRequests.first : null;
    final latestStatus = (latest?['status']?.toString() ?? '').toUpperCase();
    final latestAmount = (latest?['amount'] as num?)?.toInt() ?? 0;
    final latestMode = latest?['paymentMode']?.toString() ?? '';
    final rejectReason = latest?['rejectionReason']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DIRECT FEE PAYMENT',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: AppColors.slate400,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Pay Your Library Owner (UPI / Cash)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.slate900),
              ),
              if (onOpenInvoices != null)
                InkWell(
                  onTap: onOpenInvoices,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.receipt_long_rounded, size: 14, color: AppColors.primary),
                        SizedBox(width: 4),
                        Text(
                          'Invoices',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          if ((qrUrl != null && qrUrl.isNotEmpty) || upiId.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                children: [
                  if (qrUrl != null && qrUrl.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(
                        qrUrl,
                        height: 170,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    )
                  else if (genericUri != null && genericUri.isNotEmpty)
                    QRCodeGraphic(data: genericUri, size: 160),
                  if (upiId.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            upiId,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.indigo950),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: upiId));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Owner UPI ID copied')),
                            );
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.copy_rounded, size: 16, color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (payeeName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text('Payee: $payeeName', style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Owner has not uploaded UPI QR yet. You can pay via Cash at the library desk and submit confirmation below.',
                style: TextStyle(fontSize: 11.5, color: AppColors.slate600),
              ),
            ),
            const SizedBox(height: 12),
          ],

          if (latest != null) ...[
            if (latestStatus == 'PENDING')
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.amber50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.amber500.withValues(alpha: 0.35)),
                ),
                child: Text(
                  '⏳ Sent ₹$latestAmount ($latestMode) — Waiting for owner approval.',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate800),
                ),
              )
            else if (latestStatus == 'REJECTED')
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.rose50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.rose200),
                ),
                child: Text(
                  '❌ Owner rejected your ₹$latestAmount $latestMode payment${rejectReason.isNotEmpty ? ' ($rejectReason)' : ''}. Please contact the owner or send again once payment is done.',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.rose700, height: 1.35),
                ),
              )
            else if (latestStatus == 'APPROVED')
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.emerald50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.emerald200),
                ),
                child: Text(
                  '✅ Last ₹$latestAmount $latestMode payment approved by owner & added to receipts.',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.emerald700),
                ),
              ),
          ],

          CustomButton(
            label: latestStatus == 'REJECTED'
                ? 'Send Payment Again (UPI / Cash)'
                : 'Send Paid Amount (UPI / Cash)',
            onPressed: onOpenSubmitPayment,
          ),
          if (onOpenInvoices != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onOpenInvoices,
                icon: const Icon(Icons.receipt_long_rounded, size: 16),
                label: const Text('View Invoices & Receipts'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showStudentSubmitPaymentModal(
  BuildContext context, {
  required num defaultAmount,
  required VoidCallback onSubmitted,
}) async {
  final amountCtrl = TextEditingController(
    text: defaultAmount > 0 ? defaultAmount.toInt().toString() : '',
  );
  final noteCtrl = TextEditingController();
  String mode = 'UPI';
  bool submitting = false;
  String? errorMsg;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        Future<void> submit() async {
          final amt = num.tryParse(amountCtrl.text.trim());
          if (amt == null || amt <= 0) {
            setModalState(() => errorMsg = 'Enter a valid paid amount');
            return;
          }
          setModalState(() {
            submitting = true;
            errorMsg = null;
          });
          final res = await ApiService.submitStudentPaymentRequest(
            amount: amt,
            paymentMode: mode,
            referenceNote: noteCtrl.text.trim(),
          );
          if (!ctx.mounted) return;
          setModalState(() => submitting = false);
          if (res.success) {
            onSubmitted();
            Navigator.of(ctx).pop();
          } else {
            setModalState(() => errorMsg = res.message ?? 'Could not submit payment request');
          }
        }

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Notify Owner of Payment',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.slate900),
                      ),
                    ),
                    IconButton(
                      onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Text(
                  'Enter the amount paid by UPI or Cash. Owner will verify and mark your monthly status PAID.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.35),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Paid via UPI'),
                        selected: mode == 'UPI',
                        onSelected: (_) => setModalState(() => mode = 'UPI'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Paid via Cash'),
                        selected: mode == 'CASH',
                        onSelected: (_) => setModalState(() => mode = 'CASH'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Paid Amount (₹)',
                    filled: true,
                    fillColor: AppColors.slate50,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: mode == 'UPI' ? 'UPI Transaction Ref / Note (Optional)' : 'Note (Optional)',
                    filled: true,
                    fillColor: AppColors.slate50,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(errorMsg!, style: const TextStyle(color: AppColors.rose600, fontSize: 12, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 16),
                CustomButton(
                  label: submitting ? 'Sending...' : 'Send to Library Owner',
                  onPressed: submitting ? null : submit,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
