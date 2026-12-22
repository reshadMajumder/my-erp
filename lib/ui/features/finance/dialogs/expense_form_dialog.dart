import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/expense.dart';
import '../../../../domain/models/project.dart';
import '../../../core/erp_store.dart';

/// Clean, mobile-safe form for creating/editing both project expenses
/// (with optional exact pass-through or markup charge added to the client's bill)
/// and global/personal expenses (business tools, owner withdrawals, job costs).
class ExpenseFormDialog extends StatefulWidget {
  const ExpenseFormDialog({
    super.key,
    required this.store,
    this.fixedProject,
    this.existing,
    this.initialScope,
  });

  final ErpStore store;
  final Project? fixedProject;
  final ExpenseEntry? existing;
  final ExpenseScope? initialScope;

  @override
  State<ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title =
      TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _amount = TextEditingController(
    text: widget.existing != null
        ? _fmtNum(widget.existing!.amount)
        : '',
  );
  late final TextEditingController _vendor =
      TextEditingController(text: widget.existing?.vendor ?? '');
  late final TextEditingController _method =
      TextEditingController(text: widget.existing?.paymentMethod ?? '');
  late final TextEditingController _notes =
      TextEditingController(text: widget.existing?.notes ?? '');
  final TextEditingController _billClientAmount = TextEditingController();

  late ExpenseScope _scope;
  String? _projectId;
  late ExpenseCategory _category;
  late DateTime _date;
  bool _billClient = false;
  bool _billAmountEditedManually = false;
  bool _saving = false;

  static String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (widget.fixedProject != null) {
      _scope = ExpenseScope.project;
      _projectId = widget.fixedProject!.id;
    } else if (ex != null) {
      _scope = ex.projectId != null ? ExpenseScope.project : ex.scope;
      _projectId = ex.projectId;
    } else {
      _scope = widget.initialScope ??
          (widget.store.projects.isNotEmpty
              ? ExpenseScope.businessTool
              : ExpenseScope.ownerWithdrawal);
      if (_scope == ExpenseScope.project && widget.store.projects.isNotEmpty) {
        _projectId = widget.store.projects.first.id;
      }
    }

    _category = ex?.category ??
        switch (_scope) {
          ExpenseScope.project => ExpenseCategory.clientPassthrough,
          ExpenseScope.ownerWithdrawal => ExpenseCategory.ownerWithdrawal,
          ExpenseScope.salaryExpense => ExpenseCategory.jobExpense,
          ExpenseScope.personal => ExpenseCategory.other,
          ExpenseScope.businessTool => ExpenseCategory.softwareTool,
        };
    _date = ex?.expenseDate ?? DateTime.now();

    _amount.addListener(() {
      if (_billClient && !_billAmountEditedManually) {
        _billClientAmount.text = _amount.text;
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _vendor.dispose();
    _method.dispose();
    _notes.dispose();
    _billClientAmount.dispose();
    super.dispose();
  }

  String get _currency {
    final pid = widget.fixedProject?.id ??
        (_scope == ExpenseScope.project ? _projectId : null);
    if (pid != null) {
      final p =
          widget.store.projects.where((pr) => pr.id == pid).firstOrNull;
      if (p != null) return p.currency;
    }
    return widget.existing?.currency ?? widget.store.settings.defaultCurrency;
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
      final resolvedProjectId = widget.fixedProject?.id ??
          (_scope == ExpenseScope.project ? _projectId : null);
      if (_scope == ExpenseScope.project && resolvedProjectId == null) {
        throw StateError('Select a project for this expense.');
      }

      if (widget.existing == null) {
        await widget.store.expenseRepo.createExpense(
          projectId: resolvedProjectId,
          scope: _scope,
          title: _title.text.trim(),
          category: _category,
          amount: amount,
          currency: _currency,
          expenseDate: _date,
          vendor: _vendor.text,
          paymentMethod: _method.text,
          notes: _notes.text,
        );

        // Optional pass-through / markup charge added straight to the client's bill
        if (resolvedProjectId != null && _billClient) {
          final charge = double.tryParse(
                _billClientAmount.text.replaceAll(',', '').trim(),
              ) ??
              amount;
          if (charge > 0) {
            await widget.store.projectRepo.createExtraCost(
              projectId: resolvedProjectId,
              title: _title.text.trim(),
              category: _category == ExpenseCategory.domainHosting
                  ? ExtraCostCategory.infrastructure
                  : ExtraCostCategory.scopeAddition,
              amount: charge,
              currency: _currency,
              incurredDate: _date,
              notes: charge == amount
                  ? 'Pass-through at exact cost (${formatCurrency(amount, _currency)})'
                  : 'Billed ${formatCurrency(charge, _currency)} (actual cost ${formatCurrency(amount, _currency)})',
            );
          }
        }
      } else {
        await widget.store.expenseRepo.updateExpense(
          id: widget.existing!.id,
          projectId: resolvedProjectId,
          scope: _scope,
          title: _title.text.trim(),
          category: _category,
          amount: amount,
          expenseDate: _date,
          vendor: _vendor.text,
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
    final canLinkClientBill =
        !isEdit && (_scope == ExpenseScope.project || widget.fixedProject != null);
    final curr = _currency;

    return AlertDialog(
      title: Text(
        isEdit
            ? 'Edit Expense'
            : (widget.fixedProject != null
                ? 'Add Project Expense'
                : 'Add Expense / Withdrawal'),
        overflow: TextOverflow.ellipsis,
      ),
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
                  if (widget.fixedProject == null) ...[
                    DropdownButtonFormField<ExpenseScope>(
                      initialValue: _scope,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Expense Type'),
                      items: ExpenseScope.values
                          .where(
                            (s) =>
                                s != ExpenseScope.project ||
                                widget.store.projects.isNotEmpty,
                          )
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
                        if (v == null) return;
                        setState(() {
                          _scope = v;
                          if (v == ExpenseScope.project &&
                              _projectId == null &&
                              widget.store.projects.isNotEmpty) {
                            _projectId = widget.store.projects.first.id;
                          } else if (v != ExpenseScope.project) {
                            _projectId = null;
                            _billClient = false;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (widget.fixedProject == null &&
                      _scope == ExpenseScope.project &&
                      widget.store.projects.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: widget.store.projects
                              .any((p) => p.id == _projectId)
                          ? _projectId
                          : widget.store.projects.first.id,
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
                      onChanged: (v) => setState(() => _projectId = v),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _title,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Paid For / Title *',
                      hintText: 'e.g., Domain acme.com, Cursor Pro, Withdrawal',
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ExpenseCategory>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: ExpenseCategory.values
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
                      labelText: 'Actual Cost Paid ($curr) *',
                      hintText: 'e.g., 15',
                    ),
                    validator: (v) {
                      final n = double.tryParse(
                        (v ?? '').replaceAll(',', '').trim(),
                      );
                      if (n == null || n < 0) return 'Enter valid amount';
                      return null;
                    },
                  ),
                  if (canLinkClientBill) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _billClient,
                      onChanged: (v) {
                        setState(() {
                          _billClient = v;
                          if (v && !_billAmountEditedManually) {
                            _billClientAmount.text = _amount.text;
                          }
                        });
                      },
                      title: const Text(
                        "Also add to client's bill?",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Keep same price for pass-through or higher for profit',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    if (_billClient) ...[
                      TextFormField(
                        controller: _billClientAmount,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => _billAmountEditedManually = true,
                        decoration: InputDecoration(
                          labelText: 'Client Charge Amount ($curr)',
                          hintText: 'Same as cost or add your margin',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ] else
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
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final vendorField = TextFormField(
                        controller: _vendor,
                        decoration: const InputDecoration(
                          labelText: 'Vendor / Paid To',
                          hintText: 'Cloudflare / Self',
                        ),
                      );
                      final methodField = TextFormField(
                        controller: _method,
                        decoration: const InputDecoration(
                          labelText: 'Method',
                          hintText: 'Card / Cash / Bank',
                        ),
                      );
                      if (constraints.maxWidth < 310) {
                        return Column(
                          children: [
                            vendorField,
                            const SizedBox(height: 12),
                            methodField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: vendorField),
                          const SizedBox(width: 10),
                          Expanded(child: methodField),
                        ],
                      );
                    },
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
