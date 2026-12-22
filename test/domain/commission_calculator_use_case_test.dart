import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/infra_asset.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/team.dart';
import 'package:my_erp/domain/use_cases/commission_calculator_use_case.dart';

void main() {
  const calc = CommissionCalculatorUseCase();
  final now = DateTime(2026, 12, 1);

  final project = Project(
    id: 'p1',
    clientId: 'c1',
    title: 'ERP App',
    projectType: ProjectType.webApp,
    status: ProjectStatus.active,
    agreedBudget: 5000,
    currency: 'USD',
    startDate: now,
    originalEndDate: now.add(const Duration(days: 60)),
    currentEndDate: now.add(const Duration(days: 60)),
    createdAt: now,
    updatedAt: now,
  );

  test('calculates all 4 commission models, accrued vs projected profit cost, and net profit accurately', () {
    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Advance',
        amount: 2000,
        currency: 'USD',
        status: PaymentStatus.received,
        createdAt: now,
      ),
      ClientPayment(
        id: 'pay2',
        projectId: 'p1',
        label: 'Planned',
        amount: 1000,
        currency: 'USD',
        status: PaymentStatus.planned,
        createdAt: now,
      ),
    ];

    final assignments = [
      ProjectAssignment(
        id: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        assignmentRole: AssignmentRole.developer,
        compensationType: CompensationType.fixed,
        fixedAmount: 1000,
        createdAt: now,
        updatedAt: now,
      ),
      ProjectAssignment(
        id: 'a2',
        projectId: 'p1',
        teamMemberId: 'm2',
        assignmentRole: AssignmentRole.leadReferrer,
        compensationType: CompensationType.percentOfCollected,
        percentageRate: 10,
        createdAt: now,
        updatedAt: now,
      ),
      ProjectAssignment(
        id: 'a3',
        projectId: 'p1',
        teamMemberId: 'm3',
        assignmentRole: AssignmentRole.collaborator,
        compensationType: CompensationType.percentOfBudget,
        percentageRate: 5,
        createdAt: now,
        updatedAt: now,
      ),
      ProjectAssignment(
        id: 'a4',
        projectId: 'p1',
        teamMemberId: 'm4',
        assignmentRole: AssignmentRole.collaborator,
        compensationType: CompensationType.percentOfProfit,
        percentageRate: 20,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final payouts = [
      MemberPayout(
        id: 'po1',
        assignmentId: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        amount: 400,
        currency: 'USD',
        status: PayoutStatus.paid,
        createdAt: now,
      ),
    ];

    final infra = [
      InfraAsset(
        id: 'i1',
        projectId: 'p1',
        assetType: InfraAssetType.vps,
        name: 'VPS',
        provider: 'DO',
        renewalDate: now.add(const Duration(days: 20)),
        billingCycle: BillingCycle.monthly,
        cost: 100,
        currency: 'USD',
        paidBy: PaidBy.agency,
        createdAt: now,
        updatedAt: now,
      ),
      InfraAsset(
        id: 'i2',
        projectId: 'p1',
        assetType: InfraAssetType.domain,
        name: 'client-domain.com',
        provider: 'Cloudflare',
        renewalDate: now.add(const Duration(days: 40)),
        billingCycle: BillingCycle.yearly,
        cost: 20,
        currency: 'USD',
        paidBy: PaidBy.client, // NOT an agency expense
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final afs = calc.calculateProjectAssignments(
      project: project,
      totalCollected: 2000,
      agencyInfraExpenses: 100,
      assignments: assignments,
      payouts: payouts,
    );

    // a1: fixed 1000, paid 400, remaining 600
    expect(afs[0].accruedAmount, 1000);
    expect(afs[0].remainingPayable, 600);
    // a2: 10% of collected (2000) = 200; projected at 5000 = 500
    expect(afs[1].accruedAmount, 200);
    expect(afs[1].projectedAmount, 500);
    // a3: 5% of budget (5000) = 250
    expect(afs[2].accruedAmount, 250);
    // a4 accrued: 20% of max(0, 2000 - 100 - (1000+200+250)) = 20% of 450 = 90
    expect(afs[3].accruedAmount, 90);
    // a4 projected: 20% of max(0, 5000 - 100 - (1000+500+250)) = 20% of 3150 = 630
    expect(afs[3].projectedAmount, 630);

    final fin = calc.calculateProjectFinancials(
      project: project,
      payments: payments,
      assignments: assignments,
      payouts: payouts,
      infraAssets: infra,
    );

    expect(fin.totalReceived, 2000);
    expect(fin.remainingFromClient, 3000);
    expect(fin.agencyInfraCost, 100);
    // actualNetProfit = 2000 - 400 (paid) - 100 (agency infra) = 1500
    expect(fin.actualNetProfit, 1500);
    expect(fin.totalAccruedTeamCost, 1540);
    // totalProjectedTeamCost = 1000 + 500 + 250 + 630 = 2380
    expect(fin.totalProjectedTeamCost, 2380);
    // projectedNetProfit = 5000 - 2380 - 100 = 2520
    expect(fin.projectedNetProfit, 2520);
  });

  test('clamps overpayments to zero remaining payable and zeros receivable for cancelled projects', () {
    final cancelled = project.copyWith(status: ProjectStatus.cancelled);
    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Partial before cancel',
        amount: 1000,
        currency: 'USD',
        status: PaymentStatus.received,
        createdAt: now,
      ),
    ];
    final assignments = [
      ProjectAssignment(
        id: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        assignmentRole: AssignmentRole.developer,
        compensationType: CompensationType.fixed,
        fixedAmount: 500,
        createdAt: now,
        updatedAt: now,
      ),
    ];
    final payouts = [
      MemberPayout(
        id: 'po1',
        assignmentId: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        amount: 650, // Overpaid
        currency: 'USD',
        status: PayoutStatus.paid,
        createdAt: now,
      ),
    ];

    final afs = calc.calculateProjectAssignments(
      project: cancelled,
      totalCollected: 1000,
      agencyInfraExpenses: 0,
      assignments: assignments,
      payouts: payouts,
    );
    expect(afs.first.remainingPayable, 0);

    final fin = calc.calculateProjectFinancials(
      project: cancelled,
      payments: payments,
      assignments: assignments,
      payouts: payouts,
      infraAssets: const [],
    );
    expect(fin.remainingFromClient, 0);
    expect(fin.actualNetProfit, 350);
    expect(fin.projectedNetProfit, 350);
  });

  test('includes auditable extra costs in totalBudget, remaining, ratio, and percentOfBudget', () {
    final extraCosts = [
      ProjectExtraCost(
        id: 'ec1',
        projectId: 'p1',
        title: 'Stripe Connect Marketplace Module',
        category: ExtraCostCategory.featureRequest,
        amount: 1200,
        currency: 'USD',
        incurredDate: now,
        createdAt: now,
        updatedAt: now,
      ),
      ProjectExtraCost(
        id: 'ec2',
        projectId: 'p1',
        title: 'Rush Deployment Weekend Support',
        category: ExtraCostCategory.urgentDelivery,
        amount: 800,
        currency: 'USD',
        incurredDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Initial Base Paid',
        amount: 5000,
        currency: 'USD',
        status: PaymentStatus.received,
        createdAt: now,
      ),
    ];

    final assignments = [
      ProjectAssignment(
        id: 'a1',
        projectId: 'p1',
        teamMemberId: 'm1',
        assignmentRole: AssignmentRole.leadReferrer,
        compensationType: CompensationType.percentOfBudget,
        percentageRate: 10,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final fin = calc.calculateProjectFinancials(
      project: project,
      payments: payments,
      assignments: assignments,
      payouts: const [],
      infraAssets: const [],
      extraCosts: extraCosts,
    );

    expect(fin.agreedBudget, 5000);
    expect(fin.extraCostsTotal, 2000);
    expect(fin.totalBudget, 7000);
    expect(fin.remainingFromClient, 2000);
    expect(fin.collectedRatio, closeTo(5000 / 7000, 0.0001));
    // 10% of 7000 total budget = 700
    expect(fin.totalAccruedTeamCost, 700);
    // projectedNetProfit = 7000 - 700 = 6300
    expect(fin.projectedNetProfit, 6300);
  });
}
