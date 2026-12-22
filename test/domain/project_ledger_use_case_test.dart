import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/expense.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/team.dart';
import 'package:my_erp/domain/use_cases/commission_calculator_use_case.dart';
import 'package:my_erp/domain/use_cases/project_ledger_use_case.dart';

void main() {
  test('ProjectLedgerUseCase computes exact running balance, pass-through & markup profit', () {
    const calc = CommissionCalculatorUseCase();
    const ledgerUseCase = ProjectLedgerUseCase();
    final d0 = DateTime(2026, 12, 1);

    final project = Project(
      id: 'p1',
      clientId: 'c1',
      title: 'Acme Store',
      projectType: ProjectType.webApp,
      status: ProjectStatus.active,
      agreedBudget: 5000,
      currency: 'USD',
      startDate: d0,
      originalEndDate: d0.add(const Duration(days: 30)),
      currentEndDate: d0.add(const Duration(days: 30)),
      createdAt: d0,
      updatedAt: d0,
    );

    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Advance',
        amount: 5000,
        currency: 'USD',
        status: PaymentStatus.received,
        paidAt: DateTime(2026, 12, 1),
        createdAt: d0,
      ),
      ClientPayment(
        id: 'pay2',
        projectId: 'p1',
        label: 'Domain reimbursement (with markup)',
        amount: 150,
        currency: 'USD',
        status: PaymentStatus.received,
        paidAt: DateTime(2026, 12, 4),
        createdAt: d0,
      ),
    ];

    final extraCosts = [
      ProjectExtraCost(
        id: 'ec1',
        projectId: 'p1',
        title: 'Domain acme.com',
        category: ExtraCostCategory.infrastructure,
        amount: 150,
        currency: 'USD',
        incurredDate: DateTime(2026, 12, 3),
        createdAt: d0,
        updatedAt: d0,
      ),
    ];

    final expenses = [
      ExpenseEntry(
        id: 'ex1',
        projectId: 'p1',
        scope: ExpenseScope.project,
        title: 'Bought acme.com on Cloudflare',
        category: ExpenseCategory.domainHosting,
        amount: 100,
        currency: 'USD',
        expenseDate: DateTime(2026, 12, 5),
        createdAt: d0,
        updatedAt: d0,
      ),
    ];

    final payouts = [
      MemberPayout(
        id: 'po1',
        assignmentId: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        teamMemberName: 'Nabil',
        amount: 1000,
        currency: 'USD',
        status: PayoutStatus.paid,
        paidAt: DateTime(2026, 12, 6),
        createdAt: d0,
      ),
    ];

    final assignments = [
      ProjectAssignment(
        id: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        teamMemberName: 'Nabil',
        assignmentRole: AssignmentRole.developer,
        compensationType: CompensationType.fixed,
        fixedAmount: 1000,
        createdAt: d0,
        updatedAt: d0,
      ),
    ];

    final fin = calc.calculateProjectFinancials(
      project: project,
      payments: payments,
      assignments: assignments,
      payouts: payouts,
      infraAssets: const [],
      extraCosts: extraCosts,
      expenses: expenses,
    );

    final summary = ledgerUseCase.build(
      project: project,
      financials: fin,
      payments: payments,
      extraCosts: extraCosts,
      expenses: expenses,
      payouts: payouts,
      infraAssets: const [],
    );

    // Total client deal = 5000 base + 150 extra charge = 5150
    expect(summary.totalClientDeal, 5150);
    // Money in = 5000 + 150 = 5150; Money out = 100 expense + 1000 team = 1100
    expect(summary.moneyInReceived, 5150);
    expect(summary.totalMoneyOut, 1100);
    // Net profit = 5150 - 1100 = 4050 (kept $50 profit on the $150/$100 domain!)
    expect(summary.netProfitInPocket, 4050);

    // Newest entry (team payout on Dec 6) has running balance 4050
    expect(summary.entries.first.kind, LedgerEntryKind.teamPayout);
    expect(summary.entries.first.runningBalance, 4050);

    // Extra charge row on Dec 3 does not double-count cash
    final billRow = summary.entries
        .firstWhere((e) => e.kind == LedgerEntryKind.extraCharge);
    expect(billRow.isCashFlow, isFalse);
    expect(billRow.runningBalance, 5000);
  });
}
