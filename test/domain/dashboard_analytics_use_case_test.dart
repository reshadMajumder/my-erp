import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/expense.dart';
import 'package:my_erp/domain/models/infra_asset.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/reminder.dart';
import 'package:my_erp/domain/models/team.dart';
import 'package:my_erp/domain/use_cases/dashboard_analytics_use_case.dart';

void main() {
  const useCase = DashboardAnalyticsUseCase();
  final now = DateTime(2026, 12, 22);

  Project makeProj(
    String id,
    String title,
    ProjectStatus status,
    double budget, {
    int delayDays = 0,
  }) =>
      Project(
        id: id,
        clientId: 'c1',
        title: title,
        projectType: ProjectType.webApp,
        status: status,
        agreedBudget: budget,
        currency: 'USD',
        startDate: DateTime(2026, 10, 1),
        originalEndDate: DateTime(2027, 1, 1),
        currentEndDate: DateTime(2027, 1, 1 + delayDays),
        totalDelayDays: delayDays,
        createdAt: now,
        updatedAt: now,
      );

  test('computes 6-month trend lines, status slices, bars, rates and renewals', () {
    final p1 = makeProj('p1', 'Acme', ProjectStatus.active, 5000);
    final p2 = makeProj('p2', 'Beta', ProjectStatus.active, 3000, delayDays: 4);
    final p3 = makeProj('p3', 'Gamma', ProjectStatus.completed, 2000);
    final p4 = makeProj('p4', 'Dropped', ProjectStatus.cancelled, 9000);

    final financials = {
      'p1': const ProjectFinancials(
        projectId: 'p1',
        agreedBudget: 5000,
        currency: 'USD',
        totalReceived: 3000,
        totalPlanned: 0,
        remainingFromClient: 2000,
        totalAccruedTeamCost: 1000,
        totalProjectedTeamCost: 1000,
        totalPaidTeamCost: 1000,
        totalOwedTeamCost: 0,
        agencyInfraCost: 0,
        actualNetProfit: 2000,
        projectedNetProfit: 4000,
      ),
      'p2': const ProjectFinancials(
        projectId: 'p2',
        agreedBudget: 3000,
        currency: 'USD',
        totalReceived: 1000,
        totalPlanned: 0,
        remainingFromClient: 2000,
        totalAccruedTeamCost: 500,
        totalProjectedTeamCost: 500,
        totalPaidTeamCost: 200,
        totalOwedTeamCost: 300,
        agencyInfraCost: 0,
        actualNetProfit: 800,
        projectedNetProfit: 2500,
      ),
      'p3': const ProjectFinancials(
        projectId: 'p3',
        agreedBudget: 2000,
        currency: 'USD',
        totalReceived: 2000,
        totalPlanned: 0,
        remainingFromClient: 0,
        totalAccruedTeamCost: 800,
        totalProjectedTeamCost: 800,
        totalPaidTeamCost: 800,
        totalOwedTeamCost: 0,
        agencyInfraCost: 0,
        actualNetProfit: 1200,
        projectedNetProfit: 1200,
      ),
    };

    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Nov',
        amount: 2000,
        currency: 'USD',
        status: PaymentStatus.received,
        paidAt: DateTime(2026, 11, 15),
        createdAt: now,
      ),
      ClientPayment(
        id: 'pay2',
        projectId: 'p1',
        label: 'Dec',
        amount: 1000,
        currency: 'USD',
        status: PaymentStatus.received,
        paidAt: DateTime(2026, 12, 10),
        createdAt: now,
      ),
    ];

    final payouts = [
      MemberPayout(
        id: 'po1',
        assignmentId: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        amount: 500,
        currency: 'USD',
        status: PayoutStatus.paid,
        paidAt: DateTime(2026, 11, 20),
        createdAt: now,
      ),
    ];

    final infra = [
      InfraAsset(
        id: 'i2',
        assetType: InfraAssetType.domain,
        name: 'later.com',
        provider: 'CF',
        renewalDate: DateTime(2027, 2, 1),
        billingCycle: BillingCycle.yearly,
        cost: 12,
        currency: 'USD',
        paidBy: PaidBy.client,
        createdAt: now,
        updatedAt: now,
      ),
      InfraAsset(
        id: 'i1',
        assetType: InfraAssetType.domain,
        name: 'soon.com',
        provider: 'CF',
        renewalDate: DateTime(2026, 12, 28),
        billingCycle: BillingCycle.yearly,
        cost: 15,
        currency: 'USD',
        paidBy: PaidBy.agency,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final alerts = [
      const AlertItem(
        reminderKey: 'a',
        severity: AlertSeverity.critical,
        category: AlertCategory.sprint,
        title: 'Crit',
        subtitle: '',
        daysRemaining: -1,
        targetRoute: '/projects',
      ),
      const AlertItem(
        reminderKey: 'b',
        severity: AlertSeverity.urgent,
        category: AlertCategory.infra,
        title: 'Urg',
        subtitle: '',
        daysRemaining: 2,
        targetRoute: '/infra',
      ),
    ];

    final result = useCase.compute(
      now: now,
      projects: [p1, p2, p3, p4],
      projectFinancials: financials,
      payments: payments,
      payouts: payouts,
      infraAssets: infra,
      alerts: alerts,
    );

    expect(result.monthlyTrends.length, 6);
    expect(result.monthlyTrends[4].collected, 2000); // Nov
    expect(result.monthlyTrends[4].payouts, 500);
    expect(result.monthlyTrends[4].netProfit, 1500);
    expect(result.monthlyTrends[5].collected, 1000); // Dec
    expect(result.monthlyTrends[5].cumulativeCollected, 3000);

    // Cancelled excluded from status slices & budget
    expect(result.statusSlices.length, 3);
    expect(result.totalBudgetActiveAndDone, 10000);
    expect(result.overallCollectionRate, 60.0); // 6000 / 10000
    expect(result.overallProfitMargin, closeTo(66.67, 0.01)); // 4000 / 6000

    // Top active sorted by budget descending (Acme 5000, Beta 3000)
    expect(result.topActiveProjects.length, 2);
    expect(result.topActiveProjects.first.title, 'Acme');

    // Renewals sorted soonest first
    expect(result.upcomingRenewals.first.name, 'soon.com');
    expect(result.criticalAlerts, 1);
    expect(result.urgentAlerts, 1);
    expect(result.upcomingAlerts, 0);
  });

  test('computes decision-ready cash on hand, safe to withdraw, salary, and burn accurately', () {
    const useCase = DashboardAnalyticsUseCase();
    final now = DateTime(2026, 12, 22);

    final fin = const ProjectFinancials(
      projectId: 'p1',
      agreedBudget: 5000,
      currency: 'USD',
      totalReceived: 3000,
      totalPlanned: 1000,
      remainingFromClient: 2000,
      totalAccruedTeamCost: 1000,
      totalProjectedTeamCost: 1000,
      totalPaidTeamCost: 400,
      totalOwedTeamCost: 600,
      projectExpensesTotal: 200,
      agencyInfraCost: 50,
      actualNetProfit: 2350,
      projectedNetProfit: 3750,
    );

    final expenses = [
      ExpenseEntry(
        id: 'e1',
        projectId: 'p1',
        scope: ExpenseScope.project,
        title: 'Domain purchase',
        category: ExpenseCategory.domainHosting,
        amount: 200,
        currency: 'USD',
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      ),
      ExpenseEntry(
        id: 'e2',
        scope: ExpenseScope.ownerWithdrawal,
        title: 'Personal draw',
        category: ExpenseCategory.ownerWithdrawal,
        amount: 500,
        currency: 'USD',
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      ),
      ExpenseEntry(
        id: 'e3',
        scope: ExpenseScope.salaryExpense,
        title: 'Office commute',
        category: ExpenseCategory.jobExpense,
        amount: 100,
        currency: 'USD',
        expenseDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final incomes = [
      IncomeEntry(
        id: 'inc1',
        sourceType: IncomeSourceType.partTimeSalary,
        title: 'Dec Part-Time Salary',
        amount: 1200,
        currency: 'USD',
        status: IncomeStatus.received,
        receivedDate: now,
        createdAt: now,
        updatedAt: now,
      ),
      IncomeEntry(
        id: 'inc2',
        sourceType: IncomeSourceType.partTimeSalary,
        title: 'Jan Part-Time Salary',
        amount: 1200,
        currency: 'USD',
        status: IncomeStatus.expected,
        receivedDate: DateTime(2027, 1, 10),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final payments = [
      ClientPayment(
        id: 'pay_plan',
        projectId: 'p1',
        label: 'Planned',
        amount: 800,
        currency: 'USD',
        status: PaymentStatus.planned,
        dueDate: DateTime(2027, 1, 5),
        createdAt: now,
      ),
    ];

    final infra = [
      InfraAsset(
        id: 'i1',
        assetType: InfraAssetType.vps,
        name: 'Agency VPS',
        provider: 'DO',
        renewalDate: DateTime(2027, 1, 5),
        billingCycle: BillingCycle.monthly,
        cost: 50,
        currency: 'USD',
        paidBy: PaidBy.agency,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final res = useCase.compute(
      now: now,
      projects: const [],
      projectFinancials: {'p1': fin},
      payments: payments,
      payouts: const [],
      infraAssets: infra,
      alerts: const [],
      expenses: expenses,
      incomes: incomes,
    );

    expect(res.totalSalaryReceived, 1200);
    expect(res.totalSalaryExpected, 1200);
    expect(res.totalProjectExpenses, 200);
    expect(res.totalGlobalExpenses, 600); // 500 + 100
    expect(res.totalOwnerWithdrawals, 500);
    expect(res.totalJobExpenses, 100);
    // Cash on hand = (3000 + 1200) - (400 + 200 + 50 + 600) = 2950
    expect(res.netCashOnHand, 2950);
    // Safe to withdraw = 2950 - 600 (owed) - 50 (30d renewals) = 2300
    expect(res.safeToWithdraw, 2300);
    // Expected 30d = 800 planned client + 1200 expected salary = 2000
    expect(res.expectedIncoming30d, 2000);
    expect(res.thisMonthBurn, 800);
  });
}
