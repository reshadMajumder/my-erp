import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/services/share_service.dart';
import '../../../domain/models/ai_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/status_badge.dart';

class ProposalPreviewCard extends StatelessWidget {
  const ProposalPreviewCard({
    super.key,
    required this.proposal,
    required this.onConvertToErp,
  });

  final AiProjectProposal proposal;
  final VoidCallback onConvertToErp;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: proposal.toPlainText()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proposal copied cleanly — ready to send!'),
        ),
      );
    }
  }

  Future<void> _share(BuildContext context) async {
    final outcome = await ShareService.shareText(
      proposal.toPlainText(),
      subject: proposal.title,
    );
    if (outcome == ShareOutcome.copiedFallback && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Proposal copied — ready to paste in WhatsApp or Messenger!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.erpColors;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.35),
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
                  Icons.description_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    proposal.title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                StatusBadge(
                  label: 'Proposal',
                  color: c.infoBlue,
                  backgroundColor: c.infoBlueBg,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (proposal.clientName.isNotEmpty)
                  StatusBadge(
                    label: proposal.clientName,
                    color: theme.colorScheme.onSurfaceVariant,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                if (proposal.timeline.isNotEmpty)
                  StatusBadge(
                    label: proposal.timeline,
                    color: c.warningAmber,
                    backgroundColor: c.warningAmberBg,
                  ),
                if (proposal.budget > 0)
                  StatusBadge(
                    label: formatCurrency(proposal.budget, proposal.currency),
                    color: c.profitGreen,
                    backgroundColor: c.profitGreenBg,
                  ),
              ],
            ),
            if (proposal.summary.isNotEmpty) ...[
              const Divider(height: 16),
              Text(
                proposal.summary,
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
            ],
            if (proposal.deliverables.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Deliverables',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              for (final d in proposal.deliverables)
                Text('• $d', style: const TextStyle(fontSize: 12)),
            ],
            if (proposal.sprintOutline.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Sprint Plan',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              for (final s in proposal.sprintOutline)
                Text('• $s', style: const TextStyle(fontSize: 12)),
            ],
            if (proposal.paymentTerms.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Payment Schedule: ${proposal.paymentTerms}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (proposal.nextSteps.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Next Steps: ${proposal.nextSteps}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const Divider(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Copy Proposal'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _share(context),
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: const Text('Share'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onConvertToErp,
                  icon: const Icon(Icons.rocket_launch_outlined, size: 15),
                  label: const Text('Add to ERP'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
