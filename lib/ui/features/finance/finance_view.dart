import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/payment.dart';
import '../../../domain/models/team.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/currency_text.dart';
import '../../core/widgets/empty_state_view.dart';
import '../../core/widgets/status_badge.dart';
import '../projects/dialogs/payment_form_dialog.dart';
import 'dialogs/expense_form_dialog.dart';
import 'dialogs/income_form_dialog.dart';

class FinanceView extends StatefulWidget {
  const FinanceView({super.key, required this.store});

  final ErpStore store;

  @override
  State<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends State<FinanceView> {
  String _paymentFilter = 'all';
  String _expenseFilter = 'all';

  Future<void> _addPayment() async {
    if (widget.store.projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a project first.')),
      );
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PaymentFormDialog(store: widget.store),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  Future<void> _addOrEditExpense({
    ExpenseEntry? existing,
    ExpenseScope? initialScope,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExpenseFormDialog(
        store: widget.store,
        existing: existing,
        initialScope: initialScope,
      ),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  Future<void> _addOrEditIncome([IncomeEntry? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => IncomeFormDialog(
        store: widget.store,
        existing: existing,
      ),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  Future<void> _openQuickAddMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: ctx.erpColors.profitGreenBg,
                child: Icon(
                  Icons.add_card_rounded,
                  color: ctx.erpColors.profitGreen,
                ),
              ),
              title: const Text(
                'Record Client Payment',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Money coming in from a project client'),
              onTap: () => Navigator.of(ctx).pop('payment'),
            ),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: ctx.erpColors.dangerRoseBg,
                child: Icon(
                  Icons.shopping_bag_outlined,
                  color: ctx.erpColors.dangerRose,
                ),
              ),
              title: const Text(
                'Add Expense / Withdrawal',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Project cost, tool, withdrawal, or job cost'),
              onTap: () => Navigator.of(ctx).pop('expense'),
            ),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: ctx.erpColors.infoBlueBg,
                child: Icon(
                  Icons.work_outline_rounded,
                  color: ctx.erpColors.infoBlue,
                ),
              ),
              title: const Text(
                'Record Salary / Income',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Part-time salary, bonus, or retainer'),
              onTap: () => Navigator.of(ctx).pop('income'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'payment') await _addPayment();
    if (choice == 'expense') await _addOrEditExpense();
    if (choice == 'income') await _addOrEditIncome();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final c = context.erpColors;
          final theme = Theme.of(context);
          final currency = widget.store.settings.defaultCurrency;
          final pad = MediaQuery.sizeOf(context).width < 600 ? 14.0 : 20.0;

          final filteredPayments = widget.store.payments.where((p) {
            if (_paymentFilter == 'received') return p.isReceived;
            if (_paymentFilter == 'planned') return p.isPlanned;
            return true;
          }).toList();

          final filteredExpenses = widget.store.expenses.where((e) {
            return switch (_expenseFilter) {
              'global' => e.isGlobalExpense && !e.isOwnerWithdrawal,
              'withdraw' => e.isOwnerWithdrawal,
              'job' => e.scope == ExpenseScope.salaryExpense,
              'project' => e.isProjectExpense,
              _ => true,
            };
          }).toList();

          final totalExpenses = widget.store.expenses
              .fold<double>(0.0, (s, e) => s + e.amount);
          final totalProjExp = widget.store.expenses
              .where((e) => e.isProjectExpense)
              .fold<double>(0.0, (s, e) => s + e.amount);
          final totalWithdrawals = widget.store.expenses
              .where((e) => e.isOwnerWithdrawal)
              .fold<double>(0.0, (s, e) => s + e.amount);
          final totalToolsGlobal = widget.store.expenses
              .where((e) => e.isGlobalExpense && !e.isOwnerWithdrawal)
              .fold<double>(0.0, (s, e) => s + e.amount);

          final totalSalaryReceived = widget.store.incomes
              .where((i) => i.isReceived)
              .fold<double>(0.0, (s, i) => s + i.amount);
          final totalSalaryExpected = widget.store.incomes
              .where((i) => !i.isReceived)
              .fold<double>(0.0, (s, i) => s + i.amount);
          final totalJobExpenses = widget.store.expenses
              .where((e) => e.scope == ExpenseScope.salaryExpense)
              .fold<double>(0.0, (s, e) => s + e.amount);
          final netTakeHomeSalary = totalSalaryReceived - totalJobExpenses;

          return Scaffold(
            backgroundColor: Colors.transparent,
            floatingActionButton: FloatingActionButton(
              tooltip: 'Add financial entry',
              onPressed: _openQuickAddMenu,
              child: const Icon(Icons.add),
            ),
            body: Padding(
              padding: EdgeInsets.all(pad),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        tabs: [
                          Tab(text: 'Payments'),
                          Tab(text: 'Expenses'),
                          Tab(text: 'Salary'),
                          Tab(text: 'Payouts'),
                          Tab(text: 'Profit'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: TabBarView(
                          children: [
                            // Tab 1: Client Payments
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    ChoiceChip(
                                      label: Text(
                                        'All (${widget.store.payments.length})',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      selected: _paymentFilter == 'all',
                                      onSelected: (_) => setState(
                                        () => _paymentFilter = 'all',
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Received'),
                                      visualDensity: VisualDensity.compact,
                                      selected: _paymentFilter == 'received',
                                      onSelected: (_) => setState(
                                        () => _paymentFilter = 'received',
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Planned'),
                                      visualDensity: VisualDensity.compact,
                                      selected: _paymentFilter == 'planned',
                                      onSelected: (_) => setState(
                                        () => _paymentFilter = 'planned',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: filteredPayments.isEmpty
                                      ? EmptyStateView(
                                          icon: Icons.payments_outlined,
                                          title: 'No payments yet',
                                          actionLabel: 'Record Payment',
                                          onAction: _addPayment,
                                        )
                                      : Align(
                                          alignment: Alignment.topCenter,
                                          child: Card(
                                            clipBehavior: Clip.antiAlias,
                                            child: ListView.separated(
                                              padding: const EdgeInsets.only(
                                                bottom: 84,
                                              ),
                                              shrinkWrap: true,
                                              itemCount:
                                                  filteredPayments.length,
                                              separatorBuilder: (_, _) =>
                                                  const Divider(height: 1),
                                              itemBuilder: (context, idx) {
                                                final p = filteredPayments[idx];
                                                return InkWell(
                                                  onTap: () => context.go(
                                                    '/projects/${p.projectId}?tab=2',
                                                  ),
                                                  child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 16,
                                                      vertical: 12,
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Text(
                                                                p.label,
                                                                style:
                                                                    const TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  fontSize: 14,
                                                                ),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                              Text(
                                                                [
                                                                  p.projectTitle ??
                                                                      'Project',
                                                                  if (p.paidAt !=
                                                                      null)
                                                                    formatDate(
                                                                      p.paidAt!,
                                                                    )
                                                                  else if (p
                                                                          .dueDate !=
                                                                      null)
                                                                    'Due ${formatDate(p.dueDate!)}',
                                                                ].join(' · '),
                                                                style: theme
                                                                    .textTheme
                                                                    .bodySmall
                                                                    ?.copyWith(
                                                                  color: theme
                                                                      .colorScheme
                                                                      .onSurfaceVariant,
                                                                ),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 10,
                                                        ),
                                                        Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .end,
                                                          children: [
                                                            CurrencyText(
                                                              p.amount,
                                                              currency:
                                                                  p.currency,
                                                              style: TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: p.isReceived
                                                                    ? c.profitGreen
                                                                    : c.warningAmber,
                                                              ),
                                                            ),
                                                            Text(
                                                              p.status.label,
                                                              style: TextStyle(
                                                                fontSize: 10.5,
                                                                color: theme
                                                                    .colorScheme
                                                                    .onSurfaceVariant,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        if (p.status ==
                                                            PaymentStatus
                                                                .planned)
                                                          IconButton(
                                                            visualDensity:
                                                                VisualDensity
                                                                    .compact,
                                                            tooltip:
                                                                'Mark Received',
                                                            onPressed:
                                                                () async {
                                                              await widget.store
                                                                  .paymentRepo
                                                                  .markPaymentReceived(
                                                                id: p.id,
                                                              );
                                                              await widget.store
                                                                  .refreshAll();
                                                            },
                                                            icon: Icon(
                                                              Icons
                                                                  .check_circle_outline,
                                                              color:
                                                                  c.profitGreen,
                                                              size: 20,
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),

                            // Tab 2: Global & Project Expenses / Withdrawals
                            ListView(
                              padding: const EdgeInsets.only(bottom: 84),
                              children: [
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Total Spent',
                                            value: formatCurrency(
                                              totalExpenses,
                                              currency,
                                              compact: true,
                                            ),
                                            color: totalExpenses > 0
                                                ? c.dangerRose
                                                : null,
                                          ),
                                        ),
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Project',
                                            value: formatCurrency(
                                              totalProjExp,
                                              currency,
                                              compact: true,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Tools/Global',
                                            value: formatCurrency(
                                              totalToolsGlobal,
                                              currency,
                                              compact: true,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Withdrawals',
                                            value: formatCurrency(
                                              totalWithdrawals,
                                              currency,
                                              compact: true,
                                            ),
                                            color: totalWithdrawals > 0
                                                ? c.warningAmber
                                                : null,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    for (final (key, label) in const [
                                      ('all', 'All'),
                                      ('global', 'Global / Tools'),
                                      ('withdraw', 'Withdrawals'),
                                      ('job', 'Job Costs'),
                                      ('project', 'Project'),
                                    ])
                                      ChoiceChip(
                                        label: Text(label),
                                        visualDensity: VisualDensity.compact,
                                        selected: _expenseFilter == key,
                                        onSelected: (_) => setState(
                                          () => _expenseFilter = key,
                                        ),
                                      ),
                                    TextButton.icon(
                                      onPressed: () => _addOrEditExpense(),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Add Expense'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (filteredExpenses.isEmpty)
                                  EmptyStateView(
                                    icon: Icons.shopping_bag_outlined,
                                    title: 'No expenses recorded yet',
                                    message:
                                        'Track software tools, personal withdrawals, job costs, or client pass-through expenses.',
                                    actionLabel: 'Add Expense',
                                    onAction: () => _addOrEditExpense(),
                                  )
                                else
                                  Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      children: [
                                        for (var i = 0;
                                            i < filteredExpenses.length;
                                            i++) ...[
                                          if (i > 0) const Divider(height: 1),
                                          _ExpenseListRow(
                                            expense: filteredExpenses[i],
                                            onEdit: () => _addOrEditExpense(
                                              existing: filteredExpenses[i],
                                            ),
                                            onDelete: () async {
                                              await widget.store.expenseRepo
                                                  .deleteExpense(
                                                filteredExpenses[i].id,
                                              );
                                              await widget.store.refreshAll();
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),

                            // Tab 3: Part-Time Salary & Other Income
                            ListView(
                              padding: const EdgeInsets.only(bottom: 84),
                              children: [
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Received',
                                            value: formatCurrency(
                                              totalSalaryReceived,
                                              currency,
                                              compact: true,
                                            ),
                                            color: c.profitGreen,
                                          ),
                                        ),
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Expected',
                                            value: formatCurrency(
                                              totalSalaryExpected,
                                              currency,
                                              compact: true,
                                            ),
                                            color: totalSalaryExpected > 0
                                                ? c.warningAmber
                                                : null,
                                          ),
                                        ),
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Job Costs',
                                            value: formatCurrency(
                                              totalJobExpenses,
                                              currency,
                                              compact: true,
                                            ),
                                            color: totalJobExpenses > 0
                                                ? c.dangerRose
                                                : null,
                                          ),
                                        ),
                                        Expanded(
                                          child: _AuditMetric(
                                            label: 'Net Salary',
                                            value: formatCurrency(
                                              netTakeHomeSalary,
                                              currency,
                                              compact: true,
                                            ),
                                            color: netTakeHomeSalary >= 0
                                                ? c.profitGreen
                                                : c.dangerRose,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () => _addOrEditIncome(),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text('Add Salary / Income'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => _addOrEditExpense(
                                        initialScope:
                                            ExpenseScope.salaryExpense,
                                      ),
                                      icon: const Icon(
                                        Icons.receipt_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Add Job Expense'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (widget.store.incomes.isEmpty)
                                  EmptyStateView(
                                    icon: Icons.work_outline_rounded,
                                    title: 'No salary or income entries yet',
                                    message:
                                        'Track part-time job salaries, expected paychecks, bonuses, and net take-home after job expenses.',
                                    actionLabel: 'Add Salary',
                                    onAction: () => _addOrEditIncome(),
                                  )
                                else
                                  Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      children: [
                                        for (var i = 0;
                                            i < widget.store.incomes.length;
                                            i++) ...[
                                          if (i > 0) const Divider(height: 1),
                                          _IncomeListRow(
                                            income: widget.store.incomes[i],
                                            onMarkReceived: widget
                                                    .store.incomes[i].isReceived
                                                ? null
                                                : () async {
                                                    await widget
                                                        .store.expenseRepo
                                                        .markIncomeReceived(
                                                      widget
                                                          .store.incomes[i].id,
                                                    );
                                                    await widget.store
                                                        .refreshAll();
                                                  },
                                            onEdit: () => _addOrEditIncome(
                                              widget.store.incomes[i],
                                            ),
                                            onDelete: () async {
                                              await widget.store.expenseRepo
                                                  .deleteIncome(
                                                widget.store.incomes[i].id,
                                              );
                                              await widget.store.refreshAll();
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),

                            // Tab 4: Team Payouts
                            widget.store.assignmentFinancials.isEmpty
                                ? const EmptyStateView(
                                    icon: Icons.groups_outlined,
                                    title: 'No payouts yet',
                                  )
                                : Align(
                                    alignment: Alignment.topCenter,
                                    child: Card(
                                      clipBehavior: Clip.antiAlias,
                                      child: ListView.separated(
                                        padding: const EdgeInsets.only(
                                          bottom: 84,
                                        ),
                                        shrinkWrap: true,
                                        itemCount: widget
                                            .store.assignmentFinancials.length,
                                        separatorBuilder: (_, _) =>
                                            const Divider(height: 1),
                                        itemBuilder: (context, idx) {
                                          final af = widget
                                              .store.assignmentFinancials[idx];
                                          final a = af.assignment;
                                          final rule = a.compensationType ==
                                                  CompensationType.fixed
                                              ? formatCurrency(
                                                  a.fixedAmount,
                                                  af.currency,
                                                  compact: true,
                                                )
                                              : '${a.percentageRate}%';
                                          return InkWell(
                                            onTap: () => context.go(
                                              '/projects/${a.projectId}?tab=3',
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 12,
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          a.teamMemberName ??
                                                              'Member',
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                        Text(
                                                          '${a.projectTitle ?? 'Project'} · $rule',
                                                          style: theme.textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                            color: theme
                                                                .colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.end,
                                                    children: [
                                                      Text(
                                                        af.remainingPayable > 0
                                                            ? 'Owed ${formatCurrency(af.remainingPayable, af.currency, compact: true)}'
                                                            : 'Settled',
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 13,
                                                          color:
                                                              af.remainingPayable >
                                                                      0
                                                                  ? c.dangerRose
                                                                  : c
                                                                      .profitGreen,
                                                        ),
                                                      ),
                                                      Text(
                                                        'Paid ${formatCurrency(af.paidAmount, af.currency, compact: true)}',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),

                            // Tab 5: Profit & Audit (responsive cards on mobile, DataTable on wide)
                            widget.store.projects.isEmpty
                                ? const EmptyStateView(
                                    icon: Icons.bar_chart_rounded,
                                    title: 'No profit data yet',
                                  )
                                : LayoutBuilder(
                                    builder: (context, constraints) {
                                      final totalBase = widget
                                          .store.projectFinancials.values
                                          .fold(
                                        0.0,
                                        (s, x) => s + x.agreedBudget,
                                      );
                                      final totalExtra = widget
                                          .store.projectFinancials.values
                                          .fold(
                                        0.0,
                                        (s, x) => s + x.extraCostsTotal,
                                      );
                                      final totalBudget =
                                          totalBase + totalExtra;
                                      final totalPaidOut = widget
                                          .store.projectFinancials.values
                                          .fold(
                                        0.0,
                                        (s, x) => s + x.totalPaidTeamCost,
                                      );
                                      final totalProjExpense = widget
                                          .store.projectFinancials.values
                                          .fold(
                                        0.0,
                                        (s, x) => s + x.projectExpensesTotal,
                                      );
                                      final totalInfra = widget
                                          .store.projectFinancials.values
                                          .fold(
                                        0.0,
                                        (s, x) => s + x.agencyInfraCost,
                                      );

                                      if (constraints.maxWidth < 760) {
                                        return ListView(
                                          padding: const EdgeInsets.only(
                                            bottom: 84,
                                          ),
                                          children: [
                                            Card(
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(14),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Portfolio Audit Total',
                                                      style: theme.textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 10),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: _AuditMetric(
                                                            label: 'Base',
                                                            value: formatCurrency(
                                                              totalBase,
                                                              currency,
                                                              compact: true,
                                                            ),
                                                          ),
                                                        ),
                                                        Expanded(
                                                          child: _AuditMetric(
                                                            label: 'Extra',
                                                            value: formatCurrency(
                                                              totalExtra,
                                                              currency,
                                                              compact: true,
                                                            ),
                                                            color:
                                                                totalExtra > 0
                                                                    ? c.warningAmber
                                                                    : null,
                                                          ),
                                                        ),
                                                        Expanded(
                                                          child: _AuditMetric(
                                                            label: 'Total',
                                                            value: formatCurrency(
                                                              totalBudget,
                                                              currency,
                                                              compact: true,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 8),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: _AuditMetric(
                                                            label: 'Collected',
                                                            value: formatCurrency(
                                                              widget.store
                                                                  .totalCollectedAll,
                                                              currency,
                                                              compact: true,
                                                            ),
                                                            color:
                                                                c.profitGreen,
                                                          ),
                                                        ),
                                                        Expanded(
                                                          child: _AuditMetric(
                                                            label: 'Expenses',
                                                            value: formatCurrency(
                                                              totalProjExpense,
                                                              currency,
                                                              compact: true,
                                                            ),
                                                            color:
                                                                totalProjExpense >
                                                                        0
                                                                    ? c.dangerRose
                                                                    : null,
                                                          ),
                                                        ),
                                                        Expanded(
                                                          child: _AuditMetric(
                                                            label: 'Net Profit',
                                                            value: formatCurrency(
                                                              widget.store
                                                                  .totalActualProfitAll,
                                                              currency,
                                                              compact: true,
                                                            ),
                                                            color: widget.store
                                                                        .totalActualProfitAll >=
                                                                    0
                                                                ? c.profitGreen
                                                                : c.dangerRose,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            for (final p
                                                in widget.store.projects)
                                              Builder(
                                                builder: (context) {
                                                  final f = widget.store
                                                      .projectFinancials[p.id];
                                                  if (f == null) {
                                                    return const SizedBox
                                                        .shrink();
                                                  }
                                                  return Card(
                                                    clipBehavior:
                                                        Clip.antiAlias,
                                                    margin:
                                                        const EdgeInsets.only(
                                                      bottom: 10,
                                                    ),
                                                    child: InkWell(
                                                      onTap: () => context.go(
                                                        '/projects/${p.id}?tab=2',
                                                      ),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .all(14),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Row(
                                                              children: [
                                                                Expanded(
                                                                  child: Text(
                                                                    p.title,
                                                                    style:
                                                                        const TextStyle(
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                      fontSize:
                                                                          14.5,
                                                                    ),
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 8,
                                                                ),
                                                                Text(
                                                                  '${f.profitMarginPercent.toStringAsFixed(1)}%',
                                                                  style:
                                                                      TextStyle(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontSize:
                                                                        12.5,
                                                                    color: f.actualNetProfit >=
                                                                            0
                                                                        ? c.profitGreen
                                                                        : c.dangerRose,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            const SizedBox(
                                                              height: 8,
                                                            ),
                                                            Row(
                                                              children: [
                                                                Expanded(
                                                                  child:
                                                                      _AuditMetric(
                                                                    label:
                                                                        'Base',
                                                                    value: formatCurrency(
                                                                      f.agreedBudget,
                                                                      f.currency,
                                                                      compact:
                                                                          true,
                                                                    ),
                                                                  ),
                                                                ),
                                                                Expanded(
                                                                  child:
                                                                      _AuditMetric(
                                                                    label:
                                                                        'Extra',
                                                                    value: formatCurrency(
                                                                      f.extraCostsTotal,
                                                                      f.currency,
                                                                      compact:
                                                                          true,
                                                                    ),
                                                                    color: f.extraCostsTotal >
                                                                            0
                                                                        ? c.warningAmber
                                                                        : null,
                                                                  ),
                                                                ),
                                                                Expanded(
                                                                  child:
                                                                      _AuditMetric(
                                                                    label:
                                                                        'Total',
                                                                    value: formatCurrency(
                                                                      f.totalBudget,
                                                                      f.currency,
                                                                      compact:
                                                                          true,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            const SizedBox(
                                                              height: 6,
                                                            ),
                                                            Row(
                                                              children: [
                                                                Expanded(
                                                                  child:
                                                                      _AuditMetric(
                                                                    label:
                                                                        'Team',
                                                                    value: formatCurrency(
                                                                      f.totalPaidTeamCost,
                                                                      f.currency,
                                                                      compact:
                                                                          true,
                                                                    ),
                                                                  ),
                                                                ),
                                                                Expanded(
                                                                  child:
                                                                      _AuditMetric(
                                                                    label:
                                                                        'Expenses',
                                                                    value: formatCurrency(
                                                                      f.projectExpensesTotal,
                                                                      f.currency,
                                                                      compact:
                                                                          true,
                                                                    ),
                                                                    color: f.projectExpensesTotal >
                                                                            0
                                                                        ? c.dangerRose
                                                                        : null,
                                                                  ),
                                                                ),
                                                                Expanded(
                                                                  child:
                                                                      _AuditMetric(
                                                                    label:
                                                                        'Profit',
                                                                    value: formatCurrency(
                                                                      f.actualNetProfit,
                                                                      f.currency,
                                                                      compact:
                                                                          true,
                                                                    ),
                                                                    color: f.actualNetProfit >=
                                                                            0
                                                                        ? c.profitGreen
                                                                        : c.dangerRose,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                          ],
                                        );
                                      }

                                      return Align(
                                        alignment: Alignment.topCenter,
                                        child: SingleChildScrollView(
                                          padding: const EdgeInsets.only(
                                            bottom: 84,
                                          ),
                                          child: Card(
                                            clipBehavior: Clip.antiAlias,
                                            child: SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: DataTable(
                                                columns: const [
                                                  DataColumn(
                                                    label: Text('Project'),
                                                  ),
                                                  DataColumn(
                                                    label: Text('Base'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Extra'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Total'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Collected'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Team'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Expenses'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Infra'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Profit'),
                                                    numeric: true,
                                                  ),
                                                  DataColumn(
                                                    label: Text('Margin'),
                                                    numeric: true,
                                                  ),
                                                ],
                                                rows: widget.store.projects
                                                    .map((p) {
                                                  final f = widget.store
                                                      .projectFinancials[p.id];
                                                  if (f == null) {
                                                    return DataRow(
                                                      cells: [
                                                        DataCell(Text(p.title)),
                                                        for (var i = 0;
                                                            i < 9;
                                                            i++)
                                                          const DataCell(
                                                            Text('-'),
                                                          ),
                                                      ],
                                                    );
                                                  }
                                                  return DataRow(
                                                    onSelectChanged: (_) =>
                                                        context.go(
                                                      '/projects/${p.id}?tab=2',
                                                    ),
                                                    cells: [
                                                      DataCell(
                                                        Text(
                                                          p.title,
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.agreedBudget,
                                                          currency: f.currency,
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.extraCostsTotal,
                                                          currency: f.currency,
                                                          style: TextStyle(
                                                            color:
                                                                f.extraCostsTotal >
                                                                        0
                                                                    ? c.warningAmber
                                                                    : null,
                                                          ),
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.totalBudget,
                                                          currency: f.currency,
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.totalReceived,
                                                          currency: f.currency,
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.totalPaidTeamCost,
                                                          currency: f.currency,
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.projectExpensesTotal,
                                                          currency: f.currency,
                                                          style: TextStyle(
                                                            color: f.projectExpensesTotal >
                                                                    0
                                                                ? c.dangerRose
                                                                : null,
                                                          ),
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.agencyInfraCost,
                                                          currency: f.currency,
                                                        ),
                                                      ),
                                                      DataCell(
                                                        CurrencyText(
                                                          f.actualNetProfit,
                                                          currency: f.currency,
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: f.actualNetProfit >=
                                                                    0
                                                                ? c.profitGreen
                                                                : c.dangerRose,
                                                          ),
                                                        ),
                                                      ),
                                                      DataCell(
                                                        Text(
                                                          '${f.profitMarginPercent.toStringAsFixed(1)}%',
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: f.actualNetProfit >=
                                                                    0
                                                                ? c.profitGreen
                                                                : c.dangerRose,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  );
                                                }).toList()
                                                  ..add(
                                                    DataRow(
                                                      cells: [
                                                        const DataCell(
                                                          Text(
                                                            'TOTAL',
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            totalBase,
                                                            currency: currency,
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            totalExtra,
                                                            currency: currency,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color:
                                                                  totalExtra > 0
                                                                      ? c.warningAmber
                                                                      : null,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            totalBudget,
                                                            currency: currency,
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            widget.store
                                                                .totalCollectedAll,
                                                            currency: currency,
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            totalPaidOut,
                                                            currency: currency,
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            totalProjExpense,
                                                            currency: currency,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: totalProjExpense >
                                                                      0
                                                                  ? c.dangerRose
                                                                  : null,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            totalInfra,
                                                            currency: currency,
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          CurrencyText(
                                                            widget.store
                                                                .totalActualProfitAll,
                                                            currency: currency,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: widget.store
                                                                          .totalActualProfitAll >=
                                                                      0
                                                                  ? c.profitGreen
                                                                  : c.dangerRose,
                                                            ),
                                                          ),
                                                        ),
                                                        const DataCell(
                                                          Text('—'),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ExpenseListRow extends StatelessWidget {
  const _ExpenseListRow({
    required this.expense,
    required this.onEdit,
    required this.onDelete,
  });

  final ExpenseEntry expense;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final (fg, bg) = switch (expense.scope) {
      ExpenseScope.ownerWithdrawal => (c.warningAmber, c.warningAmberBg),
      ExpenseScope.salaryExpense => (c.infoBlue, c.infoBlueBg),
      ExpenseScope.project => (c.dangerRose, c.dangerRoseBg),
      _ => (
          theme.colorScheme.primary,
          theme.colorScheme.primaryContainer,
        ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  expense.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '-${formatCurrency(expense.amount, expense.currency)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: c.dangerRose,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: expense.projectTitle ?? expense.scope.label,
                      color: fg,
                      backgroundColor: bg,
                    ),
                    Text(
                      [
                        expense.category.label,
                        if (expense.vendor != null &&
                            expense.vendor!.trim().isNotEmpty)
                          expense.vendor!.trim(),
                        formatDate(expense.expenseDate),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit Expense',
                visualDensity: VisualDensity.compact,
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 17),
              ),
              IconButton(
                tooltip: 'Delete Expense',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 17),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IncomeListRow extends StatelessWidget {
  const _IncomeListRow({
    required this.income,
    this.onMarkReceived,
    required this.onEdit,
    required this.onDelete,
  });

  final IncomeEntry income;
  final VoidCallback? onMarkReceived;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  income.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${income.isReceived ? '+' : ''}${formatCurrency(income.amount, income.currency)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: income.isReceived ? c.profitGreen : c.warningAmber,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: income.status.label,
                      color: income.isReceived ? c.profitGreen : c.warningAmber,
                      backgroundColor: income.isReceived
                          ? c.profitGreenBg
                          : c.warningAmberBg,
                    ),
                    Text(
                      [
                        income.sourceType.label,
                        if (income.employerOrSource != null &&
                            income.employerOrSource!.trim().isNotEmpty)
                          income.employerOrSource!.trim(),
                        formatDate(income.receivedDate),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onMarkReceived != null)
                IconButton(
                  tooltip: 'Mark Received',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMarkReceived,
                  icon: Icon(
                    Icons.check_circle_outline,
                    color: c.profitGreen,
                    size: 18,
                  ),
                ),
              IconButton(
                tooltip: 'Edit Income',
                visualDensity: VisualDensity.compact,
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 17),
              ),
              IconButton(
                tooltip: 'Delete Income',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 17),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AuditMetric extends StatelessWidget {
  const _AuditMetric({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
