import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/team.dart';
import '../../../core/erp_store.dart';

class PayoutFormDialog extends StatefulWidget {
  const PayoutFormDialog({
    super.key,
    required this.store,
    required this.assignmentFinancials,
  });

  final ErpStore store;
  final AssignmentFinancials assignmentFinancials;

  @override
  State<PayoutFormDialog> createState() => _PayoutFormDialogState();
}

class _PayoutFormDialogState extends State<PayoutFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.assignmentFinancials.remainingPayable > 0
        ? widget.assignmentFinancials.remainingPayable.toStringAsFixed(0)
        : '',
  );
  final _method = TextEditingController();
  final _notes = TextEditingController();
  PayoutStatus _status = PayoutStatus.paid;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _method.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final a = widget.assignmentFinancials.assignment;
      await widget.store.teamRepo.createPayout(
        assignmentId: a.id,
        projectId: a.projectId,
        teamMemberId: a.teamMemberId,
        amount: double.parse(_amount.text.trim()),
        currency: widget.assignmentFinancials.currency,
        status: _status,
        dueDate: _status == PayoutStatus.scheduled ? _date : null,
        paidAt: _status == PayoutStatus.paid ? _date : null,
        paymentMethod: _method.text,
        notes: _notes.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final af = widget.assignmentFinancials;
    return AlertDialog(
      title: Text(
        'Payout — ${af.assignment.teamMemberName ?? 'Member'}',
        overflow: TextOverflow.ellipsis,
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      Text(
                        'Accrued: ${formatCurrency(af.accruedAmount, af.currency)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        'Paid: ${formatCurrency(af.paidAmount, af.currency)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        'Remaining: ${formatCurrency(af.remainingPayable, af.currency)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _amount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Payout Amount (${af.currency}) *',
                    ),
                    validator: (v) {
                      final n = double.tryParse((v ?? '').trim());
                      if (n == null || n <= 0) return 'Enter > 0';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<PayoutStatus>(
                    initialValue: _status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: PayoutStatus.values
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(
                              s.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final p = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2040),
                    );
                    if (p != null) setState(() => _date = p);
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    _status == PayoutStatus.paid
                        ? 'Paid on: ${formatDate(_date)}'
                        : 'Scheduled due: ${formatDate(_date)}',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _method,
                  decoration: const InputDecoration(
                    labelText: 'Method',
                    hintText: 'Wise / Bank / bKash / PayPal',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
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
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save Payout'),
        ),
      ],
    );
  }
}
