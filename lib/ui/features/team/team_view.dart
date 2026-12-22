import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/team.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/currency_text.dart';
import '../../core/widgets/empty_state_view.dart';

class TeamView extends StatefulWidget {
  const TeamView({super.key, required this.store});

  final ErpStore store;

  @override
  State<TeamView> createState() => _TeamViewState();
}

class _TeamViewState extends State<TeamView> {
  Future<void> _openForm([TeamMember? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MemberFormDialog(store: widget.store, existing: existing),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final currency = widget.store.settings.defaultCurrency;
        final c = context.erpColors;
        final summaries = widget.store.teamMemberSummaries;
        final totalEarned =
            summaries.fold<double>(0.0, (s, x) => s + x.totalEarned);
        final totalPaid =
            summaries.fold<double>(0.0, (s, x) => s + x.totalPaid);
        final totalOwed =
            summaries.fold<double>(0.0, (s, x) => s + x.totalOwed);
        final pad = MediaQuery.sizeOf(context).width < 600 ? 14.0 : 20.0;

        Widget summaryCell(String label, String value, [Color? color]) =>
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            );

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add Member',
            onPressed: () => _openForm(),
            child: const Icon(Icons.add),
          ),
          body: Padding(
            padding: EdgeInsets.all(pad),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: summaries.isEmpty
                    ? EmptyStateView(
                        icon: Icons.groups_outlined,
                        title: 'No team members yet',
                        actionLabel: 'Add Member',
                        onAction: () => _openForm(),
                      )
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 84),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  summaryCell('Members', '${summaries.length}'),
                                  const SizedBox(width: 10),
                                  summaryCell(
                                    'Earned',
                                    formatCurrency(
                                      totalEarned,
                                      currency,
                                      compact: true,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  summaryCell(
                                    'Paid',
                                    formatCurrency(
                                      totalPaid,
                                      currency,
                                      compact: true,
                                    ),
                                    c.profitGreen,
                                  ),
                                  const SizedBox(width: 10),
                                  summaryCell(
                                    'Owed',
                                    formatCurrency(
                                      totalOwed,
                                      currency,
                                      compact: true,
                                    ),
                                    totalOwed > 0 ? c.dangerRose : null,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (var idx = 0;
                                    idx < summaries.length;
                                    idx++) ...[
                                  if (idx > 0) const Divider(height: 1),
                                  Builder(
                                    builder: (context) {
                                      final s = summaries[idx];
                                      final m = s.member;
                                      return InkWell(
                                        onTap: () => _openForm(m),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 14,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      m.name,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 14.5,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '${m.primaryRole.label} · ${s.assignmentCount} project${s.assignmentCount == 1 ? '' : 's'}',
                                                      style: theme
                                                          .textTheme.bodySmall
                                                          ?.copyWith(
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  if (s.totalOwed > 0)
                                                    CurrencyText(
                                                      s.totalOwed,
                                                      currency: currency,
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13.5,
                                                        color: c.dangerRose,
                                                      ),
                                                    )
                                                  else
                                                    Text(
                                                      'Settled',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 12.5,
                                                        color: c.profitGreen,
                                                      ),
                                                    ),
                                                  Text(
                                                    'Earned ${formatCurrency(s.totalEarned, currency, compact: true)} · Paid ${formatCurrency(s.totalPaid, currency, compact: true)}',
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                      fontSize: 11,
                                                      color: theme.colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MemberFormDialog extends StatefulWidget {
  const _MemberFormDialog({required this.store, this.existing});
  final ErpStore store;
  final TeamMember? existing;

  @override
  State<_MemberFormDialog> createState() => _MemberFormDialogState();
}

class _MemberFormDialogState extends State<_MemberFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _email = TextEditingController(text: widget.existing?.email ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _payout =
      TextEditingController(text: widget.existing?.payoutDetails ?? '');
  late MemberRole _role = widget.existing?.primaryRole ?? MemberRole.developer;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _payout.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      if (widget.existing == null) {
        await widget.store.teamRepo.createMember(
          name: _name.text,
          primaryRole: _role,
          email: _email.text,
          phone: _phone.text,
          payoutDetails: _payout.text,
        );
      } else {
        await widget.store.teamRepo.updateMember(
          id: widget.existing!.id,
          name: _name.text,
          primaryRole: _role,
          email: _email.text,
          phone: _phone.text,
          payoutDetails: _payout.text,
          isActive: widget.existing!.isActive,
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
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Member' : 'Edit Member'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name *'),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<MemberRole>(
                    initialValue: _role,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: MemberRole.values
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
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Phone'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _payout,
                  decoration:
                      const InputDecoration(labelText: 'Payout Details'),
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
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
