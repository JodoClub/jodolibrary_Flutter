import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Represents a single student invoice summary from `GET /api/v1/student/invoices`.
class StudentInvoiceItem {
  final String id;
  final String invoiceNumber;
  final String title;
  final double amountDue;
  final double amountPaid;
  final double balance;
  final String currency;
  final String status;
  final String? dueDate;
  final String? createdAt;

  const StudentInvoiceItem({
    required this.id,
    required this.invoiceNumber,
    required this.title,
    required this.amountDue,
    required this.amountPaid,
    required this.balance,
    this.currency = 'INR',
    required this.status,
    this.dueDate,
    this.createdAt,
  });

  static double _parseAmount(dynamic raw, {double fallback = 0.0}) {
    if (raw == null) return fallback;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim()) ?? fallback;
  }

  factory StudentInvoiceItem.fromJson(Map<String, dynamic> json) {
    return StudentInvoiceItem(
      id: (json['id'] ?? '').toString(),
      invoiceNumber: (json['invoiceNumber'] ?? json['invoice_number'] ?? 'INV-NEW').toString(),
      title: (json['title'] ?? 'Library Membership Fee').toString(),
      amountDue: _parseAmount(json['amountDue'] ?? json['amount_due']),
      amountPaid: _parseAmount(json['amountPaid'] ?? json['amount_paid']),
      balance: _parseAmount(json['balance']),
      currency: (json['currency'] ?? 'INR').toString(),
      status: (json['status'] ?? 'ISSUED').toString().toUpperCase(),
      dueDate: json['dueDate']?.toString() ?? json['due_date']?.toString(),
      createdAt: json['createdAt']?.toString() ?? json['created_at']?.toString(),
    );
  }

  bool get isPaid => status == 'PAID' || balance <= 0.01;
  bool get isPartial => status == 'PARTIALLY_PAID' || (amountPaid > 0 && balance > 0.01);
  bool get isDue => !isPaid;

  String get statusLabel {
    if (isPaid) return 'PAID';
    if (isPartial) return 'PARTIALLY PAID';
    if (status == 'CANCELLED') return 'CANCELLED';
    return 'DUE';
  }

  Color get statusColor {
    if (isPaid) return AppColors.emerald700;
    if (isPartial) return AppColors.amber800;
    if (status == 'CANCELLED') return AppColors.slate500;
    return AppColors.orange600;
  }

  Color get statusBgColor {
    if (isPaid) return AppColors.emerald50;
    if (isPartial) return AppColors.amber50;
    if (status == 'CANCELLED') return AppColors.slate100;
    return AppColors.orange50;
  }

  String get formattedAmountDue => '₹${amountDue.toInt()}';
  String get formattedAmountPaid => '₹${amountPaid.toInt()}';
  String get formattedBalance => '₹${balance.toInt()}';

  String get formattedDate {
    if (createdAt == null || createdAt!.isEmpty) return '';
    try {
      final dt = DateTime.parse(createdAt!).toLocal();
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return createdAt!.split('T').first;
    }
  }

  String get formattedDueDate {
    if (dueDate == null || dueDate!.isEmpty) return '';
    try {
      final dt = DateTime.parse(dueDate!).toLocal();
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return dueDate!;
    }
  }
}

/// Detailed invoice response from `GET /api/v1/student/invoices/{invoiceId}`.
class StudentInvoiceDetail {
  final String id;
  final String invoiceNumber;
  final String libraryId;
  final String libraryName;
  final String studentName;
  final String studentPhone;
  final String membershipId;
  final String title;
  final double amountDue;
  final double amountPaid;
  final double balance;
  final String currency;
  final String status;
  final String? dueDate;
  final String? notes;
  final String? createdAt;
  final String? dynamicUpiUri;
  final String? dynamicQrImageUrl;
  final String? upiId;
  final String? payeeName;

  const StudentInvoiceDetail({
    required this.id,
    required this.invoiceNumber,
    required this.libraryId,
    required this.libraryName,
    required this.studentName,
    required this.studentPhone,
    required this.membershipId,
    required this.title,
    required this.amountDue,
    required this.amountPaid,
    required this.balance,
    this.currency = 'INR',
    required this.status,
    this.dueDate,
    this.notes,
    this.createdAt,
    this.dynamicUpiUri,
    this.dynamicQrImageUrl,
    this.upiId,
    this.payeeName,
  });

  factory StudentInvoiceDetail.fromJson(Map<String, dynamic> json) {
    final payProfile = (json['paymentProfile'] as Map<String, dynamic>?) ?? {};
    return StudentInvoiceDetail(
      id: (json['id'] ?? '').toString(),
      invoiceNumber: (json['invoiceNumber'] ?? 'INV-NEW').toString(),
      libraryId: (json['libraryId'] ?? '').toString(),
      libraryName: (json['libraryName'] ?? 'JodoLibrary Partner Hub').toString(),
      studentName: (json['studentName'] ?? 'Student').toString(),
      studentPhone: (json['studentPhone'] ?? '').toString(),
      membershipId: (json['membershipId'] ?? '').toString(),
      title: (json['title'] ?? 'Library Membership Plan').toString(),
      amountDue: StudentInvoiceItem._parseAmount(json['amountDue']),
      amountPaid: StudentInvoiceItem._parseAmount(json['amountPaid']),
      balance: StudentInvoiceItem._parseAmount(json['balance']),
      currency: (json['currency'] ?? 'INR').toString(),
      status: (json['status'] ?? 'ISSUED').toString().toUpperCase(),
      dueDate: json['dueDate']?.toString(),
      notes: json['notes']?.toString(),
      createdAt: json['createdAt']?.toString(),
      dynamicUpiUri: json['dynamicUpiUri']?.toString(),
      dynamicQrImageUrl: json['dynamicQrImageUrl']?.toString(),
      upiId: payProfile['upiId']?.toString(),
      payeeName: payProfile['payeeName']?.toString(),
    );
  }

  bool get isPaid => status == 'PAID' || balance <= 0.01;
  bool get isDue => !isPaid;

  String get formattedDate {
    if (createdAt == null || createdAt!.isEmpty) return '';
    try {
      final dt = DateTime.parse(createdAt!).toLocal();
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return createdAt!.split('T').first;
    }
  }

  String get formattedDueDate {
    if (dueDate == null || dueDate!.isEmpty) return '';
    try {
      final dt = DateTime.parse(dueDate!).toLocal();
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return dueDate!;
    }
  }
}
