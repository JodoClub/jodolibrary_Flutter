import 'dart:math' as math;

/// Represents a custom membership/shift plan stored in the backend `library_plans` table.
class LibraryPlanItem {
  final String id;
  final String libraryId;
  final String name;
  final String description;
  final String shiftTiming;
  final double price1m;
  final double price3m;
  final double price6m;
  final bool hasLocker;
  final bool hasReservedSeat;
  final bool isActive;

  const LibraryPlanItem({
    required this.id,
    required this.libraryId,
    required this.name,
    required this.description,
    required this.shiftTiming,
    required this.price1m,
    required this.price3m,
    required this.price6m,
    required this.hasLocker,
    required this.hasReservedSeat,
    required this.isActive,
  });

  static double _parseAmount(dynamic raw, {double fallback = 0.0}) {
    if (raw == null) return fallback;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim()) ?? fallback;
  }

  factory LibraryPlanItem.fromJson(Map<String, dynamic> json) {
    final p1 = _parseAmount(json['price1m'] ?? json['price_1m']);
    final p3 = _parseAmount(
      json['price3m'] ?? json['price_3m'],
      fallback: (p1 * 3 * 0.95).roundToDouble(),
    );
    final p6 = _parseAmount(
      json['price6m'] ?? json['price_6m'],
      fallback: (p1 * 6 * 0.90).roundToDouble(),
    );
    return LibraryPlanItem(
      id: (json['id'] ?? '').toString(),
      libraryId: (json['libraryId'] ?? json['library_id'] ?? '').toString(),
      name: (json['name'] ?? 'Membership Plan').toString(),
      description: (json['description'] ?? '').toString(),
      shiftTiming: (json['shiftTiming'] ?? json['shift_timing'] ?? '08:00 - 22:00').toString(),
      price1m: p1,
      price3m: p3,
      price6m: p6,
      hasLocker: (json['hasLocker'] ?? json['has_locker']) == true,
      hasReservedSeat: (json['hasReservedSeat'] ?? json['has_reserved_seat'] ?? true) == true,
      isActive: (json['isActive'] ?? json['is_active'] ?? true) == true,
    );
  }

  bool get has3mPlan => price3m > 0;
  bool get has6mPlan => price6m > 0;

  List<String> get availableDurations => [
        '1m',
        if (has3mPlan) '3m',
        if (has6mPlan) '6m',
      ];

  int monthsForDuration(String duration) {
    switch (duration.toLowerCase()) {
      case '3m':
        return 3;
      case '6m':
        return 6;
      case '1y':
      case '12m':
        return 12;
      default:
        return 1;
    }
  }

  double feeForDuration(String duration) {
    switch (duration.toLowerCase()) {
      case '3m':
        return price3m > 0 ? price3m : (price1m * 3 * 0.95).roundToDouble();
      case '6m':
        return price6m > 0 ? price6m : (price1m * 6 * 0.90).roundToDouble();
      case '1y':
      case '12m':
        if (price6m > 0) return (price6m * 2 * 0.95).roundToDouble();
        return (price1m * 12 * 0.85).roundToDouble();
      default:
        return price1m;
    }
  }

  double effectiveMonthlyFor(String duration) {
    final months = monthsForDuration(duration);
    return feeForDuration(duration) / months;
  }

  double savingsAmountFor(String duration) {
    final months = monthsForDuration(duration);
    if (months <= 1 || price1m <= 0) return 0.0;
    final baseline = price1m * months;
    return math.max(0.0, baseline - feeForDuration(duration));
  }

  int discountPercentFor(String duration) {
    final months = monthsForDuration(duration);
    if (months <= 1 || price1m <= 0) return 0;
    final baseline = price1m * months;
    final saved = savingsAmountFor(duration);
    if (saved <= 0) return 0;
    return ((saved / baseline) * 100).round().clamp(0, 99);
  }

  String durationBadge(String duration) {
    final pct = discountPercentFor(duration);
    if (pct > 0) return 'Save $pct%';
    switch (duration.toLowerCase()) {
      case '3m':
        return 'Quarterly';
      case '6m':
        return 'Half-Yearly';
      case '1y':
      case '12m':
        return 'Annual';
      default:
        return 'Standard';
    }
  }

  String savingsPitchFor(String duration) {
    final saved = savingsAmountFor(duration).round();
    final pct = discountPercentFor(duration);
    if (saved > 0 && pct > 0) {
      return 'Save ₹$saved ($pct% OFF vs monthly rate)';
    }
    if (duration == '1m') {
      return 'Standard Monthly Billing';
    }
    return 'Multi-month membership pack';
  }

  bool matchesPlanName(String? rawPlanName) {
    if (rawPlanName == null || rawPlanName.trim().isEmpty) return false;
    final normalized = rawPlanName
        .replaceAll(RegExp(r'\s*\((floating|dedicated)\)\s*$', caseSensitive: false), '')
        .trim()
        .toLowerCase();
    return name.trim().toLowerCase() == normalized;
  }

  static String formatInr(double value) {
    if (value <= 0) return '₹0';
    return value == value.roundToDouble() ? '₹${value.toInt()}' : '₹${value.toStringAsFixed(0)}';
  }
}
