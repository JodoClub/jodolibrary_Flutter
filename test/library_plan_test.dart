import 'package:flutter_test/flutter_test.dart';
import 'package:jodo_library/models/library_plan.dart';

void main() {
  group('LibraryPlanItem', () {
    test('parses custom plan rates and calculates real discounts', () {
      final plan = LibraryPlanItem.fromJson({
        'id': 'plan-1',
        'libraryId': 'lib-1',
        'name': 'Morning Shift Focus',
        'description': 'Early morning hall',
        'shiftTiming': '06:00 - 14:00',
        'price1m': 1000,
        'price3m': 2400, // 20% off vs 3000
        'price6m': 4500, // 25% off vs 6000
        'hasLocker': true,
        'hasReservedSeat': true,
        'isActive': true,
      });

      expect(plan.feeForDuration('1m'), 1000);
      expect(plan.feeForDuration('3m'), 2400);
      expect(plan.feeForDuration('6m'), 4500);
      expect(plan.discountPercentFor('1m'), 0);
      expect(plan.discountPercentFor('3m'), 20);
      expect(plan.discountPercentFor('6m'), 25);
      expect(plan.durationBadge('3m'), 'Save 20%');
      expect(plan.durationBadge('6m'), 'Save 25%');
      expect(plan.effectiveMonthlyFor('3m'), 800);
      expect(plan.matchesPlanName('Morning Shift Focus (Dedicated)'), isTrue);
      expect(plan.matchesPlanName('Morning Shift Focus (Floating)'), isTrue);
      expect(plan.matchesPlanName('Evening Shift Pro'), isFalse);
    });

    test('computes fallback multi-month totals when price3m/price6m omitted', () {
      final plan = LibraryPlanItem.fromJson({
        'id': 'plan-2',
        'libraryId': 'lib-1',
        'name': 'Full Day Dedicated Desk',
        'shiftTiming': '08:00 - 22:00',
        'price1m': 1000,
        'isActive': true,
      });

      expect(plan.feeForDuration('3m'), 2850);
      expect(plan.feeForDuration('6m'), 5400);
      expect(plan.discountPercentFor('3m'), 5);
      expect(plan.discountPercentFor('6m'), 10);
    });
  });
}
