import 'package:flutter/material.dart';

import '../../../../domain/models/team.dart';
import '../../../core/erp_store.dart';

class AssignmentFormDialog extends StatefulWidget {
  const AssignmentFormDialog({
    super.key,
    required this.store,
    required this.projectId,
    required this.currency,
  });

  final ErpStore store;
  final String projectId;
  final String currency;

  @override
  State<AssignmentFormDialog> createState() => _AssignmentFormDialogState();
}

class _AssignmentFormDialogState extends State<AssignmentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _fixedCtrl = TextEditingController();
  final _pctCtrl = TextEditingController(text: '10');
  final _notesCtrl = TextEditingController();
  final _quickNameCtrl = TextEditingController();

  String? _memberId;
  bool _createQuickMember = false;
  AssignmentRole _role = AssignmentRole.developer;
  CompensationType _compType = CompensationType.fixed;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _memberId = widget.store.teamMembers.isNotEmpty
        ? widget.store.teamMembers.first.id
        : null;
    _createQuickMember = widget.store.teamMembers.isEmpty;
  }

  @override
  void dispose() {
    _fixedCtrl.dispose();
    _pctCtrl.dispose();
    _notesCtrl.dispose();
    _quickNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      String? resolvedMemberId = _memberId;
      if (_createQuickMember) {
        final created = await widget.store.teamRepo.createMember(
          name: _quickNameCtrl.text.trim(),
          primaryRole: _role == AssignmentRole.leadReferrer
              ? MemberRole.commissionPartner
              : MemberRole.developer,
        );
        resolvedMemberId = created.id;
      }
      if (resolvedMemberId == null) {
        throw StateError('Select or create a team member.');
      }

      await widget.store.teamRepo.createAssignment(
        projectId: widget.projectId,
        teamMemberId: resolvedMemberId,
        assignmentRole: _role,
        compensationType: _compType,
        fixedAmount: _compType == CompensationType.fixed
            ? (double.tryParse(_fixedCtrl.text.trim()) ?? 0)
            : 0,
        percentageRate: _compType != CompensationType.fixed
            ? (double.tryParse(_pctCtrl.text.trim()) ?? 0)
            : 0,
        notes: _notesCtrl.text,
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
    final members = widget.store.teamMembers;

    return AlertDialog(
      title: const Text('Assign Developer / Partner'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!_createQuickMember && members.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: members.any((m) => m.id == _memberId)
                          ? _memberId
                          : members.first.id,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Person *'),
                      items: members
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.id,
                              child: Text(
                                '${m.name} (${m.primaryRole.label})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _memberId = v),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => _createQuickMember = true),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add New Member'),
                      ),
                    ),
                  ] else ...[
                    TextFormField(
                      controller: _quickNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'New Member / Partner Name *',
                      ),
                      validator: (v) =>
                          _createQuickMember && (v ?? '').trim().isEmpty
                              ? 'Required'
                              : null,
                    ),
                    if (members.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () =>
                              setState(() => _createQuickMember = false),
                          child: const Text('Pick Existing'),
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  DropdownButtonFormField<AssignmentRole>(
                    initialValue: _role,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Role on Project'),
                    items: AssignmentRole.values
                        .map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(
                              r.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _role = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<CompensationType>(
                    initialValue: _compType,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Compensation Rule'),
                    items: CompensationType.values
                        .map(
                          (ct) => DropdownMenuItem(
                            value: ct,
                            child: Text(
                              ct.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _compType = v);
                    },
                  ),
                const SizedBox(height: 12),
                if (_compType == CompensationType.fixed)
                  TextFormField(
                    controller: _fixedCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Fixed Amount (${widget.currency}) *',
                    ),
                    validator: (v) {
                      final n = double.tryParse((v ?? '').trim());
                      if (n == null || n < 0) return 'Enter valid amount';
                      return null;
                    },
                  )
                else
                  TextFormField(
                    controller: _pctCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Commission Percentage (%) *',
                      hintText: 'e.g. 15 for 15%',
                    ),
                    validator: (v) {
                      final n = double.tryParse((v ?? '').trim());
                      if (n == null || n <= 0 || n > 100) {
                        return 'Enter 1–100';
                      }
                      return null;
                    },
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesCtrl,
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
          child: Text(_saving ? 'Assigning...' : 'Assign'),
        ),
      ],
    );
  }
}
