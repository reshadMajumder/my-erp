import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/expense.dart';
import '../../../core/erp_store.dart';

/// Mobile-safe form for recording part-time salary, bonuses, retainers, or other income.
class IncomeFormDialog extends StatefulWidget {
  const IncomeFormDialog({
    super.key,
    required this.store,
    this.existing,
  });

  final ErpStore store;
  final IncomeEntry? existing;

  @override
  State<IncomeFormDialog> createState() => _IncomeFormDialogState();
}

class _IncomeFormDialogState extends State<IncomeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.existing?.title ?? 'Monthly Salary',
  );
  late final TextEditingController _employer = TextEditingController(
    text: widget.existing?.employerOrSource ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.existing != null
        ? (widget.existing!.amount == widget.existing!.amount.roundToDouble()
            ? widget.existing!.amount.toStringAsFixed(0)
            : widget.existing!.amount.toStringAsFixed(2))
        : '',
  );
  late final TextEditingController _method = TextEditingController(
    text: widget.existing?.paymentMethod ?? '',
  );
  late final TextEditingController _notes = TextEditingController(
    text: widget.existing?.notes ?? '',
  );

  late IncomeSourceType _sourceType =
      widget.existing?.sourceType ?? IncomeSourceType.partTimeSalary;
  late IncomeStatus _status =
      widget.existing?.status ?? IncomeStatus.received;
  late DateTime _date = widget.existing?.receivedDate ?? DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _employer.dispose();
    _amount.dispose();
    _method.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final amount = double.parse(_amount.text.replaceAll(',', '').trim());
      if (widget.existing == null) {
        await widget.store.expenseRepo.createIncome(
          sourceType: _sourceType,
          title: _title.text.trim(),
          employerOrSource: _employer.text,
          amount: amount,
          currency: widget.store.settings.defaultCurrency,
          status: _status,
          receivedDate: _date,
          paymentMethod: _method.text,
          notes: _notes.text,
        );
      } else {
        await widget.store.expenseRepo.updateIncome(
          id: widget.existing!.id,
          sourceType: _sourceType,
          title: _title.text.trim(),
          employerOrSource: _employer.text,
          amount: amount,
          status: _status,
          receivedDate: _date,
          paymentMethod: _method.text,
          notes: _notes.text,
        );
      }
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
    final isEdit = widget.existing != null;
    final curr =
        widget.existing?.currency ?? widget.store.settings.defaultCurrency;

    return AlertDialog(
      title: Text(isEdit ? 'Edit Salary / Income' : 'Add Salary / Income'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<IncomeSourceType>(
                    initialValue: _sourceType,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Source Type'),
                    items: IncomeSourceType.values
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
                      if (v != null) setState(() => _sourceType = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _title,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Title *',
                      hintText: 'e.g., December Part-Time Salary',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _employer,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Company / Employer',
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final amtField = TextFormField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount ($curr) *',
                        ),
                        validator: (v) {
                          final n = double.tryParse(
                            (v ?? '').replaceAll(',', '').trim(),
                          );
                          if (n == null || n < 0) return 'Enter valid amount';
                          return null;
                        },
                      );
                      final statusField = DropdownButtonFormField<IncomeStatus>(
                        initialValue: _status,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: IncomeStatus.values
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
                      );
                      if (constraints.maxWidth < 310) {
                        return Column(
                          children: [
                            amtField,
                            const SizedBox(height: 12),
                            statusField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: amtField),
                          const SizedBox(width: 10),
                          Expanded(child: statusField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today, size: 16),
                    label: Text(
                      _status == IncomeStatus.received
                          ? 'Received: ${formatDate(_date)}'
                          : 'Expected: ${formatDate(_date)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _method,
                    decoration: const InputDecoration(
                      labelText: 'Payment Method',
                      hintText: 'Bank / Cash / Wise',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                    ),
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
          child: Text(_saving ? 'Saving...' : (isEdit ? 'Update' : 'Save')),
        ),
      ],
    );
  }
}
