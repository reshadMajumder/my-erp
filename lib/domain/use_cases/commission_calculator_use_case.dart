import 'dart:math';

import '../models/expense.dart';
import '../models/infra_asset.dart';
import '../models/payment.dart';
import '../models/project.dart';
import '../models/team.dart';

class CommissionCalculatorUseCase {
  const CommissionCalculatorUseCase();

  AssignmentFinancials calculateAssignment({
    required ProjectAssignment assignment,
    required String currency,
    required double agreedBudget,
    required double totalCollected,
    required double agencyInfraExpenses,
    double projectExpenses = 0.0,
    required double otherFixedCosts,
    double? projectedOtherFixedCosts,
    required double totalPaidToMember,
  }) {
    final accrued = _computeAmount(
      assignment: assignment,
      revenueBase: totalCollected,
      agreedBudget: agreedBudget,
      agencyInfraExpenses: agencyInfraExpenses + projectExpenses,
      otherFixedCosts: otherFixedCosts,
    );

    final projected = _computeAmount(
      assignment: assignment,
      revenueBase: agreedBudget,
      agreedBudget: agreedBudget,
      agencyInfraExpenses: agencyInfraExpenses + projectExpenses,
      otherFixedCosts: projectedOtherFixedCosts ?? otherFixedCosts,
    );

    final remaining = max(0.0, accrued - totalPaidToMember);

    return AssignmentFinancials(
      assignment: assignment,
      currency: currency,
      accruedAmount: _roundMoney(accrued),
      projectedAmount: _roundMoney(projected),
      paidAmount: _roundMoney(totalPaidToMember),
      remainingPayable: _roundMoney(remaining),
    );
  }

  double _computeAmount({
    required ProjectAssignment assignment,
    required double revenueBase,
    required double agreedBudget,
    required double agencyInfraExpenses,
    required double otherFixedCosts,
  }) {
    switch (assignment.compensationType) {
      case CompensationType.fixed:
        return assignment.fixedAmount;
      case CompensationType.percentOfBudget:
        return agreedBudget * (assignment.percentageRate / 100.0);
      case CompensationType.percentOfCollected:
        return revenueBase * (assignment.percentageRate / 100.0);
      case CompensationType.percentOfProfit:
        final profitBase =
            max(0.0, revenueBase - agencyInfraExpenses - otherFixedCosts);
        return profitBase * (assignment.percentageRate / 100.0);
    }
  }

  double _sumNonProfitCosts(
    List<ProjectAssignment> projectAssignments, {
    required double agreedBudget,
    required double revenueBase,
  }) {
    return projectAssignments
        .where((a) => a.compensationType != CompensationType.percentOfProfit)
        .fold<double>(0.0, (sum, a) {
      switch (a.compensationType) {
        case CompensationType.fixed:
          return sum + a.fixedAmount;
        case CompensationType.percentOfBudget:
          return sum + (agreedBudget * (a.percentageRate / 100.0));
        case CompensationType.percentOfCollected:
          return sum + (revenueBase * (a.percentageRate / 100.0));
        case CompensationType.percentOfProfit:
          return sum;
      }
    });
  }

  List<AssignmentFinancials> calculateProjectAssignments({
    required Project project,
    required double totalCollected,
    required double agencyInfraExpenses,
    required List<ProjectAssignment> assignments,
    required List<MemberPayout> payouts,
    List<ProjectExtraCost> extraCosts = const [],
    List<ExpenseEntry> expenses = const [],
  }) {
    final extraCostsTotal = extraCosts
        .where((e) => e.projectId == project.id)
        .fold<double>(0.0, (sum, e) => sum + e.amount);
    final projectExpensesTotal = expenses
        .where((e) => e.projectId == project.id)
        .fold<double>(0.0, (sum, e) => sum + e.amount);
    final effectiveBudget = project.agreedBudget + extraCostsTotal;

    final projectAssignments =
        assignments.where((a) => a.projectId == project.id).toList();

    final accruedOtherCosts = _sumNonProfitCosts(
      projectAssignments,
      agreedBudget: effectiveBudget,
      revenueBase: totalCollected,
    );

    final projectedOtherCosts = _sumNonProfitCosts(
      projectAssignments,
      agreedBudget: effectiveBudget,
      revenueBase: effectiveBudget,
    );

    final paidByAssignment = <String, double>{};
    for (final p in payouts) {
      if (p.projectId == project.id && p.isPaid) {
        paidByAssignment[p.assignmentId] =
            (paidByAssignment[p.assignmentId] ?? 0.0) + p.amount;
      }
    }

    return projectAssignments.map((a) {
      return calculateAssignment(
        assignment: a,
        currency: project.currency,
        agreedBudget: effectiveBudget,
        totalCollected: totalCollected,
        agencyInfraExpenses: agencyInfraExpenses,
        projectExpenses: projectExpensesTotal,
        otherFixedCosts: accruedOtherCosts,
        projectedOtherFixedCosts: projectedOtherCosts,
        totalPaidToMember: paidByAssignment[a.id] ?? 0.0,
      );
    }).toList();
  }

  ProjectFinancials calculateProjectFinancials({
    required Project project,
    required List<ClientPayment> payments,
    required List<ProjectAssignment> assignments,
    required List<MemberPayout> payouts,
    required List<InfraAsset> infraAssets,
    List<ProjectExtraCost> extraCosts = const [],
    List<ExpenseEntry> expenses = const [],
  }) {
    final extraCostsTotal = extraCosts
        .where((e) => e.projectId == project.id)
        .fold<double>(0.0, (sum, e) => sum + e.amount);
    final projectExpensesTotal = expenses
        .where((e) => e.projectId == project.id)
        .fold<double>(0.0, (sum, e) => sum + e.amount);
    final totalBudget = project.agreedBudget + extraCostsTotal;

    final projectPayments = payments.where((p) => p.projectId == project.id);
    final totalReceived = projectPayments
        .where((p) => p.status == PaymentStatus.received)
        .fold<double>(0.0, (sum, p) => sum + p.amount);
    final totalPlanned = projectPayments
        .where((p) => p.status == PaymentStatus.planned)
        .fold<double>(0.0, (sum, p) => sum + p.amount);
    final isCancelled = project.status == ProjectStatus.cancelled;
    final remainingFromClient =
        isCancelled ? 0.0 : max(0.0, totalBudget - totalReceived);

    final agencyInfraCost = infraAssets
        .where(
          (i) =>
              i.projectId == project.id &&
              i.status == InfraStatus.active &&
              i.isAgencyExpense,
        )
        .fold<double>(0.0, (sum, i) => sum + i.cost);

    final assignmentFinancials = calculateProjectAssignments(
      project: project,
      totalCollected: totalReceived,
      agencyInfraExpenses: agencyInfraCost,
      assignments: assignments,
      payouts: payouts,
      extraCosts: extraCosts,
      expenses: expenses,
    );

    final totalAccrued = assignmentFinancials.fold<double>(
      0.0,
      (sum, af) => sum + af.accruedAmount,
    );
    final totalProjectedTeam = assignmentFinancials.fold<double>(
      0.0,
      (sum, af) => sum + af.projectedAmount,
    );
    final totalPaid = assignmentFinancials.fold<double>(
      0.0,
      (sum, af) => sum + af.paidAmount,
    );
    final totalOwed = assignmentFinancials.fold<double>(
      0.0,
      (sum, af) => sum + af.remainingPayable,
    );

    final actualNetProfit =
        totalReceived - totalPaid - projectExpensesTotal - agencyInfraCost;
    final projectedNetProfit = isCancelled
        ? actualNetProfit
        : totalBudget - totalProjectedTeam - projectExpensesTotal - agencyInfraCost;

    return ProjectFinancials(
      projectId: project.id,
      agreedBudget: _roundMoney(project.agreedBudget),
      extraCostsTotal: _roundMoney(extraCostsTotal),
      currency: project.currency,
      totalReceived: _roundMoney(totalReceived),
      totalPlanned: _roundMoney(totalPlanned),
      remainingFromClient: _roundMoney(remainingFromClient),
      totalAccruedTeamCost: _roundMoney(totalAccrued),
      totalProjectedTeamCost: _roundMoney(totalProjectedTeam),
      totalPaidTeamCost: _roundMoney(totalPaid),
      totalOwedTeamCost: _roundMoney(totalOwed),
      projectExpensesTotal: _roundMoney(projectExpensesTotal),
      agencyInfraCost: _roundMoney(agencyInfraCost),
      actualNetProfit: _roundMoney(actualNetProfit),
      projectedNetProfit: _roundMoney(projectedNetProfit),
    );
  }

  double _roundMoney(double value) => (value * 100).roundToDouble() / 100;
}
