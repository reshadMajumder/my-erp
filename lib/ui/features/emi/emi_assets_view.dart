import 'package:flutter/material.dart';

import '../../../core/utils/db_parsers.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/models/emi_asset.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/currency_text.dart';
import '../../core/widgets/empty_state_view.dart';
import '../../core/widgets/status_badge.dart';
import 'dialogs/emi_asset_form_dialog.dart';

class EmiAssetsView extends StatefulWidget {
  const EmiAssetsView({super.key, required this.store});

  final ErpStore store;

  @override
  State<EmiAssetsView> createState() => _EmiAssetsViewState();
}

class _EmiAssetsViewState extends State<EmiAssetsView> {
  String _search = '';
  String _filter = 'active';

  Future<void> _openCreate() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EmiAssetFormDialog(store: widget.store),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  Future<void> _openEdit(EmiAsset asset) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EmiAssetFormDialog(
        store: widget.store,
        existing: asset,
      ),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final c = context.erpColors;
        final screenWidth = MediaQuery.sizeOf(context).width;
        final isWideBar = screenWidth >= 760;
        final pad = screenWidth < 600 ? 14.0 : 20.0;
        final portfolio = widget.store.emiPortfolio;
        final q = _search.trim().toLowerCase();

        final filtered = widget.store.emiSummaries.where((s) {
          if (_filter == 'active' && s.isCompleted) return false;
          if (_filter == 'paid_off' && !s.isCompleted) return false;
          if (q.isEmpty) return true;
          return s.asset.name.toLowerCase().contains(q) ||
              (s.asset.vendorOrLender?.toLowerCase().contains(q) ?? false) ||
              s.asset.category.label.toLowerCase().contains(q);
        }).toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: isWideBar
              ? null
              : FloatingActionButton(
                  tooltip: 'Add EMI Asset',
                  onPressed: _openCreate,
                  child: const Icon(Icons.add),
                ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: ListView(
                padding: EdgeInsets.fromLTRB(pad, pad, pad, isWideBar ? 32 : 92),
                children: [
                  // Isolation notice banner
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.infoBlueBg.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: c.infoBlue.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.shield_outlined, size: 18, color: c.infoBlue),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Independent EMI Tracker — separate from agency revenue, expenses & profit.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: c.infoBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 4-card independent EMI summary strip
                  _EmiSummaryStrip(portfolio: portfolio),
                  const SizedBox(height: 16),

                  // Search + Filter + Add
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
                              constraints: const BoxConstraints(maxWidth: 280),
                              child: TextField(
                                decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.search, size: 19),
                                  hintText: 'Search assets...',
                                  isDense: true,
                                ),
                                onChanged: (v) => setState(() => _search = v),
                              ),
                            ),
                            ChoiceChip(
                              label: Text('Active (${portfolio.activeAssetsCount})'),
                              visualDensity: VisualDensity.compact,
                              selected: _filter == 'active',
                              onSelected: (_) =>
                                  setState(() => _filter = 'active'),
                            ),
                            ChoiceChip(
                              label: Text(
                                'Paid Off (${portfolio.completedAssetsCount})',
                              ),
                              visualDensity: VisualDensity.compact,
                              selected: _filter == 'paid_off',
                              onSelected: (_) =>
                                  setState(() => _filter = 'paid_off'),
                            ),
                            ChoiceChip(
                              label: Text('All (${portfolio.totalAssetsCount})'),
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
                          label: const Text('Add EMI Asset'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Cards or empty state
                  if (filtered.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: EmptyStateView(
                          icon: Icons.credit_score_outlined,
                          title: widget.store.emiSummaries.isEmpty
                              ? 'No EMI assets tracked yet'
                              : 'No matching EMI assets',
                          message: widget.store.emiSummaries.isEmpty
                              ? 'Add a laptop, phone, vehicle, or any item bought on monthly EMI to track paid and remaining installments separately.'
                              : 'Try another filter or search term.',
                          actionLabel: widget.store.emiSummaries.isEmpty
                              ? 'Add EMI Asset'
                              : null,
                          onAction: widget.store.emiSummaries.isEmpty
                              ? _openCreate
                              : null,
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoColumn = constraints.maxWidth >= 920;
                        if (twoColumn) {
                          final rowCount = (filtered.length / 2).ceil();
                          return Column(
                            children: [
                              for (var r = 0; r < rowCount; r++) ...[
                                if (r > 0) const SizedBox(height: 14),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _EmiAssetCard(
                                        key: ValueKey(filtered[r * 2].asset.id),
                                        store: widget.store,
                                        summary: filtered[r * 2],
                                        onEdit: () =>
                                            _openEdit(filtered[r * 2].asset),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: r * 2 + 1 < filtered.length
                                          ? _EmiAssetCard(
                                              key: ValueKey(
                                                filtered[r * 2 + 1].asset.id,
                                              ),
                                              store: widget.store,
                                              summary: filtered[r * 2 + 1],
                                              onEdit: () => _openEdit(
                                                filtered[r * 2 + 1].asset,
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          );
                        }

                        return Column(
                          children: [
                            for (var i = 0; i < filtered.length; i++) ...[
                              if (i > 0) const SizedBox(height: 12),
                              _EmiAssetCard(
                                key: ValueKey(filtered[i].asset.id),
                                store: widget.store,
                                summary: filtered[i],
                                onEdit: () => _openEdit(filtered[i].asset),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmiSummaryStrip extends StatelessWidget {
  const _EmiSummaryStrip({required this.portfolio});

  final EmiPortfolioSummary portfolio;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final cards = [
      _SummaryTile(
        label: 'Monthly EMI',
        amount: portfolio.monthlyCommitment,
        currency: portfolio.currency,
        subtitle: '${portfolio.activeAssetsCount} active plans',
        accent: c.infoBlue,
        icon: Icons.calendar_today_outlined,
      ),
      _SummaryTile(
        label: 'Total Paid',
        amount: portfolio.totalPaidEmiAmount,
        currency: portfolio.currency,
        subtitle: '${portfolio.totalInstallmentsPaid} EMIs paid',
        accent: c.profitGreen,
        icon: Icons.check_circle_outline_rounded,
      ),
      _SummaryTile(
        label: 'Total Remaining',
        amount: portfolio.totalRemainingAmount,
        currency: portfolio.currency,
        subtitle: '${portfolio.totalInstallmentsRemaining} EMIs left',
        accent: portfolio.overdueInstallmentsCount > 0
            ? c.dangerRose
            : c.warningAmber,
        icon: Icons.schedule_rounded,
      ),
      _SummaryTile(
        label: 'Asset Value',
        amount: portfolio.totalAssetValue,
        currency: portfolio.currency,
        subtitle:
            '${portfolio.activeAssetsCount} active · ${portfolio.completedAssetsCount} paid off',
        accent: Theme.of(context).colorScheme.primary,
        icon: Icons.devices_other_rounded,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 760) {
          return Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: cards[i]),
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 10),
                Expanded(child: cards[1]),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: 10),
                Expanded(child: cards[3]),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.amount,
    required this.currency,
    required this.subtitle,
    required this.accent,
    required this.icon,
  });

  final String label;
  final double amount;
  final String currency;
  final String subtitle;
  final Color accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            CurrencyText(
              amount,
              currency: currency,
              compact: true,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: accent,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 11.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmiAssetCard extends StatefulWidget {
  const _EmiAssetCard({
    super.key,
    required this.store,
    required this.summary,
    required this.onEdit,
  });

  final ErpStore store;
  final EmiAssetSummary summary;
  final VoidCallback onEdit;

  @override
  State<_EmiAssetCard> createState() => _EmiAssetCardState();
}

class _EmiAssetCardState extends State<_EmiAssetCard> {
  bool _expanded = false;
  bool _busy = false;

  Future<void> _toggleInstallment(EmiInstallment inst, bool markPaid) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (markPaid) {
        await widget.store.emiRepo.markInstallmentPaid(
          installmentId: inst.id,
          paidAt: DateTime.now(),
        );
      } else {
        await widget.store.emiRepo.markInstallmentPending(inst.id);
      }
      await widget.store.refreshAll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update EMI: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    final asset = widget.summary.asset;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete EMI Asset?'),
        content: Text(
          'Delete "${asset.name}" and its entire installment schedule?',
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
      await widget.store.emiRepo.deleteAsset(asset.id);
      await widget.store.refreshAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final asset = s.asset;
    final theme = Theme.of(context);
    final c = context.erpColors;
    final today = dateOnly(DateTime.now());
    final nextDue = s.nextDueInstallment;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor:
                      theme.colorScheme.primaryContainer.withValues(alpha: 0.7),
                  child: Icon(
                    asset.category.icon,
                    size: 19,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        asset.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          asset.category.label,
                          if (asset.vendorOrLender != null &&
                              asset.vendorOrLender!.isNotEmpty)
                            asset.vendorOrLender!,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit Asset',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'Delete Asset',
                  visualDensity: VisualDensity.compact,
                  onPressed: _confirmDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Status badges
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: s.isCompleted
                      ? 'Paid Off'
                      : '${s.paidCount}/${s.totalCount} Paid',
                  color: s.isCompleted ? c.profitGreen : c.infoBlue,
                  backgroundColor:
                      s.isCompleted ? c.profitGreenBg : c.infoBlueBg,
                ),
                if (s.overdueCount > 0)
                  StatusBadge(
                    label: '${s.overdueCount} overdue',
                    color: c.dangerRose,
                    backgroundColor: c.dangerRoseBg,
                  ),
                if (!s.isCompleted)
                  StatusBadge(
                    label: '${s.remainingCount} remaining',
                    color: c.warningAmber,
                    backgroundColor: c.warningAmberBg,
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: s.progressRatio,
                minHeight: 6,
                color: s.isCompleted ? c.profitGreen : theme.colorScheme.primary,
                backgroundColor: theme.colorScheme.primaryContainer
                    .withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 10),

            // Concise financial strip
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _MiniStat(
                  label: 'Monthly',
                  value: formatCurrency(asset.monthlyEmi, asset.currency),
                ),
                _MiniStat(
                  label: 'Paid',
                  value: formatCurrency(s.paidEmiAmount, asset.currency),
                  color: c.profitGreen,
                ),
                _MiniStat(
                  label: 'Left',
                  value: formatCurrency(s.remainingEmiAmount, asset.currency),
                  color: s.remainingEmiAmount > 0 ? c.warningAmber : null,
                ),
                _MiniStat(
                  label: 'Payoff',
                  value: formatDate(s.estimatedPayoffDate),
                ),
              ],
            ),

            // Next EMI 1-tap action
            if (nextDue != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Next: EMI #${nextDue.installmentNumber} · ${formatDate(nextDue.dueDate)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          formatCurrency(nextDue.amount, asset.currency),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: dateOnly(nextDue.dueDate).isBefore(today)
                                ? c.dangerRose
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    FilledButton.tonalIcon(
                      onPressed:
                          _busy ? null : () => _toggleInstallment(nextDue, true),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: Text('Pay EMI #${nextDue.installmentNumber}'),
                    ),
                  ],
                ),
              ),
            ],

            // Expandable schedule toggle
            const Divider(height: 18),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Schedule (${s.paidCount}/${s.totalCount})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),

            if (_expanded) ...[
              const SizedBox(height: 6),
              for (final inst in s.installments) ...[
                _InstallmentRow(
                  installment: inst,
                  currency: asset.currency,
                  isOverdue:
                      !inst.isPaid && dateOnly(inst.dueDate).isBefore(today),
                  busy: _busy,
                  onToggle: (val) => _toggleInstallment(inst, val),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _InstallmentRow extends StatelessWidget {
  const _InstallmentRow({
    required this.installment,
    required this.currency,
    required this.isOverdue,
    required this.busy,
    required this.onToggle,
  });

  final EmiInstallment installment;
  final String currency;
  final bool isOverdue;
  final bool busy;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final statusText = installment.isPaid
        ? 'Paid'
        : isOverdue
            ? 'Overdue'
            : 'Upcoming';
    final statusColor = installment.isPaid
        ? c.profitGreen
        : isOverdue
            ? c.dangerRose
            : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Checkbox(
            visualDensity: VisualDensity.compact,
            value: installment.isPaid,
            onChanged: busy ? null : (v) => onToggle(v ?? false),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EMI #${installment.installmentNumber} · ${formatDate(installment.dueDate)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    decoration: installment.isPaid
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatCurrency(installment.amount, currency),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: installment.isPaid ? c.profitGreen : null,
            ),
          ),
        ],
      ),
    );
  }
}
