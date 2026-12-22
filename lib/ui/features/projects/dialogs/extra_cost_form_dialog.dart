import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/project.dart';
import '../../../core/erp_store.dart';

class ExtraCostFormDialog extends StatefulWidget {
  const ExtraCostFormDialog({
    super.key,
    required this.store,
    required this.project,
    this.existing,
  });

  final ErpStore store;
  final Project project;
  final ProjectExtraCost? existing;

  @override
  State<ExtraCostFormDialog> createState() => _ExtraCostFormDialogState();
}

class _ExtraCostFormDialogState extends State<ExtraCostFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _amount = TextEditingController(
    text: widget.existing != null
        ? (widget.existing!.amount == widget.existing!.amount.roundToDouble()
            ? widget.existing!.amount.toStringAsFixed(0)
            : widget.existing!.amount.toStringAsFixed(2))
        : '',
  );
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late ExtraCostCategory _category =
      widget.existing?.category ?? ExtraCostCategory.scopeAddition;
  late DateTime _date = widget.existing?.incurredDate ?? DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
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
      final parsedAmount = double.parse(_amount.text.replaceAll(',', '').trim());
      if (widget.existing == null) {
        await widget.store.projectRepo.createExtraCost(
          projectId: widget.project.id,
          title: _title.text.trim(),
          category: _category,
          amount: parsedAmount,
          currency: widget.project.currency,
          incurredDate: _date,
          notes: _notes.text,
        );
      } else {
        await widget.store.projectRepo.updateExtraCost(
          id: widget.existing!.id,
          title: _title.text.trim(),
          category: _category,
          amount: parsedAmount,
          incurredDate: _date,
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
    final curr = widget.project.currency;

    return AlertDialog(
      title: Text(isEdit ? 'Edit Extra Cost' : 'Add Extra Cost'),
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
                  Text(
                    'Base budget stays ${formatCurrency(widget.project.agreedBudget, curr)}. Extra costs add cleanly to total for auditing.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _title,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Cost Reason / Item *',
                      hintText: 'e.g., Extra payment gateway module',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ExtraCostCategory>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: ExtraCostCategory.values
                        .map(
                          (cat) => DropdownMenuItem(
                            value: cat,
                            child: Text(
                              cat.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _amount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Extra Amount ($curr) *',
                      hintText: 'e.g., 2000',
                    ),
                    validator: (v) {
                      final n = double.tryParse(
                        (v ?? '').replaceAll(',', '').trim(),
                      );
                      if (n == null || n < 0) return 'Enter valid amount';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today, size: 16),
                    label: Text(
                      'Date: ${formatDate(_date)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Audit Notes (Optional)',
                      hintText: 'Why it was added, client approval note, etc.',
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
          child: Text(_saving ? 'Saving...' : (isEdit ? 'Update' : 'Add Cost')),
        ),
      ],
    );
  }
}
