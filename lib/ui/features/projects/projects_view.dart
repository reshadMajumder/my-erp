import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/project.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/countdown_chip.dart';
import '../../core/widgets/currency_text.dart';
import '../../core/widgets/empty_state_view.dart';
import 'dialogs/project_form_dialog.dart';

class ProjectsView extends StatefulWidget {
  const ProjectsView({super.key, required this.store});

  final ErpStore store;

  @override
  State<ProjectsView> createState() => _ProjectsViewState();
}

class _ProjectsViewState extends State<ProjectsView> {
  String _search = '';
  String _filter = 'active';

  Future<void> _openCreate() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ProjectFormDialog(store: widget.store),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  void _navigateToProject(BuildContext context, String location) {
    final router = GoRouter.maybeOf(context);
    router?.go(location);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final isWideBar = screenWidth >= 760;
        final q = _search.trim().toLowerCase();

        final overviews = widget.store.projectOverviews.where((ov) {
          final p = ov.project;
          if (_filter == 'active' && p.isFinished) return false;
          if (_filter == 'delayed' && (p.isFinished || !p.isDelayed)) {
            return false;
          }
          if (_filter == 'completed' && p.status != ProjectStatus.completed) {
            return false;
          }
          if (q.isEmpty) return true;
          return p.title.toLowerCase().contains(q) ||
              (p.clientName?.toLowerCase().contains(q) ?? false);
        }).toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: isWideBar
              ? null
              : FloatingActionButton(
                  tooltip: 'New Project',
                  onPressed: _openCreate,
                  child: const Icon(Icons.add),
                ),
          body: Padding(
            padding: EdgeInsets.all(screenWidth < 600 ? 14 : 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 300),
                                child: TextField(
                                  decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.search, size: 19),
                                    hintText: 'Search...',
                                    isDense: true,
                                  ),
                                  onChanged: (v) => setState(() => _search = v),
                                ),
                              ),
                              ChoiceChip(
                                label: const Text('Active'),
                                visualDensity: VisualDensity.compact,
                                selected: _filter == 'active',
                                onSelected: (_) =>
                                    setState(() => _filter = 'active'),
                              ),
                              ChoiceChip(
                                label: const Text('Delayed'),
                                visualDensity: VisualDensity.compact,
                                selected: _filter == 'delayed',
                                onSelected: (_) =>
                                    setState(() => _filter = 'delayed'),
                              ),
                              ChoiceChip(
                                label: const Text('Done'),
                                visualDensity: VisualDensity.compact,
                                selected: _filter == 'completed',
                                onSelected: (_) =>
                                    setState(() => _filter = 'completed'),
                              ),
                              ChoiceChip(
                                label: Text(
                                    'All (${widget.store.projects.length})'),
                                visualDensity: VisualDensity.compact,
                                selected: _filter == 'all',
                                onSelected: (_) =>
                                    setState(() => _filter = 'all'),
                              ),
                            ],
                          ),
                        ),
                        if (isWideBar) ...[
                          const SizedBox(width: 12),
                          FilledButton.icon(
                            onPressed: _openCreate,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('New Project'),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: overviews.isEmpty
                          ? EmptyStateView(
                              icon: Icons.rocket_launch_outlined,
                              title: 'No projects found',
                              actionLabel: 'New Project',
                              onAction: _openCreate,
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final twoColumn = constraints.maxWidth >= 920;
                                if (twoColumn) {
                                  final rowCount =
                                      (overviews.length / 2).ceil();
                                  return ListView.separated(
                                    padding: const EdgeInsets.only(bottom: 28),
                                    itemCount: rowCount,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 14),
                                    itemBuilder: (context, rowIdx) {
                                      final left = overviews[rowIdx * 2];
                                      final rightIdx = rowIdx * 2 + 1;
                                      final right = rightIdx < overviews.length
                                          ? overviews[rightIdx]
                                          : null;
                                      return Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: _ProjectCard(
                                              overview: left,
                                              onNavigate: (loc) =>
                                                  _navigateToProject(
                                                      context, loc),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: right != null
                                                ? _ProjectCard(
                                                    overview: right,
                                                    onNavigate: (loc) =>
                                                        _navigateToProject(
                                                            context, loc),
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                }

                                return ListView.separated(
                                  padding: EdgeInsets.only(
                                    bottom: isWideBar ? 28 : 84,
                                  ),
                                  itemCount: overviews.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (context, idx) => _ProjectCard(
                                    overview: overviews[idx],
                                    onNavigate: (loc) =>
                                        _navigateToProject(context, loc),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.overview,
    required this.onNavigate,
  });

  final ProjectOverview overview;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final p = overview.project;
    final f = overview.financials;
    final sprintRatio = overview.totalSprints == 0
        ? 0.0
        : (overview.completedSprints / overview.totalSprints).clamp(0.0, 1.0);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onNavigate('/projects/${p.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (p.isDelayed) ...[
                    const SizedBox(width: 8),
                    Text(
                      '+${p.totalDelayDays}d',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: c.warningAmber,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  CountdownChip(
                    targetDate: p.currentEndDate,
                    isCompleted: p.isFinished,
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                [
                  p.clientName ?? 'Client',
                  formatDate(p.currentEndDate),
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              // Sprint progress mini-row
              if (overview.totalSprints > 0)
                Row(
                  children: [
                    Icon(
                      Icons.flag_outlined,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: sprintRatio,
                          minHeight: 4,
                          color: theme.colorScheme.primary,
                          backgroundColor: theme.colorScheme.primaryContainer
                              .withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${overview.completedSprints}/${overview.totalSprints} sprints',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  'No sprints yet',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.75),
                  ),
                ),
              const SizedBox(height: 10),
              // Financial progress row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: f.collectedRatio,
                            minHeight: 5,
                            color: c.profitGreen,
                            backgroundColor: c.profitGreenBg,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${formatCurrency(f.totalReceived, f.currency, compact: true)} / ${formatCurrency(f.totalBudget, f.currency, compact: true)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (f.extraCostsTotal > 0)
                              Text(
                                '+${formatCurrency(f.extraCostsTotal, f.currency, compact: true)} extra',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: c.warningAmber,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  CurrencyText(
                    f.actualNetProfit,
                    currency: f.currency,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color:
                          f.actualNetProfit >= 0 ? c.profitGreen : c.dangerRose,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _QuickJumpChip(
                    icon: Icons.flag_outlined,
                    label: 'Sprints',
                    onTap: () => onNavigate('/projects/${p.id}?tab=1'),
                  ),
                  _QuickJumpChip(
                    icon: Icons.receipt_long_outlined,
                    label: 'Ledger',
                    onTap: () => onNavigate('/projects/${p.id}?tab=2'),
                  ),
                  _QuickJumpChip(
                    icon: Icons.groups_outlined,
                    label: 'Team',
                    onTap: () => onNavigate('/projects/${p.id}?tab=3'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickJumpChip extends StatelessWidget {
  const _QuickJumpChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ActionChip(
      avatar: Icon(icon, size: 15, color: theme.colorScheme.primary),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      onPressed: onTap,
    );
  }
}
