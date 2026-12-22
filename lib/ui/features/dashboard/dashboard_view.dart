import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/reminder.dart';
import '../../../domain/use_cases/dashboard_analytics_use_case.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/countdown_chip.dart';
import '../../core/widgets/empty_state_view.dart';
import '../../core/widgets/motion_widgets.dart';
import '../finance/dialogs/expense_form_dialog.dart';
import '../projects/dialogs/payment_form_dialog.dart';
import '../projects/dialogs/project_form_dialog.dart';

class DashboardView extends StatelessWidget {
  const DashboardView({super.key, required this.store});

  final ErpStore store;

  Future<void> _openNewProject(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ProjectFormDialog(store: store),
    );
    if (saved == true) await store.refreshAll();
  }

  Future<void> _openRecordPayment(BuildContext context) async {
    if (store.projects.isEmpty) {
      context.go('/projects');
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PaymentFormDialog(store: store),
    );
    if (saved == true) await store.refreshAll();
  }

  Future<void> _openRecordExpense(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExpenseFormDialog(store: store),
    );
    if (saved == true) await store.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.dataError != null && store.projects.isEmpty) {
          return ErrorStateView(
            message: store.dataError!,
            onRetry: store.refreshAll,
          );
        }

        final currency = store.settings.defaultCurrency;
        final c = context.erpColors;
        final theme = Theme.of(context);
        final analytics = store.analytics;
        final user = store.currentUser;
        final urgentTotal = analytics.criticalAlerts + analytics.urgentAlerts;

        final projectsById = {for (final p in store.projects) p.id: p};
        final activeSprints = store.sprints
            .where((s) =>
                !s.isCompleted &&
                !(projectsById[s.projectId]?.isFinished ?? false))
            .toList()
          ..sort((a, b) => a.currentEndDate.compareTo(b.currentEndDate));

        return AmbientBackdrop(
          animate: false,
          child: RefreshIndicator(
            onRefresh: store.refreshAll,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Minimal header
                      StaggeredEntrance(
                        delay: Duration.zero,
                        offsetY: 10,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            Text(
                              user != null
                                  ? 'Hi, ${user.fullName.split(' ').first}'
                                  : 'Overview',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton(
                                  onPressed: () => _openRecordExpense(context),
                                  child: const Text('+ Expense'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _openRecordPayment(context),
                                  child: const Text('+ Payment'),
                                ),
                                FilledButton(
                                  onPressed: () => _openNewProject(context),
                                  child: const Text('+ Project'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 2. Conditional alert strip (hidden when clean)
                      if (urgentTotal > 0) ...[
                        StaggeredEntrance(
                          delay: const Duration(milliseconds: 50),
                          offsetY: 10,
                          child: Card(
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => context.push('/reminders'),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: analytics.criticalAlerts > 0
                                            ? c.dangerRose
                                            : c.warningAmber,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        [
                                          if (analytics.criticalAlerts > 0)
                                            '${analytics.criticalAlerts} critical',
                                          if (analytics.urgentAlerts > 0)
                                            '${analytics.urgentAlerts} urgent',
                                        ].join(' · '),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // 3. Single unified 4-metric stat bar
                      StaggeredEntrance(
                        delay: const Duration(milliseconds: 100),
                        offsetY: 12,
                        child: _UnifiedStatsCard(
                          items: [
                            _StatItem(
                              label: 'Collected',
                              value: formatCurrency(
                                store.totalCollectedAll,
                                currency,
                                compact: true,
                              ),
                              numericValue: store.totalCollectedAll,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              meta:
                                  '${analytics.overallCollectionRate.toStringAsFixed(0)}%',
                              valueColor: c.profitGreen,
                              onTap: () => context.go('/finance'),
                            ),
                            _StatItem(
                              label: 'Receivable',
                              value: formatCurrency(
                                store.totalReceivableAll,
                                currency,
                                compact: true,
                              ),
                              numericValue: store.totalReceivableAll,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              onTap: () => context.go('/finance'),
                            ),
                            _StatItem(
                              label: 'Owed to Team',
                              value: formatCurrency(
                                store.totalOwedToTeamAll,
                                currency,
                                compact: true,
                              ),
                              numericValue: store.totalOwedToTeamAll,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              valueColor: store.totalOwedToTeamAll > 0
                                  ? c.dangerRose
                                  : null,
                              onTap: () => context.go('/team'),
                            ),
                            _StatItem(
                              label: 'Net Profit',
                              value: formatCurrency(
                                store.totalActualProfitAll,
                                currency,
                                compact: true,
                              ),
                              numericValue: store.totalActualProfitAll,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              meta:
                                  '${analytics.overallProfitMargin.toStringAsFixed(0)}%',
                              valueColor: store.totalActualProfitAll >= 0
                                  ? c.profitGreen
                                  : c.dangerRose,
                              onTap: () => context.go('/finance'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 3b. Decision-Ready Cash & Salary Summary
                      StaggeredEntrance(
                        delay: const Duration(milliseconds: 130),
                        offsetY: 12,
                        child: _UnifiedStatsCard(
                          items: [
                            _StatItem(
                              label: 'Cash on Hand',
                              value: formatCurrency(
                                analytics.netCashOnHand,
                                currency,
                                compact: true,
                              ),
                              numericValue: analytics.netCashOnHand,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              meta: analytics.totalSalaryReceived > 0
                                  ? '+Salary'
                                  : null,
                              valueColor: analytics.netCashOnHand >= 0
                                  ? c.profitGreen
                                  : c.dangerRose,
                              onTap: () => context.go('/finance'),
                            ),
                            _StatItem(
                              label: 'Safe to Withdraw',
                              value: formatCurrency(
                                analytics.safeToWithdraw,
                                currency,
                                compact: true,
                              ),
                              numericValue: analytics.safeToWithdraw,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              valueColor: analytics.safeToWithdraw > 0
                                  ? c.infoBlue
                                  : null,
                              onTap: () => context.go('/finance'),
                            ),
                            _StatItem(
                              label: 'Expected (30d)',
                              value: formatCurrency(
                                analytics.expectedIncoming30d,
                                currency,
                                compact: true,
                              ),
                              numericValue: analytics.expectedIncoming30d,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              onTap: () => context.go('/finance'),
                            ),
                            _StatItem(
                              label: 'Month Spend',
                              value: formatCurrency(
                                analytics.thisMonthBurn,
                                currency,
                                compact: true,
                              ),
                              numericValue: analytics.thisMonthBurn,
                              formatter: (v) =>
                                  formatCurrency(v, currency, compact: true),
                              meta: analytics.totalOwnerWithdrawals > 0
                                  ? 'Draw ${formatCurrency(analytics.totalOwnerWithdrawals, currency, compact: true)}'
                                  : null,
                              valueColor: analytics.thisMonthBurn > 0
                                  ? c.warningAmber
                                  : null,
                              onTap: () => context.go('/finance'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Minimal empty onboarding bar
                      if (store.projects.isEmpty) ...[
                        StaggeredEntrance(
                          delay: const Duration(milliseconds: 130),
                          offsetY: 12,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    'No projects yet',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      TextButton(
                                        onPressed: store.seedDemoData,
                                        child: const Text('Load Demo'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            _openNewProject(context),
                                        child: const Text('New Project'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // 4. Two clean charts: Cash Flow + Portfolio Donut
                      StaggeredEntrance(
                        delay: const Duration(milliseconds: 160),
                        offsetY: 14,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 880;
                            final trendCard = _CashFlowLineCard(
                              trends: analytics.monthlyTrends,
                              currency: currency,
                            );
                            final donutCard = _ProjectsDonutCard(
                              slices: analytics.statusSlices,
                              totalProjects: store.projects.length,
                            );
                            if (isWide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 7, child: trendCard),
                                  const SizedBox(width: 16),
                                  Expanded(flex: 4, child: donutCard),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                trendCard,
                                const SizedBox(height: 16),
                                donutCard,
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 5. Two consolidated ops cards: Attention + Up Next
                      StaggeredEntrance(
                        delay: const Duration(milliseconds: 220),
                        offsetY: 14,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 880;
                            final attentionCard = _AttentionCard(store: store);
                            final upNextCard = _UpNextCard(
                              sprints: activeSprints,
                              renewals: analytics.upcomingRenewals,
                            );
                            if (isWide) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: attentionCard),
                                  const SizedBox(width: 16),
                                  Expanded(child: upNextCard),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                attentionCard,
                                const SizedBox(height: 16),
                                upNextCard,
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatItem {
  const _StatItem({
    required this.label,
    required this.value,
    this.numericValue,
    this.formatter,
    this.meta,
    this.valueColor,
    required this.onTap,
  });

  final String label;
  final String value;
  final double? numericValue;
  final String Function(double)? formatter;
  final String? meta;
  final Color? valueColor;
  final VoidCallback onTap;
}

class _UnifiedStatsCard extends StatelessWidget {
  const _UnifiedStatsCard({required this.items});

  final List<_StatItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          Widget cell(_StatItem item) => InkWell(
                onTap: item.onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Flexible(
                            child: item.numericValue != null &&
                                    item.formatter != null
                                ? AnimatedCurrencyValue(
                                    value: item.numericValue!,
                                    formatter: item.formatter!,
                                    style:
                                        theme.textTheme.titleLarge?.copyWith(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      color: item.valueColor,
                                    ),
                                  )
                                : Text(
                                    item.value,
                                    style:
                                        theme.textTheme.titleLarge?.copyWith(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      color: item.valueColor,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                          ),
                          if (item.meta != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              item.meta!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );

          const accentBar = SizedBox(
            height: 2.5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x994F46E5),
                    Color(0x997C3AED),
                    Color(0x9906B6D4),
                  ],
                ),
              ),
            ),
          );

          if (isWide) {
            return Column(
              children: [
                accentBar,
                IntrinsicHeight(
                  child: Row(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        Expanded(child: cell(items[i])),
                        if (i < items.length - 1)
                          const VerticalDivider(width: 1),
                      ],
                    ],
                  ),
                ),
              ],
            );
          }

          return Column(
            children: [
              accentBar,
              Row(
                children: [
                  Expanded(child: cell(items[0])),
                  const SizedBox(height: 54, child: VerticalDivider(width: 1)),
                  Expanded(child: cell(items[1])),
                ],
              ),
              const Divider(height: 1),
              Row(
                children: [
                  Expanded(child: cell(items[2])),
                  const SizedBox(height: 54, child: VerticalDivider(width: 1)),
                  Expanded(child: cell(items[3])),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CashFlowLineCard extends StatelessWidget {
  const _CashFlowLineCard({
    required this.trends,
    required this.currency,
  });

  final List<MonthlyTrendPoint> trends;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.erpColors;
    final primary = theme.colorScheme.primary;

    final values = <double>[100.0];
    for (final t in trends) {
      values.add(t.collected);
      values.add(t.payouts);
      values.add(t.netProfit.abs());
    }
    final rawMax = values.reduce(math.max);
    final hasNegative = trends.any((t) => t.netProfit < 0);
    final interval = _niceInterval(rawMax);
    final maxY = (rawMax / interval).ceil() * interval;
    final minY = hasNegative
        ? -((trends
                        .map((t) => t.netProfit < 0 ? t.netProfit.abs() : 0.0)
                        .reduce(math.max) /
                    interval)
                .ceil() *
            interval)
        : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                Text(
                  'Cash Flow',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 10,
                  children: [
                    _LegendDot(color: c.profitGreen, label: 'In'),
                    _LegendDot(color: c.dangerRose, label: 'Out'),
                    _LegendDot(color: primary, label: 'Profit'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 210,
              child: trends.isEmpty
                  ? const Center(child: Text('No data'))
                  : LineChart(
                      duration: const Duration(milliseconds: 520),
                      curve: Curves.easeOutCubic,
                      LineChartData(
                        minY: minY,
                        maxY: maxY == 0 ? 100 : maxY,
                        gridData: FlGridData(
                          drawVerticalLine: false,
                          horizontalInterval: interval,
                        ),
                        borderData: FlBorderData(show: false),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipItems: (spots) => spots.map((spot) {
                              final label = switch (spot.barIndex) {
                                0 => 'In',
                                1 => 'Out',
                                _ => 'Profit',
                              };
                              return LineTooltipItem(
                                '$label: ${formatCurrency(spot.y, currency, compact: true)}',
                                const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 50,
                              interval: interval,
                              getTitlesWidget: (val, _) => Text(
                                formatCurrency(val, currency, compact: true),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: 1,
                              getTitlesWidget: (val, _) {
                                final idx = val.round();
                                if ((val - idx).abs() > 0.01 ||
                                    idx < 0 ||
                                    idx >= trends.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    formatMonthYear(trends[idx].month)
                                        .split(' ')
                                        .first,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: c.profitGreen,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              color: c.profitGreen.withValues(alpha: 0.08),
                            ),
                            spots: [
                              for (var i = 0; i < trends.length; i++)
                                FlSpot(i.toDouble(), trends[i].collected),
                            ],
                          ),
                          LineChartBarData(
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: c.dangerRose,
                            barWidth: 2,
                            dotData: const FlDotData(show: false),
                            spots: [
                              for (var i = 0; i < trends.length; i++)
                                FlSpot(i.toDouble(), trends[i].payouts),
                            ],
                          ),
                          LineChartBarData(
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: primary,
                            barWidth: 2,
                            dashArray: const [5, 4],
                            dotData: const FlDotData(show: false),
                            spots: [
                              for (var i = 0; i < trends.length; i++)
                                FlSpot(i.toDouble(), trends[i].netProfit),
                            ],
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectsDonutCard extends StatelessWidget {
  const _ProjectsDonutCard({
    required this.slices,
    required this.totalProjects,
  });

  final List<ProjectStatusSlice> slices;
  final int totalProjects;

  Color _sliceColor(String key, ErpSemanticColors c, Color primary) {
    switch (key) {
      case 'on_track':
        return primary;
      case 'delayed':
        return c.warningAmber;
      case 'completed':
        return c.profitGreen;
      case 'on_hold':
        return c.dangerRose;
      default:
        return c.infoBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.erpColors;
    final primary = theme.colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Projects',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (slices.isEmpty)
              const SizedBox(
                height: 214,
                child: Center(child: Text('No projects')),
              )
            else ...[
              SizedBox(
                height: 162,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      duration: const Duration(milliseconds: 520),
                      curve: Curves.easeOutCubic,
                      PieChartData(
                        centerSpaceRadius: 46,
                        sectionsSpace: 2,
                        sections: slices.map((s) {
                          final col = _sliceColor(s.key, c, primary);
                          return PieChartSectionData(
                            value: s.count.toDouble(),
                            color: col,
                            radius: 22,
                            title: '${s.count}',
                            titleStyle: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$totalProjects',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Total',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: slices
                    .map(
                      (s) => _LegendDot(
                        color: _sliceColor(s.key, c, primary),
                        label: '${s.label} · ${s.count}',
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AttentionCard extends StatelessWidget {
  const _AttentionCard({required this.store});

  final ErpStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final items = store.alerts.take(5).toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Row(
              children: [
                Text(
                  'Attention',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.push('/reminders'),
                  child: const Text('See all'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text('All caught up'),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              InkWell(
                onTap: () => context.go(items[i].targetRoute),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 11, 6, 11),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: switch (items[i].severity) {
                            AlertSeverity.critical => c.dangerRose,
                            AlertSeverity.urgent => c.warningAmber,
                            AlertSeverity.upcoming => c.infoBlue,
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              items[i].subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Snooze or dismiss',
                        icon: const Icon(Icons.more_vert_rounded, size: 18),
                        onSelected: (v) async {
                          if (v == '1d') {
                            await store.reminderRepo.snoozeReminder(
                              items[i].reminderKey,
                              const Duration(days: 1),
                            );
                          } else {
                            await store.reminderRepo
                                .dismissReminder(items[i].reminderKey);
                          }
                          await store.refreshAll();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: '1d',
                            child: Text('Snooze 1 day'),
                          ),
                          PopupMenuItem(
                            value: 'dismiss',
                            child: Text('Dismiss'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (i < items.length - 1) const Divider(height: 1),
            ],
        ],
      ),
    );
  }
}

class _UpNextCard extends StatelessWidget {
  const _UpNextCard({
    required this.sprints,
    required this.renewals,
  });

  final List sprints;
  final List renewals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = <Widget>[];

    for (final s in sprints.take(4)) {
      entries.add(
        InkWell(
          onTap: () => context.go('/projects/${s.projectId}?tab=1'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${s.projectTitle ?? 'Project'} · ${s.completedGoals}/${s.totalGoals} goals',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                CountdownChip(targetDate: s.currentEndDate),
              ],
            ),
          ),
        ),
      );
    }

    for (final r in renewals.take(3)) {
      entries.add(
        InkWell(
          onTap: () => context.go(
            r.projectId != null ? '/projects/${r.projectId}?tab=4' : '/infra',
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${r.provider} · Renewal',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                CountdownChip(targetDate: r.renewalDate, urgentDays: 7),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Row(
              children: [
                Text(
                  'Up Next',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => context.go('/projects'),
                  child: const Text('Projects'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text('Nothing upcoming'),
            )
          else
            for (var i = 0; i < entries.length; i++) ...[
              entries[i],
              if (i < entries.length - 1) const Divider(height: 1),
            ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

double _niceInterval(double maxValue) {
  if (maxValue <= 0) return 50;
  final raw = maxValue / 4;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final norm = raw / mag;
  if (norm <= 1) return mag;
  if (norm <= 2) return 2 * mag;
  if (norm <= 5) return 5 * mag;
  return 10 * mag;
}
