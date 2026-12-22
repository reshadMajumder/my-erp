import 'package:flutter/material.dart';

import '../../../../core/utils/db_parsers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../domain/models/infra_asset.dart';
import '../../../core/erp_store.dart';

class InfraFormDialog extends StatefulWidget {
  const InfraFormDialog({
    super.key,
    required this.store,
    this.projectId,
    this.clientId,
    this.existing,
  });

  final ErpStore store;
  final String? projectId;
  final String? clientId;
  final InfraAsset? existing;

  @override
  State<InfraFormDialog> createState() => _InfraFormDialogState();
}

class _InfraFormDialogState extends State<InfraFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _provider =
      TextEditingController(text: widget.existing?.provider ?? '');
  late final _cost = TextEditingController(
    text: widget.existing != null
        ? widget.existing!.cost.toStringAsFixed(
            widget.existing!.cost == widget.existing!.cost.roundToDouble()
                ? 0
                : 2,
          )
        : '0',
  );
  late final _warnDays = TextEditingController(
    text: (widget.existing?.reminderDaysBefore ?? 30).toString(),
  );
  late final _accountHint =
      TextEditingController(text: widget.existing?.accountHint ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');

  late InfraAssetType _type =
      widget.existing?.assetType ?? InfraAssetType.domain;
  late BillingCycle _cycle =
      widget.existing?.billingCycle ?? BillingCycle.yearly;
  late PaidBy _paidBy = widget.existing?.paidBy ?? PaidBy.client;
  late InfraStatus _status = widget.existing?.status ?? InfraStatus.active;
  late String _currency =
      widget.existing?.currency ?? widget.store.settings.defaultCurrency;
  late String? _selectedProjectId =
      widget.existing?.projectId ?? widget.projectId;
  late DateTime _renewalDate = widget.existing?.renewalDate ??
      addCalendarDays(dateOnly(DateTime.now()), 30);
  late bool _autoRenew = widget.existing?.autoRenew ?? false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _provider.dispose();
    _cost.dispose();
    _warnDays.dispose();
    _accountHint.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final parsedCost = double.tryParse(_cost.text.trim()) ?? 0;
      final parsedWarn = int.tryParse(_warnDays.text.trim()) ?? 30;
      if (widget.existing == null) {
        await widget.store.infraRepo.createAsset(
          projectId: _selectedProjectId,
          clientId: widget.clientId,
          assetType: _type,
          name: _name.text,
          provider: _provider.text,
          renewalDate: _renewalDate,
          billingCycle: _cycle,
          cost: parsedCost,
          currency: _currency,
          paidBy: _paidBy,
          autoRenew: _autoRenew,
          reminderDaysBefore: parsedWarn,
          accountHint: _accountHint.text,
          notes: _notes.text,
        );
      } else {
        await widget.store.infraRepo.updateAsset(
          id: widget.existing!.id,
          projectId: _selectedProjectId,
          clientId: widget.existing!.clientId ?? widget.clientId,
          assetType: _type,
          name: _name.text,
          provider: _provider.text,
          renewalDate: _renewalDate,
          billingCycle: _cycle,
          cost: parsedCost,
          currency: _currency,
          paidBy: _paidBy,
          autoRenew: _autoRenew,
          reminderDaysBefore: parsedWarn,
          status: _status,
          accountHint: _accountHint.text,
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
    return AlertDialog(
      title: Text(
        isEdit
            ? 'Edit Domain / Hosting / Service'
            : 'Add Domain / Hosting / Service',
      ),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Asset Name *',
                    hintText: 'e.g. acmeapp.com or Production VPS',
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<InfraAssetType>(
                        initialValue: _type,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: InfraAssetType.values
                            .map((t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(t.label),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _type = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _provider,
                        decoration: const InputDecoration(
                          labelText: 'Provider *',
                          hintText: 'Cloudflare / Namecheap / DO',
                        ),
                        validator: (v) =>
                            (v ?? '').trim().isEmpty ? 'Required' : null,
                      ),
                    ),
                  ],
                ),
                if (widget.projectId == null &&
                    widget.store.projects.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: widget.store.projects
                            .any((p) => p.id == _selectedProjectId)
                        ? _selectedProjectId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Linked Project (Optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Agency / Unlinked'),
                      ),
                      ...widget.store.projects.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.title),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _selectedProjectId = v),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<BillingCycle>(
                        initialValue: _cycle,
                        decoration:
                            const InputDecoration(labelText: 'Billing Cycle'),
                        items: BillingCycle.values
                            .map((bc) => DropdownMenuItem(
                                  value: bc,
                                  child: Text(bc.label),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _cycle = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<PaidBy>(
                        initialValue: _paidBy,
                        decoration: const InputDecoration(labelText: 'Paid By'),
                        items: PaidBy.values
                            .map((pb) => DropdownMenuItem(
                                  value: pb,
                                  child: Text(pb.label),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _paidBy = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (isEdit) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<InfraStatus>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: InfraStatus.values
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.label),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _cost,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Cost'),
                        validator: (v) {
                          final n = double.tryParse((v ?? '').trim());
                          if (n == null || n < 0) return 'Enter >= 0';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: kSupportedCurrencies.contains(_currency)
                            ? _currency
                            : 'USD',
                        decoration:
                            const InputDecoration(labelText: 'Currency'),
                        items: kSupportedCurrencies
                            .map((c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _currency = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _warnDays,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Warn (d)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _renewalDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2040),
                    );
                    if (picked != null) setState(() => _renewalDate = picked);
                  },
                  icon: const Icon(Icons.event_repeat_rounded, size: 16),
                  label: Text('Renewal Date: ${formatDate(_renewalDate)}'),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _autoRenew,
                  onChanged: (v) => setState(() => _autoRenew = v),
                  title: const Text('Auto-renew enabled at provider'),
                ),
                TextFormField(
                  controller: _accountHint,
                  decoration: const InputDecoration(
                    labelText: 'Account Hint (no passwords!)',
                    hintText: 'e.g. client-cloudflare@email.com',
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
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save Asset'),
        ),
      ],
    );
  }
}
