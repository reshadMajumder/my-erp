import '../../core/utils/db_parsers.dart';
import '../models/emi_asset.dart';

class EmiCalculatorUseCase {
  const EmiCalculatorUseCase();

  /// Adds calendar months while preserving day-of-month and clamping to month end.
  /// Example: Jan 31 + 1 month -> Feb 28 (or Feb 29 in leap years), Jan 31 + 2 -> Mar 31.
  DateTime addCalendarMonths(DateTime base, int monthsToAdd) {
    final normalized = dateOnly(base);
    final totalMonths = (normalized.year * 12) + (normalized.month - 1) + monthsToAdd;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final daysInTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final targetDay =
        normalized.day <= daysInTargetMonth ? normalized.day : daysInTargetMonth;
    return DateTime(targetYear, targetMonth, targetDay);
  }

  List<EmiInstallmentDraft> generateSchedule({
    required DateTime firstEmiDate,
    required int totalInstallments,
    required double monthlyEmi,
    int alreadyPaidCount = 0,
  }) {
    final count = totalInstallments < 1 ? 1 : totalInstallments;
    final paidPrefix = alreadyPaidCount.clamp(0, count);
    final safeAmount = monthlyEmi < 0 ? 0.0 : monthlyEmi;
    final drafts = <EmiInstallmentDraft>[];

    for (var i = 0; i < count; i++) {
      final number = i + 1;
      final dueDate = addCalendarMonths(firstEmiDate, i);
      final isPaid = number <= paidPrefix;
      drafts.add(
        EmiInstallmentDraft(
          installmentNumber: number,
          dueDate: dueDate,
          amount: safeAmount,
          status: isPaid ? EmiInstallmentStatus.paid : EmiInstallmentStatus.pending,
          paidAt: isPaid ? dueDate : null,
        ),
      );
    }

    return drafts;
  }

  EmiAssetSummary summarizeAsset(
    EmiAsset asset,
    List<EmiInstallment> installments, {
    DateTime? now,
  }) {
    final today = dateOnly(now ?? DateTime.now());
    final sorted = installments
        .where((i) => i.emiAssetId == asset.id)
        .toList()
      ..sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));

    var paidCount = 0;
    var remainingCount = 0;
    var paidEmiAmount = 0.0;
    var remainingEmiAmount = 0.0;
    var overdueCount = 0;
    EmiInstallment? nextDue;

    for (final inst in sorted) {
      if (inst.isPaid) {
        paidCount++;
        paidEmiAmount += inst.amount;
      } else {
        remainingCount++;
        remainingEmiAmount += inst.amount;
        nextDue ??= inst;
        if (dateOnly(inst.dueDate).isBefore(today)) {
          overdueCount++;
        }
      }
    }

    final totalCount = sorted.length;
    final totalScheduledEmi = paidEmiAmount + remainingEmiAmount;
    final progressRatio =
        totalCount == 0 ? 0.0 : (paidCount / totalCount).clamp(0.0, 1.0);
    final isCompleted = totalCount > 0 && remainingCount == 0;
    final estimatedPayoffDate = sorted.isNotEmpty
        ? sorted.last.dueDate
        : addCalendarMonths(
            asset.firstEmiDate,
            (asset.totalInstallments - 1).clamp(0, 600),
          );

    return EmiAssetSummary(
      asset: asset,
      installments: sorted,
      paidCount: paidCount,
      remainingCount: remainingCount,
      totalCount: totalCount,
      paidEmiAmount: paidEmiAmount,
      remainingEmiAmount: remainingEmiAmount,
      totalScheduledEmiAmount: totalScheduledEmi,
      totalPaidWithDownPayment: asset.downPayment + paidEmiAmount,
      progressRatio: progressRatio,
      isCompleted: isCompleted,
      nextDueInstallment: nextDue,
      overdueCount: overdueCount,
      estimatedPayoffDate: estimatedPayoffDate,
    );
  }

  EmiPortfolioSummary summarizePortfolio(
    List<EmiAssetSummary> summaries, {
    required String defaultCurrency,
  }) {
    if (summaries.isEmpty) {
      return EmiPortfolioSummary(
        activeAssetsCount: 0,
        completedAssetsCount: 0,
        totalAssetsCount: 0,
        monthlyCommitment: 0,
        totalPaidEmiAmount: 0,
        totalPaidWithDownPayment: 0,
        totalRemainingAmount: 0,
        totalAssetValue: 0,
        totalInstallmentsPaid: 0,
        totalInstallmentsRemaining: 0,
        overdueInstallmentsCount: 0,
        currency: defaultCurrency,
      );
    }

    var activeCount = 0;
    var completedCount = 0;
    var monthlyCommitment = 0.0;
    var totalPaidEmi = 0.0;
    var totalPaidWithDown = 0.0;
    var totalRemaining = 0.0;
    var totalAssetValue = 0.0;
    var totalInstPaid = 0;
    var totalInstRemaining = 0;
    var overdueCount = 0;

    for (final s in summaries) {
      if (s.isCompleted) {
        completedCount++;
      } else {
        activeCount++;
        monthlyCommitment += s.nextDueInstallment?.amount ?? s.asset.monthlyEmi;
      }
      totalPaidEmi += s.paidEmiAmount;
      totalPaidWithDown += s.totalPaidWithDownPayment;
      totalRemaining += s.remainingEmiAmount;
      totalAssetValue += s.asset.totalPrice;
      totalInstPaid += s.paidCount;
      totalInstRemaining += s.remainingCount;
      overdueCount += s.overdueCount;
    }

    return EmiPortfolioSummary(
      activeAssetsCount: activeCount,
      completedAssetsCount: completedCount,
      totalAssetsCount: summaries.length,
      monthlyCommitment: monthlyCommitment,
      totalPaidEmiAmount: totalPaidEmi,
      totalPaidWithDownPayment: totalPaidWithDown,
      totalRemainingAmount: totalRemaining,
      totalAssetValue: totalAssetValue,
      totalInstallmentsPaid: totalInstPaid,
      totalInstallmentsRemaining: totalInstRemaining,
      overdueInstallmentsCount: overdueCount,
      currency: summaries.first.asset.currency,
    );
  }
}
