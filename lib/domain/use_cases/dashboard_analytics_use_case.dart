import 'dart:math' as math;

import '../models/expense.dart';
import '../models/infra_asset.dart';
import '../models/payment.dart';
import '../models/project.dart';
import '../models/reminder.dart';
import '../models/team.dart';

class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.month,
    required this.collected,
    required this.payouts,
    required this.netProfit,
    required this.cumulativeCollected,
  });

  final DateTime month;
  final double collected;
  final double payouts;
  final double netProfit;
  final double cumulativeCollected;
}

class ProjectStatusSlice {
  const ProjectStatusSlice({
    required this.key,
    required this.label,
    required this.count,
  });

  final String key;
  final String label;
  final int count;
}

class ProjectPerformanceBar {
  const ProjectPerformanceBar({
    required this.projectId,
    required this.title,
    required this.currency,
    required this.budget,
    required this.collected,
    required this.remaining,
    required this.netProfit,
  });

  final String projectId;
  final String title;
  final String currency;
  final double budget;
  final double collected;
  final double remaining;
  final double netProfit;

  double get collectionPercent =>
      budget <= 0 ? 0.0 : (collected / budget * 100.0).clamp(0.0, 100.0);
}

class DashboardAnalytics {
  const DashboardAnalytics({
    required this.monthlyTrends,
    required this.statusSlices,
    required this.topActiveProjects,
    required this.totalBudgetActiveAndDone,
    required this.overallCollectionRate,
    required this.overallProfitMargin,
    required this.criticalAlerts,
    required this.urgentAlerts,
    required this.upcomingAlerts,
    required this.upcomingRenewals,
    this.totalProjectExpenses = 0,
    this.totalGlobalExpenses = 0,
    this.totalOwnerWithdrawals = 0,
    this.totalSalaryReceived = 0,
    this.totalSalaryExpected = 0,
    this.totalJobExpenses = 0,
    this.netCashOnHand = 0,
    this.thisMonthBurn = 0,
    this.expectedIncoming30d = 0,
    this.upcomingRenewals30dCost = 0,
    this.safeToWithdraw = 0,
    this.projectedRemainingProfit = 0,
  });

  static const empty = DashboardAnalytics(
    monthlyTrends: [],
    statusSlices: [],
    topActiveProjects: [],
    totalBudgetActiveAndDone: 0,
    overallCollectionRate: 0,
    overallProfitMargin: 0,
    criticalAlerts: 0,
    urgentAlerts: 0,
    upcomingAlerts: 0,
    upcomingRenewals: [],
  );

  final List<MonthlyTrendPoint> monthlyTrends;
  final List<ProjectStatusSlice> statusSlices;
  final List<ProjectPerformanceBar> topActiveProjects;
  final double totalBudgetActiveAndDone;
  final double overallCollectionRate;
  final double overallProfitMargin;
  final int criticalAlerts;
  final int urgentAlerts;
  final int upcomingAlerts;
  final List<InfraAsset> upcomingRenewals;
  final double totalProjectExpenses;
  final double totalGlobalExpenses;
  final double totalOwnerWithdrawals;
  final double totalSalaryReceived;
  final double totalSalaryExpected;
  final double totalJobExpenses;
  final double netCashOnHand;
  final double thisMonthBurn;
  final double expectedIncoming30d;
  final double upcomingRenewals30dCost;
  final double safeToWithdraw;
  final double projectedRemainingProfit;
}

class DashboardAnalyticsUseCase {
  const DashboardAnalyticsUseCase();

  DashboardAnalytics compute({
    required DateTime now,
    required List<Project> projects,
    required Map<String, ProjectFinancials> projectFinancials,
    required List<ClientPayment> payments,
    required List<MemberPayout> payouts,
    required List<InfraAsset> infraAssets,
    required List<AlertItem> alerts,
    List<ExpenseEntry> expenses = const [],
    List<IncomeEntry> incomes = const [],
    int monthsCount = 6,
  }) {
    final months = List.generate(
      monthsCount,
      (i) => DateTime(now.year, now.month - (monthsCount - 1 - i), 1),
    );

    final collectedByMonth = List<double>.filled(monthsCount, 0.0);
    final payoutsByMonth = List<double>.filled(monthsCount, 0.0);

    for (final p in payments) {
      if (!p.isReceived || p.paidAt == null) continue;
      for (var i = 0; i < monthsCount; i++) {
        if (p.paidAt!.year == months[i].year &&
            p.paidAt!.month == months[i].month) {
          collectedByMonth[i] += p.amount;
        }
      }
    }

    for (final inc in incomes) {
      if (!inc.isReceived) continue;
      for (var i = 0; i < monthsCount; i++) {
        if (inc.receivedDate.year == months[i].year &&
            inc.receivedDate.month == months[i].month) {
          collectedByMonth[i] += inc.amount;
        }
      }
    }

    for (final mp in payouts) {
      if (!mp.isPaid || mp.paidAt == null) continue;
      for (var i = 0; i < monthsCount; i++) {
        if (mp.paidAt!.year == months[i].year &&
            mp.paidAt!.month == months[i].month) {
          payoutsByMonth[i] += mp.amount;
        }
      }
    }

    for (final ex in expenses) {
      for (var i = 0; i < monthsCount; i++) {
        if (ex.expenseDate.year == months[i].year &&
            ex.expenseDate.month == months[i].month) {
          payoutsByMonth[i] += ex.amount;
        }
      }
    }

    var runningCumulative = 0.0;
    final trends = <MonthlyTrendPoint>[];
    for (var i = 0; i < monthsCount; i++) {
      runningCumulative += collectedByMonth[i];
      trends.add(
        MonthlyTrendPoint(
          month: months[i],
          collected: _round2(collectedByMonth[i]),
          payouts: _round2(payoutsByMonth[i]),
          netProfit: _round2(collectedByMonth[i] - payoutsByMonth[i]),
          cumulativeCollected: _round2(runningCumulative),
        ),
      );
    }

    // Status distribution slices (non-cancelled breakdown + completed)
    var onTrack = 0;
    var delayed = 0;
    var completed = 0;
    var leadOrScoping = 0;
    var onHold = 0;

    for (final p in projects) {
      if (p.status == ProjectStatus.completed) {
        completed++;
      } else if (p.status == ProjectStatus.cancelled) {
        continue;
      } else if (p.status == ProjectStatus.onHold) {
        onHold++;
      } else if (p.status == ProjectStatus.lead ||
          p.status == ProjectStatus.scoping) {
        leadOrScoping++;
      } else if (p.isDelayed) {
        delayed++;
      } else {
        onTrack++;
      }
    }

    final slices = <ProjectStatusSlice>[
      if (onTrack > 0)
        ProjectStatusSlice(key: 'on_track', label: 'On Track', count: onTrack),
      if (delayed > 0)
        ProjectStatusSlice(key: 'delayed', label: 'Delayed', count: delayed),
      if (completed > 0)
        ProjectStatusSlice(
          key: 'completed',
          label: 'Completed',
          count: completed,
        ),
      if (leadOrScoping > 0)
        ProjectStatusSlice(
          key: 'lead',
          label: 'Lead / Scoping',
          count: leadOrScoping,
        ),
      if (onHold > 0)
        ProjectStatusSlice(key: 'on_hold', label: 'On Hold', count: onHold),
    ];

    double effectiveBudgetFor(Project p) =>
        projectFinancials[p.id]?.totalBudget ?? p.agreedBudget;

    final activeProjects = projects.where((p) => !p.isFinished).toList()
      ..sort((a, b) => effectiveBudgetFor(b).compareTo(effectiveBudgetFor(a)));
    final topBars = activeProjects.take(5).map((p) {
      final f = projectFinancials[p.id];
      final effectiveBudget = effectiveBudgetFor(p);
      return ProjectPerformanceBar(
        projectId: p.id,
        title: p.title,
        currency: p.currency,
        budget: _round2(effectiveBudget),
        collected: _round2(f?.totalReceived ?? 0.0),
        remaining: _round2(f?.remainingFromClient ?? effectiveBudget),
        netProfit: _round2(f?.actualNetProfit ?? 0.0),
      );
    }).toList();

    final totalBudget = projects
        .where((p) => p.status != ProjectStatus.cancelled)
        .fold<double>(0.0, (sum, p) => sum + effectiveBudgetFor(p));
    final totalCollected = projectFinancials.values
        .fold<double>(0.0, (sum, f) => sum + f.totalReceived);
    final totalProfit = projectFinancials.values
        .fold<double>(0.0, (sum, f) => sum + f.actualNetProfit);

    final collectionRate = totalBudget <= 0
        ? 0.0
        : (totalCollected / totalBudget * 100.0).clamp(0.0, 100.0);
    final profitMargin =
        totalCollected <= 0 ? 0.0 : (totalProfit / totalCollected) * 100.0;

    final renewals = infraAssets
        .where((a) => a.status == InfraStatus.active)
        .toList()
      ..sort((a, b) => a.renewalDate.compareTo(b.renewalDate));

    final today = DateTime(now.year, now.month, now.day);
    final plus30 = today.add(const Duration(days: 30));

    final totalProjectExpenses = expenses
        .where((e) => e.isProjectExpense)
        .fold<double>(0.0, (s, e) => s + e.amount);
    final totalGlobalExpenses = expenses
        .where((e) => e.isGlobalExpense)
        .fold<double>(0.0, (s, e) => s + e.amount);
    final totalOwnerWithdrawals = expenses
        .where((e) => e.isOwnerWithdrawal)
        .fold<double>(0.0, (s, e) => s + e.amount);
    final totalJobExpenses = expenses
        .where((e) => e.scope == ExpenseScope.salaryExpense)
        .fold<double>(0.0, (s, e) => s + e.amount);

    final totalSalaryReceived = incomes
        .where((i) => i.isReceived)
        .fold<double>(0.0, (s, i) => s + i.amount);
    final totalSalaryExpected = incomes
        .where((i) => !i.isReceived)
        .fold<double>(0.0, (s, i) => s + i.amount);

    final totalTeamPaid = projectFinancials.values
        .fold<double>(0.0, (s, f) => s + f.totalPaidTeamCost);
    final totalOwedToTeam = projectFinancials.values
        .fold<double>(0.0, (s, f) => s + f.totalOwedTeamCost);
    final totalAgencyInfra = projectFinancials.values
        .fold<double>(0.0, (s, f) => s + f.agencyInfraCost);

    final netCashOnHand = (totalCollected + totalSalaryReceived) -
        (totalTeamPaid +
            totalProjectExpenses +
            totalAgencyInfra +
            totalGlobalExpenses);

    final thisMonthBurn = payouts
            .where(
              (mp) =>
                  mp.isPaid &&
                  mp.paidAt != null &&
                  mp.paidAt!.year == now.year &&
                  mp.paidAt!.month == now.month,
            )
            .fold<double>(0.0, (s, mp) => s + mp.amount) +
        expenses
            .where(
              (e) =>
                  e.expenseDate.year == now.year &&
                  e.expenseDate.month == now.month,
            )
            .fold<double>(0.0, (s, e) => s + e.amount);

    final upcomingPlannedPayments30d = payments
        .where(
          (p) =>
              p.isPlanned &&
              p.dueDate != null &&
              !p.dueDate!.isAfter(plus30),
        )
        .fold<double>(0.0, (s, p) => s + p.amount);
    final upcomingSalary30d = incomes
        .where((i) => !i.isReceived && !i.receivedDate.isAfter(plus30))
        .fold<double>(0.0, (s, i) => s + i.amount);
    final expectedIncoming30d = upcomingPlannedPayments30d + upcomingSalary30d;

    final upcomingRenewals30dCost = infraAssets
        .where(
          (a) =>
              a.status == InfraStatus.active &&
              a.isAgencyExpense &&
              !a.renewalDate.isAfter(plus30),
        )
        .fold<double>(0.0, (s, a) => s + a.cost);

    final safeToWithdraw =
        math.max(0.0, netCashOnHand - totalOwedToTeam - upcomingRenewals30dCost);

    final projectedRemainingProfit = projects
        .where((p) => !p.isFinished)
        .fold<double>(0.0, (s, p) {
      final f = projectFinancials[p.id];
      if (f == null) return s;
      return s + math.max(0.0, f.projectedNetProfit - f.actualNetProfit);
    });

    return DashboardAnalytics(
      monthlyTrends: trends,
      statusSlices: slices,
      topActiveProjects: topBars,
      totalBudgetActiveAndDone: _round2(totalBudget),
      overallCollectionRate: _round2(collectionRate),
      overallProfitMargin: _round2(profitMargin),
      criticalAlerts:
          alerts.where((a) => a.severity == AlertSeverity.critical).length,
      urgentAlerts:
          alerts.where((a) => a.severity == AlertSeverity.urgent).length,
      upcomingAlerts:
          alerts.where((a) => a.severity == AlertSeverity.upcoming).length,
      upcomingRenewals: renewals.take(5).toList(),
      totalProjectExpenses: _round2(totalProjectExpenses),
      totalGlobalExpenses: _round2(totalGlobalExpenses),
      totalOwnerWithdrawals: _round2(totalOwnerWithdrawals),
      totalSalaryReceived: _round2(totalSalaryReceived),
      totalSalaryExpected: _round2(totalSalaryExpected),
      totalJobExpenses: _round2(totalJobExpenses),
      netCashOnHand: _round2(netCashOnHand),
      thisMonthBurn: _round2(thisMonthBurn),
      expectedIncoming30d: _round2(expectedIncoming30d),
      upcomingRenewals30dCost: _round2(upcomingRenewals30dCost),
      safeToWithdraw: _round2(safeToWithdraw),
      projectedRemainingProfit: _round2(projectedRemainingProfit),
    );
  }

  double _round2(double v) => (v * 100).roundToDouble() / 100;
}
