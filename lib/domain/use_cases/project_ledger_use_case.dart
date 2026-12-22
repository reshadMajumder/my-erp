import '../models/expense.dart';
import '../models/infra_asset.dart';
import '../models/payment.dart';
import '../models/project.dart';
import '../models/team.dart';

enum LedgerEntryKind {
  moneyIn('IN'),
  plannedIn('PENDING'),
  projectExpense('OUT'),
  teamPayout('TEAM'),
  scheduledPayout('DUE'),
  agencyInfra('INFRA'),
  extraCharge('BILL');

  const LedgerEntryKind(this.badge);
  final String badge;
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.kind,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.amount,
    required this.currency,
    required this.signedCashImpact,
    required this.runningBalance,
    required this.isCashFlow,
    required this.sourceId,
    this.isPending = false,
  });

  final String id;
  final LedgerEntryKind kind;
  final DateTime date;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final double amount;
  final String currency;
  final double signedCashImpact;
  final double runningBalance;
  final bool isCashFlow;
  final String sourceId;
  final bool isPending;
}

class ProjectLedgerSummary {
  const ProjectLedgerSummary({
    required this.baseBudget,
    required this.extraChargesTotal,
    required this.totalClientDeal,
    required this.moneyInReceived,
    required this.moneyInPlanned,
    required this.leftToCollect,
    required this.projectExpensesTotal,
    required this.teamPaidTotal,
    required this.agencyInfraTotal,
    required this.totalMoneyOut,
    required this.netProfitInPocket,
    required this.projectedFinalProfit,
    required this.profitMarginPercent,
    required this.entries,
  });

  final double baseBudget;
  final double extraChargesTotal;
  final double totalClientDeal;
  final double moneyInReceived;
  final double moneyInPlanned;
  final double leftToCollect;
  final double projectExpensesTotal;
  final double teamPaidTotal;
  final double agencyInfraTotal;
  final double totalMoneyOut;
  final double netProfitInPocket;
  final double projectedFinalProfit;
  final double profitMarginPercent;
  final List<LedgerEntry> entries;
}

class _RawLedgerEntry {
  const _RawLedgerEntry({
    required this.id,
    required this.kind,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.amount,
    required this.currency,
    required this.signedCashImpact,
    required this.isCashFlow,
    required this.sourceId,
    required this.isPending,
  });

  final String id;
  final LedgerEntryKind kind;
  final DateTime date;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final double amount;
  final String currency;
  final double signedCashImpact;
  final bool isCashFlow;
  final String sourceId;
  final bool isPending;
}

/// Builds a plain-English chronological project ledger passbook with exact
/// running cash balances so anyone (tech or non-tech) can see money in,
/// money out, client extra charges, expenses, and net profit immediately.
class ProjectLedgerUseCase {
  const ProjectLedgerUseCase();

  ProjectLedgerSummary build({
    required Project project,
    required ProjectFinancials financials,
    required List<ClientPayment> payments,
    required List<ProjectExtraCost> extraCosts,
    required List<ExpenseEntry> expenses,
    required List<MemberPayout> payouts,
    required List<InfraAsset> infraAssets,
  }) {
    final raw = <_RawLedgerEntry>[];

    for (final p in payments.where((x) => x.projectId == project.id)) {
      if (p.isReceived) {
        final parts = <String>[
          'Client payment',
          if (p.paymentMethod != null && p.paymentMethod!.trim().isNotEmpty)
            p.paymentMethod!.trim(),
          if (p.referenceNo != null && p.referenceNo!.trim().isNotEmpty)
            'Ref ${p.referenceNo!.trim()}',
        ];
        raw.add(
          _RawLedgerEntry(
            id: 'pay:${p.id}',
            kind: LedgerEntryKind.moneyIn,
            date: p.paidAt ?? p.createdAt,
            title: p.label,
            subtitle: parts.join(' • '),
            badgeLabel: 'IN',
            amount: p.amount,
            currency: p.currency,
            signedCashImpact: p.amount,
            isCashFlow: true,
            sourceId: p.id,
            isPending: false,
          ),
        );
      } else {
        raw.add(
          _RawLedgerEntry(
            id: 'pay:${p.id}',
            kind: LedgerEntryKind.plannedIn,
            date: p.dueDate ?? p.createdAt,
            title: p.label,
            subtitle: 'Expected from client',
            badgeLabel: 'PENDING',
            amount: p.amount,
            currency: p.currency,
            signedCashImpact: 0,
            isCashFlow: false,
            sourceId: p.id,
            isPending: true,
          ),
        );
      }
    }

    for (final ec in extraCosts.where((x) => x.projectId == project.id)) {
      raw.add(
        _RawLedgerEntry(
          id: 'ec:${ec.id}',
          kind: LedgerEntryKind.extraCharge,
          date: ec.incurredDate,
          title: ec.title,
          subtitle: 'Added to client bill • ${ec.category.label}',
          badgeLabel: 'BILL',
          amount: ec.amount,
          currency: ec.currency,
          signedCashImpact: 0,
          isCashFlow: false,
          sourceId: ec.id,
          isPending: false,
        ),
      );
    }

    for (final ex in expenses.where((x) => x.projectId == project.id)) {
      final parts = <String>[
        ex.category.label,
        if (ex.vendor != null && ex.vendor!.trim().isNotEmpty) ex.vendor!.trim(),
        if (ex.paymentMethod != null && ex.paymentMethod!.trim().isNotEmpty)
          ex.paymentMethod!.trim(),
      ];
      raw.add(
        _RawLedgerEntry(
          id: 'exp:${ex.id}',
          kind: LedgerEntryKind.projectExpense,
          date: ex.expenseDate,
          title: ex.title,
          subtitle: parts.join(' • '),
          badgeLabel: 'OUT',
          amount: ex.amount,
          currency: ex.currency,
          signedCashImpact: -ex.amount,
          isCashFlow: true,
          sourceId: ex.id,
          isPending: false,
        ),
      );
    }

    for (final mp in payouts.where((x) => x.projectId == project.id)) {
      if (mp.isPaid) {
        final parts = <String>[
          'Team payout',
          if (mp.paymentMethod != null && mp.paymentMethod!.trim().isNotEmpty)
            mp.paymentMethod!.trim(),
        ];
        raw.add(
          _RawLedgerEntry(
            id: 'po:${mp.id}',
            kind: LedgerEntryKind.teamPayout,
            date: mp.paidAt ?? mp.createdAt,
            title: 'Paid ${mp.teamMemberName ?? 'Member'}',
            subtitle: parts.join(' • '),
            badgeLabel: 'TEAM',
            amount: mp.amount,
            currency: mp.currency,
            signedCashImpact: -mp.amount,
            isCashFlow: true,
            sourceId: mp.id,
            isPending: false,
          ),
        );
      } else {
        raw.add(
          _RawLedgerEntry(
            id: 'po:${mp.id}',
            kind: LedgerEntryKind.scheduledPayout,
            date: mp.dueDate ?? mp.createdAt,
            title: 'Scheduled: ${mp.teamMemberName ?? 'Member'}',
            subtitle: 'Upcoming team payout',
            badgeLabel: 'DUE',
            amount: mp.amount,
            currency: mp.currency,
            signedCashImpact: 0,
            isCashFlow: false,
            sourceId: mp.id,
            isPending: true,
          ),
        );
      }
    }

    for (final ia in infraAssets.where(
      (x) =>
          x.projectId == project.id &&
          x.status == InfraStatus.active &&
          x.isAgencyExpense,
    )) {
      raw.add(
        _RawLedgerEntry(
          id: 'ia:${ia.id}',
          kind: LedgerEntryKind.agencyInfra,
          date: ia.createdAt,
          title: ia.name,
          subtitle: '${ia.assetType.label} • ${ia.provider} (Agency paid)',
          badgeLabel: 'INFRA',
          amount: ia.cost,
          currency: ia.currency,
          signedCashImpact: -ia.cost,
          isCashFlow: true,
          sourceId: ia.id,
          isPending: false,
        ),
      );
    }

    // Oldest -> newest for exact running cash balance.
    raw.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      if (cmp != 0) return cmp;
      return a.id.compareTo(b.id);
    });

    var balance = 0.0;
    final withBalances = <LedgerEntry>[];
    for (final item in raw) {
      if (item.isCashFlow) {
        balance = _round2(balance + item.signedCashImpact);
      }
      withBalances.add(
        LedgerEntry(
          id: item.id,
          kind: item.kind,
          date: item.date,
          title: item.title,
          subtitle: item.subtitle,
          badgeLabel: item.badgeLabel,
          amount: _round2(item.amount),
          currency: item.currency,
          signedCashImpact: _round2(item.signedCashImpact),
          runningBalance: balance,
          isCashFlow: item.isCashFlow,
          sourceId: item.sourceId,
          isPending: item.isPending,
        ),
      );
    }

    // Return newest-first for intuitive statement viewing.
    final newestFirst = withBalances.reversed.toList();

    return ProjectLedgerSummary(
      baseBudget: financials.agreedBudget,
      extraChargesTotal: financials.extraCostsTotal,
      totalClientDeal: financials.totalBudget,
      moneyInReceived: financials.totalReceived,
      moneyInPlanned: financials.totalPlanned,
      leftToCollect: financials.remainingFromClient,
      projectExpensesTotal: financials.projectExpensesTotal,
      teamPaidTotal: financials.totalPaidTeamCost,
      agencyInfraTotal: financials.agencyInfraCost,
      totalMoneyOut: _round2(financials.totalMoneyOut),
      netProfitInPocket: financials.actualNetProfit,
      projectedFinalProfit: financials.projectedNetProfit,
      profitMarginPercent: financials.profitMarginPercent,
      entries: newestFirst,
    );
  }

  double _round2(double v) => (v * 100).roundToDouble() / 100;
}
