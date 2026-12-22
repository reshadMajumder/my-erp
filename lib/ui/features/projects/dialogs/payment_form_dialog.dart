import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/payment.dart';
import '../../../../domain/models/sprint.dart';
import '../../../core/erp_store.dart';

class PaymentFormDialog extends StatefulWidget {
  const PaymentFormDialog({
    super.key,
    required this.store,
    this.projectId,
    this.projectSprints = const [],
  });

  final ErpStore store;
  final String? projectId;
  final List<Sprint> projectSprints;

  @override
  State<PaymentFormDialog> createState() => _PaymentFormDialogState();
}

class _PaymentFormDialogState extends State<PaymentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _label = TextEditingController(text: 'Advance Payment');
  final _amount = TextEditingController();
  final _method = TextEditingController();
  final _refNo = TextEditingController();
  final _notes = TextEditingController();

  late String? _projectId = widget.projectId ??
      (widget.store.projects.isNotEmpty
          ? widget.store.projects.first.id
          : null);
  String? _sprintId;
  PaymentStatus _status = PaymentStatus.received;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _method.dispose();
    _refNo.dispose();
    _notes.dispose();
    super.dispose();
  }

  List<Sprint> get _sprintsForSelectedProject {
    if (widget.projectId != null) return widget.projectSprints;
    if (_projectId == null) return const [];
    return widget.store.sprints
        .where((s) => s.projectId == _projectId)
        .toList();
  }

  String get _currencyForSelectedProject {
    final p = widget.store.projects
        .where((pr) => pr.id == _projectId)
        .firstOrNull;
    return p?.currency ?? widget.store.settings.defaultCurrency;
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
    if (_projectId == null) return;
    setState(() => _saving = true);
    try {
      await widget.store.paymentRepo.createPayment(
        projectId: _projectId!,
        sprintId: _sprintId,
        label: _label.text,
        amount: double.parse(_amount.text.trim()),
        currency: _currencyForSelectedProject,
        status: _status,
        dueDate: _status == PaymentStatus.planned ? _date : null,
        paidAt: _status == PaymentStatus.received ? _date : null,
        paymentMethod: _method.text,
        referenceNo: _refNo.text,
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
    final sprints = _sprintsForSelectedProject;

    return AlertDialog(
      title: const Text('Record Client Payment'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.projectId == null) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _projectId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Project *'),
                      items: widget.store.projects
                          .map(
                            (p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(
                                p.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() {
                        _projectId = v;
                        _sprintId = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _label,
                    decoration: const InputDecoration(
                      labelText: 'Label *',
                      hintText: 'Advance / Mid chunk / Final settlement',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final amountField = TextFormField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount ($_currencyForSelectedProject) *',
                        ),
                        validator: (v) {
                          final n = double.tryParse((v ?? '').trim());
                          if (n == null || n <= 0) return 'Enter > 0';
                          return null;
                        },
                      );
                      final statusField =
                          DropdownButtonFormField<PaymentStatus>(
                        initialValue: _status,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: const [
                          DropdownMenuItem(
                            value: PaymentStatus.received,
                            child: Text(
                              'Received',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: PaymentStatus.planned,
                            child: Text(
                              'Planned',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      );
                      if (constraints.maxWidth < 310) {
                        return Column(
                          children: [
                            amountField,
                            const SizedBox(height: 12),
                            statusField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: amountField),
                          const SizedBox(width: 12),
                          Expanded(child: statusField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: ValueKey(_projectId),
                    initialValue: sprints.any((s) => s.id == _sprintId)
                        ? _sprintId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Link to Sprint (Optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'Not linked (flexible)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...sprints.map(
                        (s) => DropdownMenuItem<String?>(
                          value: s.id,
                          child: Text(
                            s.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _sprintId = v),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    _status == PaymentStatus.received
                        ? 'Paid on: ${formatDate(_date)}'
                        : 'Expected due date: ${formatDate(_date)}',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _method,
                        decoration: const InputDecoration(
                          labelText: 'Method',
                          hintText: 'Bank / Wise / Stripe / bKash',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _refNo,
                        decoration: const InputDecoration(
                          labelText: 'Reference #',
                        ),
                      ),
                    ),
                  ],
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
          child: Text(_saving ? 'Saving...' : 'Save Payment'),
        ),
      ],
    );
  }
}
