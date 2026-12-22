import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/project.dart';
import '../../../../domain/models/sprint.dart';
import '../../../../domain/use_cases/sprint_delay_use_case.dart';
import '../../../core/erp_store.dart';
import '../../../core/theme/app_theme.dart';

class LogDelayDialog extends StatefulWidget {
  const LogDelayDialog({
    super.key,
    required this.store,
    required this.project,
    required this.allSprints,
    required this.targetSprint,
  });

  final ErpStore store;
  final Project project;
  final List<Sprint> allSprints;
  final Sprint targetSprint;

  @override
  State<LogDelayDialog> createState() => _LogDelayDialogState();
}

class _LogDelayDialogState extends State<LogDelayDialog> {
  final _formKey = GlobalKey<FormState>();
  final _daysCtrl = TextEditingController(text: '3');
  final _reasonCtrl = TextEditingController();
  DelayCause _cause = DelayCause.client;
  bool _cascade = true;
  bool _saving = false;

  @override
  void dispose() {
    _daysCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  SprintDelayPlan? get _preview {
    final days = int.tryParse(_daysCtrl.text.trim());
    if (days == null || days <= 0) return null;
    return widget.store.delayUseCase.calculateDelay(
      project: widget.project,
      allSprints: widget.allSprints,
      targetSprint: widget.targetSprint,
      extraDays: days,
      cascadeToFuture: _cascade,
    );
  }

  Future<void> _confirm() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final plan = _preview;
    if (plan == null) return;
    setState(() => _saving = true);
    try {
      await widget.store.sprintRepo.applySprintDelay(
        plan: plan,
        reason: _reasonCtrl.text,
        causedBy: _cause,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to log delay: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final c = context.erpColors;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text('Log Delay — ${widget.targetSprint.title}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 112,
                        child: TextFormField(
                          controller: _daysCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Extra Days *'),
                          onChanged: (_) => setState(() {}),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            if (n == null || n <= 0) return 'Enter > 0';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<DelayCause>(
                          isExpanded: true,
                          initialValue: _cause,
                          decoration: const InputDecoration(labelText: 'Cause'),
                          items: DelayCause.values
                              .map((dc) => DropdownMenuItem(
                                    value: dc,
                                    child: Text(
                                      dc.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _cause = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in const [1, 2, 3, 7])
                        ActionChip(
                          label: Text('+${d}d'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _daysCtrl.text = '$d';
                            setState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                TextFormField(
                  controller: _reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Reason for extra time *',
                    hintText: 'e.g. Waiting for client API keys / scope expansion',
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Reason is required' : null,
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _cascade,
                  onChanged: (v) => setState(() => _cascade = v),
                  title: const Text(
                    'Cascade to future sprints & project deadline',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'Automatically shifts subsequent incomplete sprints forward by the same extra days.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                if (preview != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.warningAmberBg.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: c.warningAmber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Live Schedule Impact Preview',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: c.warningAmber,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final shift in preview.shifts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              '• ${shift.sprint.title}: '
                              '${formatMonthDay(shift.sprint.currentEndDate)} → '
                              '${formatMonthDay(shift.newEndDate)}'
                              '${shift.isTarget ? ' (target)' : ' (shifted)'}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        const Divider(height: 12),
                        Text(
                          'Project Deadline: '
                          '${formatDate(preview.oldProjectEndDate)} → '
                          '${formatDate(preview.newProjectEndDate)} '
                          '(total +${preview.newProjectTotalDelayDays}d delayed)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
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
          onPressed: _saving ? null : _confirm,
          icon: const Icon(Icons.update_rounded, size: 18),
          label: Text(_saving ? 'Applying...' : 'Apply Extension'),
        ),
      ],
    );
  }
}
