import '../models/infra_asset.dart';

class InfraRenewalUseCase {
  const InfraRenewalUseCase();

  DateTime nextRenewalDate(DateTime currentRenewal, BillingCycle cycle) {
    final base = DateTime(currentRenewal.year, currentRenewal.month, currentRenewal.day);
    switch (cycle) {
      case BillingCycle.monthly:
        return _addMonthsClamped(base, 1);
      case BillingCycle.quarterly:
        return _addMonthsClamped(base, 3);
      case BillingCycle.yearly:
        return _addMonthsClamped(base, 12);
      case BillingCycle.oneTime:
        return base;
    }
  }

  DateTime _addMonthsClamped(DateTime date, int monthsToAdd) {
    final totalMonths = (date.year * 12) + (date.month - 1) + monthsToAdd;
    final newYear = totalMonths ~/ 12;
    final newMonth = (totalMonths % 12) + 1;
    final maxDayInNewMonth = DateTime(newYear, newMonth + 1, 0).day;
    final clampedDay = date.day > maxDayInNewMonth ? maxDayInNewMonth : date.day;
    return DateTime(newYear, newMonth, clampedDay);
  }
}
