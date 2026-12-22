import 'package:flutter/material.dart';

import '../../../domain/models/ai_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/status_badge.dart';

class ActionPlanCard extends StatelessWidget {
  const ActionPlanCard({
    super.key,
    required this.plan,
    required this.isApplying,
    required this.onToggleAction,
    required this.onSwitchRebalanceMode,
    required this.onApprove,
    required this.onReject,
  });

  final AiActionPlan plan;
  final bool isApplying;
  final void Function(String actionId, bool selected) onToggleAction;
  final void Function(String actionId, RebalanceMode mode) onSwitchRebalanceMode;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.erpColors;
    final (badgeFg, badgeBg) = switch (plan.status) {
      ActionPlanStatus.pending => (c.warningAmber, c.warningAmberBg),
      ActionPlanStatus.applied => (c.profitGreen, c.profitGreenBg),
      ActionPlanStatus.rejected => (
          theme.colorScheme.onSurfaceVariant,
          theme.colorScheme.surfaceContainerHighest,
        ),
      ActionPlanStatus.partiallyApplied => (c.dangerRose, c.dangerRoseBg),
    };

    final selectedCount = plan.actions.where((a) => a.selected).length;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: plan.isPending
              ? theme.colorScheme.primary.withValues(alpha: 0.35)
              : theme.dividerColor,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.checklist_rounded,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Proposed Action Plan (${plan.actions.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StatusBadge(
                  label: plan.status.label,
                  color: badgeFg,
                  backgroundColor: badgeBg,
                ),
              ],
            ),
            const Divider(height: 16),
            for (final action in plan.actions) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: action.isDestructive
                      ? c.dangerRoseBg.withValues(alpha: 0.35)
                      : theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                  border: action.isDestructive
                      ? Border.all(color: c.dangerRose.withValues(alpha: 0.4))
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (plan.isPending)
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: action.selected,
                              onChanged: isApplying
                                  ? null
                                  : (v) =>
                                      onToggleAction(action.id, v ?? false),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(right: 6, top: 2),
                            child: Icon(
                              action.selected
                                  ? Icons.check_circle_outline
                                  : Icons.remove_circle_outline,
                              size: 16,
                              color: action.selected
                                  ? c.profitGreen
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    action.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  if (action.isDestructive)
                                    StatusBadge(
                                      label: 'DESTRUCTIVE',
                                      color: c.dangerRose,
                                      backgroundColor: c.dangerRoseBg,
                                      icon: Icons.warning_amber_rounded,
                                    ),
                                ],
                              ),
                              if (action.summary.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    action.summary,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              if (action.details.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                for (final line in action.details)
                                  Text(
                                    '• $line',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    // Live Borrow vs Cascade switcher for timeline rebalancing
                    if (plan.isPending &&
                        action.type == AiActionType.rebalanceSprintTimeline) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<RebalanceMode>(
                          style: SegmentedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            textStyle: const TextStyle(fontSize: 11.5),
                          ),
                          segments: const [
                            ButtonSegment(
                              value: RebalanceMode.borrowFromNext,
                              label: Text('Borrow Next'),
                              icon: Icon(Icons.compress_rounded, size: 14),
                            ),
                            ButtonSegment(
                              value: RebalanceMode.cascade,
                              label: Text('Cascade'),
                              icon: Icon(Icons.fast_forward_rounded, size: 14),
                            ),
                          ],
                          selected: {
                            RebalanceMode.fromDb(
                              action.payload['mode']?.toString(),
                            ),
                          },
                          onSelectionChanged: isApplying
                              ? null
                              : (s) => onSwitchRebalanceMode(
                                    action.id,
                                    s.first,
                                  ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (plan.appliedNote != null && plan.appliedNote!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  plan.appliedNote!,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (plan.isPending) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isApplying ? null : onReject,
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: (isApplying || selectedCount == 0)
                          ? null
                          : onApprove,
                      icon: isApplying
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 16),
                      label: Text(
                        isApplying
                            ? 'Applying...'
                            : 'Approve & Apply ($selectedCount)',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
