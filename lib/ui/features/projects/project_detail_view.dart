import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/infra_asset.dart';
import '../../../domain/models/payment.dart';
import '../../../domain/models/project.dart';
import '../../../domain/models/sprint.dart';
import '../../../domain/models/team.dart';
import '../../../domain/use_cases/project_ledger_use_case.dart';
import '../../../domain/use_cases/sprint_generator_use_case.dart';
import '../../../domain/use_cases/sprint_update_formatter.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/countdown_chip.dart';
import '../../core/widgets/currency_text.dart';
import '../../core/widgets/empty_state_view.dart';
import '../../core/widgets/status_badge.dart';
import '../finance/dialogs/expense_form_dialog.dart';
import 'dialogs/assignment_form_dialog.dart';
import 'dialogs/extra_cost_form_dialog.dart';
import 'dialogs/infra_form_dialog.dart';
import 'dialogs/log_delay_dialog.dart';
import 'dialogs/payment_form_dialog.dart';
import 'dialogs/payout_form_dialog.dart';
import 'dialogs/project_form_dialog.dart';
import 'dialogs/sprint_form_dialog.dart';

class ProjectDetailView extends StatefulWidget {
  const ProjectDetailView({
    super.key,
    required this.store,
    required this.projectId,
    this.initialTab = 0,
  });

  final ErpStore store;
  final String projectId;
  final int initialTab;

  @override
  State<ProjectDetailView> createState() => _ProjectDetailViewState();
}

class _ProjectDetailViewState extends State<ProjectDetailView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final SprintUpdateFormatter _formatter = const SprintUpdateFormatter();

  bool _loadingExtras = true;
  List<SprintGoal> _goals = const [];
  List<SprintUpdate> _updates = const [];
  List<DelayLog> _delayLogs = const [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 4),
    );
    _loadExtras();
  }

  @override
  void didUpdateWidget(covariant ProjectDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      final target = widget.initialTab.clamp(0, 4);
      if (_tabController.index != target) {
        _tabController.animateTo(target);
      }
    }
    if (oldWidget.projectId != widget.projectId) {
      setState(() => _loadingExtras = true);
      _loadExtras();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    try {
      final results = await Future.wait([
        widget.store.sprintRepo.getGoalsByProject(widget.projectId),
        widget.store.sprintRepo.getUpdatesByProject(widget.projectId),
        widget.store.projectRepo.getDelayLogs(widget.projectId),
      ]);
      if (!mounted) return;
      setState(() {
        _goals = results[0] as List<SprintGoal>;
        _updates = results[1] as List<SprintUpdate>;
        _delayLogs = results[2] as List<DelayLog>;
        _loadingExtras = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingExtras = false);
    }
  }

  Future<void> _refreshEverything() async {
    await widget.store.refreshAll();
    await _loadExtras();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final project = widget.store.projects
            .where((p) => p.id == widget.projectId)
            .firstOrNull;
        if (project == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Project')),
            body: EmptyStateView(
              icon: Icons.folder_off_outlined,
              title: 'Project not found',
              message: 'It may have been deleted.',
              actionLabel: 'Back to Projects',
              onAction: () => context.go('/projects'),
            ),
          );
        }

        final financials = widget.store.projectFinancials[project.id];
        final projectSprints = widget.store.sprints
            .where((s) => s.projectId == project.id)
            .toList()
          ..sort((a, b) => a.sprintNumber.compareTo(b.sprintNumber));
        final projectPayments = widget.store.payments
            .where((p) => p.projectId == project.id)
            .toList();
        final projectAssignments = widget.store.assignmentFinancials
            .where((af) => af.assignment.projectId == project.id)
            .toList();
        final projectPayouts = widget.store.payouts
            .where((mp) => mp.projectId == project.id)
            .toList();
        final projectInfra = widget.store.infraAssets
            .where((ia) => ia.projectId == project.id)
            .toList();
        final projectExtraCosts = widget.store.extraCosts
            .where((ec) => ec.projectId == project.id)
            .toList();
        final projectExpenses = widget.store.expenses
            .where((ex) => ex.projectId == project.id)
            .toList();

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/projects'),
            ),
            title: Text(
              project.title,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Edit Project',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  final saved = await showDialog<bool>(
                    context: context,
                    builder: (_) => ProjectFormDialog(
                      store: widget.store,
                      existing: project,
                    ),
                  );
                  if (saved == true) await _refreshEverything();
                },
              ),
              IconButton(
                tooltip: 'Delete Project',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Project?'),
                      content: Text(
                        'Delete "${project.title}" and all linked sprints, payments, and assignments?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await widget.store.projectRepo.deleteProject(project.id);
                    await widget.store.refreshAll();
                    if (context.mounted) context.go('/projects');
                  }
                },
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                const Tab(text: 'Overview'),
                Tab(text: 'Sprints (${projectSprints.length})'),
                const Tab(text: 'Ledger'),
                Tab(text: 'Team (${projectAssignments.length})'),
                Tab(text: 'Domains (${projectInfra.length})'),
              ],
            ),
          ),
          body: _loadingExtras
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _OverviewTab(
                      store: widget.store,
                      project: project,
                      financials: financials,
                      extraCosts: projectExtraCosts,
                      delayLogs: _delayLogs,
                      onOpenLedger: () => _tabController.animateTo(2),
                      onChanged: _refreshEverything,
                    ),
                    _SprintsTab(
                      store: widget.store,
                      project: project,
                      sprints: projectSprints,
                      goals: _goals,
                      updates: _updates,
                      formatter: _formatter,
                      onChanged: _refreshEverything,
                    ),
                    _LedgerTab(
                      store: widget.store,
                      project: project,
                      financials: financials,
                      sprints: projectSprints,
                      payments: projectPayments,
                      extraCosts: projectExtraCosts,
                      expenses: projectExpenses,
                      payouts: projectPayouts,
                      infraAssets: projectInfra,
                      onChanged: _refreshEverything,
                    ),
                    _TeamTab(
                      store: widget.store,
                      project: project,
                      assignments: projectAssignments,
                      payouts: projectPayouts,
                      onChanged: _refreshEverything,
                    ),
                    _InfraTab(
                      store: widget.store,
                      project: project,
                      assets: projectInfra,
                      onChanged: _refreshEverything,
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.store,
    required this.project,
    required this.financials,
    required this.extraCosts,
    required this.delayLogs,
    required this.onOpenLedger,
    required this.onChanged,
  });

  final ErpStore store;
  final Project project;
  final ProjectFinancials? financials;
  final List<ProjectExtraCost> extraCosts;
  final List<DelayLog> delayLogs;
  final VoidCallback onOpenLedger;
  final Future<void> Function() onChanged;

  Future<void> _openExtraCostForm(
    BuildContext context, [
    ProjectExtraCost? existing,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExtraCostFormDialog(
        store: store,
        project: project,
        existing: existing,
      ),
    );
    if (saved == true) await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final f = financials;
    final pad = MediaQuery.sizeOf(context).width < 600 ? 14.0 : 20.0;

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Timeline Banner
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Timeline',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          CountdownChip(
                            targetDate: project.currentEndDate,
                            isCompleted: project.isFinished,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final blocks = [
                            _InfoBlock(
                              label: 'Client',
                              value: project.clientName ?? '-',
                            ),
                            _InfoBlock(
                              label: 'Start Date',
                              value: formatDate(project.startDate),
                            ),
                            _InfoBlock(
                              label: 'Original End',
                              value: formatDate(project.originalEndDate),
                              strikethrough: project.isDelayed,
                            ),
                            _InfoBlock(
                              label: 'Revised Target',
                              value: formatDate(project.currentEndDate),
                              color: project.isDelayed ? c.warningAmber : null,
                            ),
                            if (project.isDelayed)
                              _InfoBlock(
                                label: 'Total Delay',
                                value: '+${project.totalDelayDays} days',
                                color: c.warningAmber,
                              ),
                          ];
                          if (constraints.maxWidth < 520) {
                            return Wrap(
                              spacing: 14,
                              runSpacing: 12,
                              children: blocks
                                  .map(
                                    (b) => SizedBox(
                                      width: (constraints.maxWidth - 14) / 2,
                                      child: b,
                                    ),
                                  )
                                  .toList(),
                            );
                          }
                          return Wrap(
                            spacing: 24,
                            runSpacing: 12,
                            children: blocks,
                          );
                        },
                      ),
                      if (project.requirements != null &&
                          project.requirements!.isNotEmpty) ...[
                        const Divider(height: 24),
                        Text(
                          'Scope & Requirements',
                          style: theme.textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(project.requirements!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Financial Waterfall (Base + Extra = Total)
              if (f != null)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Money at a Glance',
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            TextButton.icon(
                              onPressed: onOpenLedger,
                              icon: const Icon(
                                Icons.receipt_long_outlined,
                                size: 16,
                              ),
                              label: const Text('Open Full Ledger'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _FinRow('Base Budget', f.agreedBudget, f.currency),
                        if (f.extraCostsTotal > 0)
                          _FinRow(
                            'Extra Client Charges (${extraCosts.length})',
                            f.extraCostsTotal,
                            f.currency,
                            color: c.warningAmber,
                          ),
                        _FinRow(
                          'Total Client Deal',
                          f.totalBudget,
                          f.currency,
                          bold: true,
                        ),
                        const Divider(height: 18),
                        _FinRow('Money In (Received)', f.totalReceived,
                            f.currency,
                            color: c.profitGreen),
                        _FinRow('Left to Collect', f.remainingFromClient,
                            f.currency,
                            color: f.remainingFromClient > 0
                                ? c.warningAmber
                                : null),
                        const Divider(height: 18),
                        _FinRow('Team Paid', f.totalPaidTeamCost, f.currency,
                            color: c.dangerRose),
                        if (f.totalOwedTeamCost > 0)
                          _FinRow('Still Owed to Team', f.totalOwedTeamCost,
                              f.currency,
                              color: c.dangerRose),
                        _FinRow('Project Expenses Paid', f.projectExpensesTotal,
                            f.currency,
                            color: f.projectExpensesTotal > 0
                                ? c.dangerRose
                                : null),
                        _FinRow('Agency-Paid Infra', f.agencyInfraCost,
                            f.currency),
                        const Divider(height: 18),
                        _FinRow(
                          'In Your Pocket (Net Profit)',
                          f.actualNetProfit,
                          f.currency,
                          bold: true,
                          color: f.actualNetProfit >= 0
                              ? c.profitGreen
                              : c.dangerRose,
                        ),
                        _FinRow(
                          'Expected Final Profit',
                          f.projectedNetProfit,
                          f.currency,
                          bold: true,
                          color: f.projectedNetProfit >= 0
                              ? c.infoBlue
                              : c.dangerRose,
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),

              // Extra Costs & Audit Breakdown
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Extra Costs & Audit (${extraCosts.length})',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () => _openExtraCostForm(context),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Cost'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (extraCosts.isEmpty)
                        Text(
                          'No extra costs added yet. Base budget is ${formatCurrency(project.agreedBudget, project.currency)}.',
                          style: theme.textTheme.bodySmall,
                        )
                      else ...[
                        for (var i = 0; i < extraCosts.length; i++) ...[
                          if (i > 0) const Divider(height: 16),
                          _ExtraCostRow(
                            item: extraCosts[i],
                            onEdit: () =>
                                _openExtraCostForm(context, extraCosts[i]),
                            onDelete: () async {
                              await store.projectRepo
                                  .deleteExtraCost(extraCosts[i].id);
                              await onChanged();
                            },
                          ),
                        ],
                        if (f != null) ...[
                          const Divider(height: 20),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Audit: ${formatCurrency(f.agreedBudget, f.currency, compact: true)} base + ${formatCurrency(f.extraCostsTotal, f.currency, compact: true)} extra',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                CurrencyText(
                                  f.totalBudget,
                                  currency: f.currency,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Delay Audit Trail
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delay & Extension History (${delayLogs.length})',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      if (delayLogs.isEmpty)
                        Text(
                          'No delays logged on this project.',
                          style: theme.textTheme.bodySmall,
                        )
                      else
                        for (final dl in delayLogs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                StatusBadge(
                                  label: '+${dl.extraDays}d',
                                  color: c.warningAmber,
                                  backgroundColor: c.warningAmberBg,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dl.reason,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        '${dl.sprintTitle ?? 'Project'} • ${dl.causedBy.label} • '
                                        '${dl.cascadedToFuture ? 'Cascaded' : 'Single sprint'} • '
                                        '${formatDate(dl.createdAt)}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.label,
    required this.value,
    this.color,
    this.strikethrough = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool strikethrough;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: color,
            decoration: strikethrough ? TextDecoration.lineThrough : null,
          ),
        ),
      ],
    );
  }
}

class _ExtraCostRow extends StatelessWidget {
  const _ExtraCostRow({
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final ProjectExtraCost item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                item.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 10),
            CurrencyText(
              item.amount,
              currency: item.currency,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: c.warningAmber,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge(
                    label: item.category.label,
                    color: c.warningAmber,
                    backgroundColor: c.warningAmberBg,
                  ),
                  Text(
                    formatDate(item.incurredDate),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Edit Extra Cost',
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
            IconButton(
              tooltip: 'Delete Extra Cost',
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
            ),
          ],
        ),
        if (item.notes != null && item.notes!.trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            item.notes!.trim(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _FinRow extends StatelessWidget {
  const _FinRow(
    this.label,
    this.amount,
    this.currency, {
    this.color,
    this.bold = false,
  });

  final String label;
  final double amount;
  final String currency;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          CurrencyText(
            amount,
            currency: currency,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color,
              fontSize: bold ? 15.5 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _SprintsTab extends StatelessWidget {
  const _SprintsTab({
    required this.store,
    required this.project,
    required this.sprints,
    required this.goals,
    required this.updates,
    required this.formatter,
    required this.onChanged,
  });

  final ErpStore store;
  final Project project;
  final List<Sprint> sprints;
  final List<SprintGoal> goals;
  final List<SprintUpdate> updates;
  final SprintUpdateFormatter formatter;
  final Future<void> Function() onChanged;

  Future<void> _addSprint(BuildContext context) async {
    final nextNum = sprints.isEmpty
        ? 1
        : (sprints.map((s) => s.sprintNumber).reduce((a, b) => a > b ? a : b) +
            1);
    final suggestedStart = sprints.isEmpty
        ? project.startDate
        : sprints.last.currentEndDate.add(const Duration(days: 1));
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => SprintFormDialog(
        store: store,
        projectId: project.id,
        nextSprintNumber: nextNum,
        suggestedStartDate: suggestedStart,
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _autoSplitSprints(BuildContext context) async {
    final nextNum = sprints.isEmpty
        ? 1
        : (sprints.map((s) => s.sprintNumber).reduce((a, b) => a > b ? a : b) +
            1);
    final start = sprints.isEmpty
        ? project.startDate
        : sprints.last.currentEndDate.add(const Duration(days: 1));
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AutoSplitSprintsDialog(
        store: store,
        project: project,
        startingSprintNumber: nextNum,
        startDate: start,
      ),
    );
    if (saved == true) await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 760;
    final pad = screenWidth < 600 ? 14.0 : 20.0;
    final c = context.erpColors;
    final theme = Theme.of(context);

    final completedSprints = sprints.where((s) => s.isCompleted).length;
    final sprintIds = sprints.map((s) => s.id).toSet();
    final allProjectGoals =
        goals.where((g) => sprintIds.contains(g.sprintId)).toList();
    final completedGoals = allProjectGoals.where((g) => g.isCompleted).length;
    final overallProgress = sprints.isEmpty
        ? 0.0
        : (completedSprints / sprints.length).clamp(0.0, 1.0);
    final activeSprint = sprints.where((s) => !s.isCompleted).firstOrNull;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: isWide || sprints.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _addSprint(context),
              icon: const Icon(Icons.add),
              label: const Text('Add Sprint'),
            ),
      body: sprints.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.flag_outlined,
                            size: 44,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'No sprints defined yet',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Auto-split the project timeline into ready-to-use sprints in one click, or create Sprint 1 manually.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => _autoSplitSprints(context),
                                icon: const Icon(
                                  Icons.auto_fix_high_rounded,
                                  size: 18,
                                ),
                                label: const Text('Auto-Split into Sprints'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _addSprint(context),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Create Sprint 1'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final twoColumn = constraints.maxWidth >= 980;
                    final rowCount =
                        twoColumn ? (sprints.length / 2).ceil() : sprints.length;

                    Widget buildCard(Sprint sprint) => _SprintCard(
                          key: ValueKey(sprint.id),
                          store: store,
                          project: project,
                          allSprints: sprints,
                          sprint: sprint,
                          sprintGoals: goals
                              .where((g) => g.sprintId == sprint.id)
                              .toList(),
                          sprintUpdates: updates
                              .where((u) => u.sprintId == sprint.id)
                              .toList(),
                          formatter: formatter,
                          onChanged: onChanged,
                        );

                    return ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        pad,
                        pad,
                        pad,
                        isWide ? 32 : 96,
                      ),
                      itemCount: rowCount + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Card(
                              child: Padding(
                                padding: EdgeInsets.all(pad),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 10,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '$completedSprints/${sprints.length} Sprints Done · $completedGoals/${allProjectGoals.length} Goals Done',
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            if (activeSprint != null) ...[
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    'Current: ${activeSprint.title}',
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: theme.colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                  CountdownChip(
                                                    targetDate: activeSprint
                                                        .currentEndDate,
                                                    isCompleted: false,
                                                    urgentDays: store
                                                        .settings.sprintWarnDays,
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _autoSplitSprints(context),
                                              icon: const Icon(
                                                Icons.auto_fix_high_rounded,
                                                size: 16,
                                              ),
                                              label: const Text('Auto-Split'),
                                            ),
                                            FilledButton.icon(
                                              onPressed: () =>
                                                  _addSprint(context),
                                              icon: const Icon(
                                                Icons.add,
                                                size: 16,
                                              ),
                                              label: const Text('Add Sprint'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(5),
                                      child: LinearProgressIndicator(
                                        value: overallProgress,
                                        minHeight: 6,
                                        color: c.profitGreen,
                                        backgroundColor: theme
                                            .colorScheme.primaryContainer
                                            .withValues(alpha: 0.45),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }

                        final listIdx = index - 1;
                        if (twoColumn) {
                          final left = sprints[listIdx * 2];
                          final rightIdx = listIdx * 2 + 1;
                          final right =
                              rightIdx < sprints.length ? sprints[rightIdx] : null;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: buildCard(left)),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: right != null
                                      ? buildCard(right)
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          );
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: buildCard(sprints[listIdx]),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
    );
  }
}

class _SprintCard extends StatefulWidget {
  const _SprintCard({
    super.key,
    required this.store,
    required this.project,
    required this.allSprints,
    required this.sprint,
    required this.sprintGoals,
    required this.sprintUpdates,
    required this.formatter,
    required this.onChanged,
  });

  final ErpStore store;
  final Project project;
  final List<Sprint> allSprints;
  final Sprint sprint;
  final List<SprintGoal> sprintGoals;
  final List<SprintUpdate> sprintUpdates;
  final SprintUpdateFormatter formatter;
  final Future<void> Function() onChanged;

  @override
  State<_SprintCard> createState() => _SprintCardState();
}

class _SprintCardState extends State<_SprintCard> {
  final _quickGoalCtrl = TextEditingController();
  bool _addingGoal = false;
  bool _updatingStatus = false;

  @override
  void dispose() {
    _quickGoalCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitQuickGoal() async {
    final text = _quickGoalCtrl.text.trim();
    if (text.isEmpty || _addingGoal) return;
    setState(() => _addingGoal = true);
    try {
      await widget.store.sprintRepo.createGoal(
        sprintId: widget.sprint.id,
        title: text,
        sortOrder: widget.sprintGoals.length,
      );
      _quickGoalCtrl.clear();
      await widget.onChanged();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add goal: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _addingGoal = false);
    }
  }

  Future<void> _changeStatus(SprintStatus status) async {
    if (status == widget.sprint.status || _updatingStatus) return;
    setState(() => _updatingStatus = true);
    try {
      await widget.store.sprintRepo.updateSprintStatus(
        widget.sprint.id,
        status,
      );
      await widget.onChanged();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _copyClientUpdate() async {
    final text = widget.formatter.formatForClient(
      project: widget.project,
      sprint: widget.sprint,
      goals: widget.sprintGoals,
    );
    await Clipboard.setData(ClipboardData(text: text));
    await widget.store.sprintRepo.createUpdate(
      sprintId: widget.sprint.id,
      updateTitle: '${widget.sprint.title} Status Update',
      highlights: text,
      sharedWithClient: true,
    );
    await widget.onChanged();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Client update copied to clipboard & logged in update history!',
          ),
        ),
      );
    }
  }

  Color _statusAccent(ErpSemanticColors c, SprintStatus s) => switch (s) {
        SprintStatus.completed => c.profitGreen,
        SprintStatus.delayed => c.warningAmber,
        SprintStatus.inReview => c.infoBlue,
        SprintStatus.inProgress => c.infoBlue,
        SprintStatus.planned => Theme.of(context).colorScheme.onSurfaceVariant,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final sprint = widget.sprint;
    final sprintGoals = widget.sprintGoals;
    final doneCount = sprintGoals.where((g) => g.isCompleted).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer
                        .withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '#${sprint.sprintNumber}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sprint.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit Sprint',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    final saved = await showDialog<bool>(
                      context: context,
                      builder: (_) => SprintFormDialog(
                        store: widget.store,
                        projectId: widget.project.id,
                        nextSprintNumber: sprint.sprintNumber,
                        suggestedStartDate: sprint.startDate,
                        existing: sprint,
                      ),
                    );
                    if (saved == true) await widget.onChanged();
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'Delete Sprint',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete Sprint?'),
                        content: Text(
                          'Delete "${sprint.title}" and all its goals and updates?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Theme.of(ctx).colorScheme.error,
                            ),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await widget.store.sprintRepo.deleteSprint(sprint.id);
                      await widget.onChanged();
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${formatDate(sprint.startDate)} → ${formatDate(sprint.currentEndDate)}'
                  '${sprint.totalDelayDays > 0 ? ' (orig ${formatMonthDay(sprint.originalEndDate)}, +${sprint.totalDelayDays}d)' : ''}'
                  ' · $doneCount/${sprintGoals.length} goals',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                CountdownChip(
                  targetDate: sprint.currentEndDate,
                  isCompleted: sprint.isCompleted,
                  urgentDays: widget.store.settings.sprintWarnDays,
                ),
              ],
            ),
            if (sprint.summary != null && sprint.summary!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(sprint.summary!, style: const TextStyle(fontSize: 13)),
            ],
            const SizedBox(height: 10),

            // One-tap status switcher
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final status in SprintStatus.values)
                  ChoiceChip(
                    label: Text(
                      status.label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: sprint.status == status
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    selected: sprint.status == status,
                    selectedColor:
                        _statusAccent(c, status).withValues(alpha: 0.16),
                    onSelected: _updatingStatus
                        ? null
                        : (_) => _changeStatus(status),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: sprintGoals.isEmpty ? 0 : doneCount / sprintGoals.length,
                minHeight: 5,
                color: sprint.isCompleted
                    ? c.profitGreen
                    : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),

            // Goals checklist
            for (final g in sprintGoals)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: g.isCompleted,
                title: Text(
                  g.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    decoration:
                        g.isCompleted ? TextDecoration.lineThrough : null,
                  ),
                ),
                secondary: IconButton(
                  tooltip: 'Remove goal',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () async {
                    await widget.store.sprintRepo.deleteGoal(g.id);
                    await widget.onChanged();
                  },
                ),
                onChanged: (val) async {
                  await widget.store.sprintRepo.toggleGoal(g.id, val ?? false);
                  await widget.onChanged();
                },
              ),

            // Inline quick-add goal input
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quickGoalCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submitQuickGoal(),
                    decoration: const InputDecoration(
                      hintText: 'Add a goal & press Enter...',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'Add Goal',
                  onPressed: _addingGoal ? null : _submitQuickGoal,
                  icon: _addingGoal
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add, size: 18),
                ),
              ],
            ),

            // Footer Actions
            const Divider(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!sprint.isCompleted)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final applied = await showDialog<bool>(
                        context: context,
                        builder: (_) => LogDelayDialog(
                          store: widget.store,
                          project: widget.project,
                          allSprints: widget.allSprints,
                          targetSprint: sprint,
                        ),
                      );
                      if (applied == true) await widget.onChanged();
                    },
                    icon: const Icon(Icons.update_rounded, size: 16),
                    label: const Text('Delay (+Days)'),
                  ),
                OutlinedButton.icon(
                  onPressed: _copyClientUpdate,
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(
                    widget.sprintUpdates.isEmpty
                        ? 'Copy Client Update'
                        : 'Copy Update (${widget.sprintUpdates.length})',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AutoSplitSprintsDialog extends StatefulWidget {
  const _AutoSplitSprintsDialog({
    required this.store,
    required this.project,
    required this.startingSprintNumber,
    required this.startDate,
  });

  final ErpStore store;
  final Project project;
  final int startingSprintNumber;
  final DateTime startDate;

  @override
  State<_AutoSplitSprintsDialog> createState() =>
      _AutoSplitSprintsDialogState();
}

class _AutoSplitSprintsDialogState extends State<_AutoSplitSprintsDialog> {
  int _count = 3;
  bool _saving = false;

  List<GeneratedSprintDraft> get _preview =>
      const SprintGeneratorUseCase().generateSprints(
        startDate: widget.startDate,
        endDate: widget.project.currentEndDate,
        count: _count,
        startingSprintNumber: widget.startingSprintNumber,
      );

  Future<void> _apply() async {
    setState(() => _saving = true);
    try {
      for (final draft in _preview) {
        await widget.store.sprintRepo.createSprint(
          projectId: widget.project.id,
          sprintNumber: draft.sprintNumber,
          title: draft.title,
          status: draft.status,
          startDate: draft.startDate,
          endDate: draft.endDate,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to generate sprints: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drafts = _preview;

    return AlertDialog(
      title: const Text('Auto-Split Sprints'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Number of sprints to generate:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final n in const [2, 3, 4, 5, 6])
                      ChoiceChip(
                        label: Text('$n'),
                        selected: _count == n,
                        onSelected: _saving
                            ? null
                            : (_) => setState(() => _count = n),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preview',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final d in drafts)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  d.title,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${formatMonthDay(d.startDate)}–${formatMonthDay(d.endDate)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _apply,
          icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
          label: Text(_saving ? 'Creating...' : 'Create $_count Sprints'),
        ),
      ],
    );
  }
}

class _LedgerTab extends StatefulWidget {
  const _LedgerTab({
    required this.store,
    required this.project,
    required this.financials,
    required this.sprints,
    required this.payments,
    required this.extraCosts,
    required this.expenses,
    required this.payouts,
    required this.infraAssets,
    required this.onChanged,
  });

  final ErpStore store;
  final Project project;
  final ProjectFinancials? financials;
  final List<Sprint> sprints;
  final List<ClientPayment> payments;
  final List<ProjectExtraCost> extraCosts;
  final List<ExpenseEntry> expenses;
  final List<MemberPayout> payouts;
  final List<InfraAsset> infraAssets;
  final Future<void> Function() onChanged;

  @override
  State<_LedgerTab> createState() => _LedgerTabState();
}

class _LedgerTabState extends State<_LedgerTab> {
  static const ProjectLedgerUseCase _ledgerUseCase = ProjectLedgerUseCase();
  String _filter = 'all';

  Future<void> _addPayment() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PaymentFormDialog(
        store: widget.store,
        projectId: widget.project.id,
        projectSprints: widget.sprints,
      ),
    );
    if (saved == true) await widget.onChanged();
  }

  Future<void> _addExpense([ExpenseEntry? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExpenseFormDialog(
        store: widget.store,
        fixedProject: widget.project,
        existing: existing,
      ),
    );
    if (saved == true) await widget.onChanged();
  }

  Future<void> _addExtraCost([ProjectExtraCost? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExtraCostFormDialog(
        store: widget.store,
        project: widget.project,
        existing: existing,
      ),
    );
    if (saved == true) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final pad = MediaQuery.sizeOf(context).width < 600 ? 14.0 : 20.0;
    final f = widget.financials;

    if (f == null) {
      return const Center(child: Text('No ledger data available yet.'));
    }

    final ledger = _ledgerUseCase.build(
      project: widget.project,
      financials: f,
      payments: widget.payments,
      extraCosts: widget.extraCosts,
      expenses: widget.expenses,
      payouts: widget.payouts,
      infraAssets: widget.infraAssets,
    );

    final filtered = ledger.entries.where((e) {
      return switch (_filter) {
        'in' =>
          e.kind == LedgerEntryKind.moneyIn ||
              e.kind == LedgerEntryKind.plannedIn,
        'expenses' =>
          e.kind == LedgerEntryKind.projectExpense ||
              e.kind == LedgerEntryKind.agencyInfra,
        'team' =>
          e.kind == LedgerEntryKind.teamPayout ||
              e.kind == LedgerEntryKind.scheduledPayout,
        'extra' => e.kind == LedgerEntryKind.extraCharge,
        _ => true,
      };
    }).toList();

    final denom = [
      ledger.moneyInReceived,
      ledger.totalMoneyOut,
    ].reduce((a, b) => a > b ? a : b);
    final safeDenom = denom <= 0 ? 1.0 : denom;
    final teamShare = (ledger.teamPaidTotal / safeDenom).clamp(0.0, 1.0);
    final expShare =
        ((ledger.projectExpensesTotal + ledger.agencyInfraTotal) / safeDenom)
            .clamp(0.0, 1.0);
    final profitShare =
        (ledger.netProfitInPocket > 0 ? ledger.netProfitInPocket / safeDenom : 0.0)
            .clamp(0.0, 1.0);

    Widget summaryBox({
      required String label,
      required String value,
      String? meta,
      Color? color,
    }) =>
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (meta != null && meta.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(pad, pad, pad, 36),
        children: [
          // 1. Plain-English 4-Box Summary
          Card(
            child: Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Project Ledger Summary',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final boxes = [
                        summaryBox(
                          label: 'Client Deal',
                          value: formatCurrency(
                            ledger.totalClientDeal,
                            f.currency,
                            compact: true,
                          ),
                          meta: ledger.extraChargesTotal > 0
                              ? 'Base ${formatCurrency(ledger.baseBudget, f.currency, compact: true)} + ${formatCurrency(ledger.extraChargesTotal, f.currency, compact: true)}'
                              : 'Base agreed price',
                        ),
                        summaryBox(
                          label: 'Money In',
                          value: formatCurrency(
                            ledger.moneyInReceived,
                            f.currency,
                            compact: true,
                          ),
                          meta: ledger.leftToCollect > 0
                              ? '${formatCurrency(ledger.leftToCollect, f.currency, compact: true)} left to collect'
                              : 'Fully collected',
                          color: c.profitGreen,
                        ),
                        summaryBox(
                          label: 'Money Out',
                          value: formatCurrency(
                            ledger.totalMoneyOut,
                            f.currency,
                            compact: true,
                          ),
                          meta:
                              'Team ${formatCurrency(ledger.teamPaidTotal, f.currency, compact: true)} · Exp ${formatCurrency(ledger.projectExpensesTotal + ledger.agencyInfraTotal, f.currency, compact: true)}',
                          color: ledger.totalMoneyOut > 0 ? c.dangerRose : null,
                        ),
                        summaryBox(
                          label: 'Your Profit',
                          value: formatCurrency(
                            ledger.netProfitInPocket,
                            f.currency,
                            compact: true,
                          ),
                          meta:
                              '${ledger.profitMarginPercent.toStringAsFixed(0)}% margin in pocket',
                          color: ledger.netProfitInPocket >= 0
                              ? c.profitGreen
                              : c.dangerRose,
                        ),
                      ];

                      if (constraints.maxWidth >= 680) {
                        return Row(
                          children: [
                            for (var i = 0; i < boxes.length; i++) ...[
                              Expanded(child: boxes[i]),
                              if (i < boxes.length - 1)
                                const SizedBox(width: 10),
                            ],
                          ],
                        );
                      }
                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: boxes[0]),
                              const SizedBox(width: 10),
                              Expanded(child: boxes[1]),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: boxes[2]),
                              const SizedBox(width: 10),
                              Expanded(child: boxes[3]),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  // 2. Visual Money Breakdown Bar
                  Text(
                    'Where the received money went',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          if (teamShare > 0)
                            Expanded(
                              flex: (teamShare * 1000).round().clamp(1, 1000),
                              child: ColoredBox(color: c.infoBlue),
                            ),
                          if (expShare > 0)
                            Expanded(
                              flex: (expShare * 1000).round().clamp(1, 1000),
                              child: ColoredBox(color: c.warningAmber),
                            ),
                          if (profitShare > 0)
                            Expanded(
                              flex: (profitShare * 1000).round().clamp(1, 1000),
                              child: ColoredBox(color: c.profitGreen),
                            ),
                          if (teamShare == 0 &&
                              expShare == 0 &&
                              profitShare == 0)
                            Expanded(
                              child: ColoredBox(
                                color: theme.dividerColor.withValues(alpha: 0.4),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      _LegendPill(color: c.profitGreen, label: 'Profit'),
                      _LegendPill(color: c.infoBlue, label: 'Team Paid'),
                      _LegendPill(
                        color: c.warningAmber,
                        label: 'Expenses & Infra',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // 3. Quick Action Bar
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _addPayment,
                        icon: const Icon(Icons.add_card_rounded, size: 17),
                        label: const Text('Money In'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _addExpense,
                        icon: const Icon(
                          Icons.shopping_bag_outlined,
                          size: 17,
                        ),
                        label: const Text('Add Expense'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _addExtraCost,
                        icon: const Icon(Icons.add_circle_outline, size: 17),
                        label: const Text('Extra Charge'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 4. Filter chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (key, label) in const [
                ('all', 'All'),
                ('in', 'Money In'),
                ('expenses', 'Expenses'),
                ('team', 'Team'),
                ('extra', 'Extra Charges'),
              ])
                ChoiceChip(
                  label: Text(label),
                  visualDensity: VisualDensity.compact,
                  selected: _filter == key,
                  onSelected: (_) => setState(() => _filter = key),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // 5. Standard Chronological Passbook Statement
          if (filtered.isEmpty)
            EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'No ledger entries here yet',
              message:
                  'Add client payments, project expenses (with optional pass-through to the client), or extra charges to see your live running balance.',
              actionLabel: 'Record Money In',
              onAction: _addPayment,
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _LedgerRow(
                      entry: filtered[i],
                      onMarkPaymentReceived:
                          filtered[i].kind == LedgerEntryKind.plannedIn
                              ? () async {
                                  await widget.store.paymentRepo
                                      .markPaymentReceived(
                                    id: filtered[i].sourceId,
                                  );
                                  await widget.onChanged();
                                }
                              : null,
                      onEdit: switch (filtered[i].kind) {
                        LedgerEntryKind.projectExpense => () {
                            final match = widget.expenses
                                .where((e) => e.id == filtered[i].sourceId)
                                .firstOrNull;
                            if (match != null) _addExpense(match);
                          },
                        LedgerEntryKind.extraCharge => () {
                            final match = widget.extraCosts
                                .where((e) => e.id == filtered[i].sourceId)
                                .firstOrNull;
                            if (match != null) _addExtraCost(match);
                          },
                        _ => null,
                      },
                      onDelete: switch (filtered[i].kind) {
                        LedgerEntryKind.moneyIn ||
                        LedgerEntryKind.plannedIn => () async {
                            await widget.store.paymentRepo
                                .deletePayment(filtered[i].sourceId);
                            await widget.onChanged();
                          },
                        LedgerEntryKind.projectExpense => () async {
                            await widget.store.expenseRepo
                                .deleteExpense(filtered[i].sourceId);
                            await widget.onChanged();
                          },
                        LedgerEntryKind.extraCharge => () async {
                            await widget.store.projectRepo
                                .deleteExtraCost(filtered[i].sourceId);
                            await widget.onChanged();
                          },
                        _ => null,
                      },
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({
    required this.entry,
    this.onMarkPaymentReceived,
    this.onEdit,
    this.onDelete,
  });

  final LedgerEntry entry;
  final VoidCallback? onMarkPaymentReceived;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);

    final (fg, bg) = switch (entry.kind) {
      LedgerEntryKind.moneyIn => (c.profitGreen, c.profitGreenBg),
      LedgerEntryKind.plannedIn => (c.warningAmber, c.warningAmberBg),
      LedgerEntryKind.projectExpense => (c.dangerRose, c.dangerRoseBg),
      LedgerEntryKind.teamPayout => (c.infoBlue, c.infoBlueBg),
      LedgerEntryKind.scheduledPayout => (c.warningAmber, c.warningAmberBg),
      LedgerEntryKind.agencyInfra => (c.warningAmber, c.warningAmberBg),
      LedgerEntryKind.extraCharge => (
          theme.colorScheme.primary,
          theme.colorScheme.primaryContainer
        ),
    };

    final amountText = entry.isCashFlow
        ? '${entry.signedCashImpact >= 0 ? '+' : '-'}${formatCurrency(entry.amount, entry.currency)}'
        : formatCurrency(entry.amount, entry.currency);

    final amountColor = entry.isCashFlow
        ? (entry.signedCashImpact >= 0 ? c.profitGreen : c.dangerRose)
        : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusBadge(
                label: entry.badgeLabel,
                color: fg,
                backgroundColor: bg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${formatDate(entry.date)} • ${entry.subtitle}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amountText,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: amountColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (entry.isCashFlow)
                    Text(
                      'Bal ${formatCurrency(entry.runningBalance, entry.currency, compact: true)}',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (onMarkPaymentReceived != null ||
              onEdit != null ||
              onDelete != null) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onMarkPaymentReceived != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onMarkPaymentReceived,
                    icon: Icon(
                      Icons.check_circle_outline,
                      color: c.profitGreen,
                      size: 16,
                    ),
                    label: Text(
                      'Mark Received',
                      style: TextStyle(color: c.profitGreen, fontSize: 12),
                    ),
                  ),
                if (onEdit != null)
                  IconButton(
                    tooltip: 'Edit',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    onPressed: onEdit,
                  ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Delete',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline, size: 17),
                    onPressed: onDelete,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TeamTab extends StatelessWidget {
  const _TeamTab({
    required this.store,
    required this.project,
    required this.assignments,
    required this.payouts,
    required this.onChanged,
  });

  final ErpStore store;
  final Project project;
  final List<AssignmentFinancials> assignments;
  final List<MemberPayout> payouts;
  final Future<void> Function() onChanged;

  Future<void> _assign(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AssignmentFormDialog(
        store: store,
        projectId: project.id,
        currency: project.currency,
      ),
    );
    if (saved == true) await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final pad = MediaQuery.sizeOf(context).width < 600 ? 14.0 : 20.0;

    Widget statCell(String label, String value, [Color? color]) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        );

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _assign(context),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Assign Member'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(pad, pad, pad, 96),
        children: [
          if (assignments.isEmpty)
            EmptyStateView(
              icon: Icons.groups_outlined,
              title: 'No team or commission partners assigned',
              message:
                  'Assign a developer (fixed fee) or referral partner (% of budget, collected payments, or net profit).',
              actionLabel: 'Assign Member',
              onAction: () => _assign(context),
            )
          else
            for (final af in assignments) ...[
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Text(
                              af.assignment.teamMemberName ?? 'Member',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label: af.assignment.assignmentRole.label,
                                color: c.infoBlue,
                                backgroundColor: c.infoBlueBg,
                              ),
                              StatusBadge(
                                label: af.assignment.compensationType ==
                                        CompensationType.fixed
                                    ? formatCurrency(
                                        af.assignment.fixedAmount,
                                        af.currency,
                                      )
                                    : '${af.assignment.percentageRate}% ${af.assignment.compensationType.label}',
                                color: c.warningAmber,
                                backgroundColor: c.warningAmberBg,
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          statCell(
                            'Accrued',
                            formatCurrency(af.accruedAmount, af.currency),
                          ),
                          const SizedBox(width: 8),
                          statCell(
                            'Paid Out',
                            formatCurrency(af.paidAmount, af.currency),
                            c.profitGreen,
                          ),
                          const SizedBox(width: 8),
                          statCell(
                            'Owed',
                            formatCurrency(af.remainingPayable, af.currency),
                            af.remainingPayable > 0 ? c.dangerRose : null,
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: () async {
                                    final saved = await showDialog<bool>(
                                      context: context,
                                      builder: (_) => PayoutFormDialog(
                                        store: store,
                                        assignmentFinancials: af,
                                      ),
                                    );
                                    if (saved == true) await onChanged();
                                  },
                                  icon: const Icon(
                                    Icons.payments_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Record Payout'),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove Assignment',
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              await store.teamRepo
                                  .deleteAssignment(af.assignment.id);
                              await onChanged();
                            },
                            icon: const Icon(Icons.delete_outline, size: 18),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          if (payouts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Payout History',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final mp in payouts)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              mp.teamMemberName ?? 'Member',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 10),
                          CurrencyText(
                            mp.amount,
                            currency: mp.currency,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              [
                                mp.status.label,
                                if (mp.paidAt != null) formatDate(mp.paidAt!)
                                else if (mp.dueDate != null)
                                  'Due ${formatDate(mp.dueDate!)}',
                                if (mp.paymentMethod != null) mp.paymentMethod!,
                              ].join(' • '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (!mp.isPaid)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () async {
                                await store.teamRepo.markPayoutPaid(id: mp.id);
                                await onChanged();
                              },
                              icon: Icon(
                                Icons.check_circle_outline,
                                color: c.profitGreen,
                                size: 18,
                              ),
                              label: Text(
                                'Paid',
                                style: TextStyle(color: c.profitGreen),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Delete Payout',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () async {
                              await store.teamRepo.deletePayout(mp.id);
                              await onChanged();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _InfraTab extends StatelessWidget {
  const _InfraTab({
    required this.store,
    required this.project,
    required this.assets,
    required this.onChanged,
  });

  final ErpStore store;
  final Project project;
  final List<InfraAsset> assets;
  final Future<void> Function() onChanged;

  Future<void> _openAssetForm(BuildContext context, [InfraAsset? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => InfraFormDialog(
        store: store,
        projectId: project.id,
        clientId: project.clientId,
        existing: existing,
      ),
    );
    if (saved == true) await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAssetForm(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Domain / Hosting'),
      ),
      body: assets.isEmpty
          ? EmptyStateView(
              icon: Icons.dns_outlined,
              title: 'No domains or hosting linked',
              message:
                  'Track this project’s domains, VPS, hosting, or SSL renewals with automatic countdown reminders.',
              actionLabel: 'Add Asset',
              onAction: () => _openAssetForm(context),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width < 600 ? 14 : 20,
                MediaQuery.sizeOf(context).width < 600 ? 14 : 20,
                MediaQuery.sizeOf(context).width < 600 ? 14 : 20,
                96,
              ),
              itemCount: assets.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final a = assets[idx];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${a.assetType.label} • ${a.provider} • Renews ${formatDate(a.renewalDate)}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            CurrencyText(
                              a.cost,
                              currency: a.currency,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            StatusBadge(
                              label: a.paidBy.label,
                              color: a.isAgencyExpense
                                  ? c.dangerRose
                                  : c.profitGreen,
                              backgroundColor: a.isAgencyExpense
                                  ? c.dangerRoseBg
                                  : c.profitGreenBg,
                            ),
                            CountdownChip(
                              targetDate: a.renewalDate,
                              urgentDays: 7,
                            ),
                            if (a.billingCycle != BillingCycle.oneTime)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await store.infraRepo.renewAsset(a);
                                  await onChanged();
                                },
                                icon: const Icon(Icons.autorenew, size: 16),
                                label: const Text('Renewed'),
                              ),
                            IconButton(
                              tooltip: 'Edit Asset',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _openAssetForm(context, a),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                            ),
                            IconButton(
                              tooltip: 'Delete Asset',
                              visualDensity: VisualDensity.compact,
                              onPressed: () async {
                                await store.infraRepo.deleteAsset(a.id);
                                await onChanged();
                              },
                              icon: const Icon(Icons.delete_outline, size: 18),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
