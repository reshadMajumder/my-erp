import 'package:flutter/material.dart';

import '../../../domain/models/client.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/currency_text.dart';
import '../../core/widgets/empty_state_view.dart';

class ClientsView extends StatefulWidget {
  const ClientsView({super.key, required this.store});

  final ErpStore store;

  @override
  State<ClientsView> createState() => _ClientsViewState();
}

class _ClientsViewState extends State<ClientsView> {
  String _search = '';

  Future<void> _openForm([Client? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ClientFormDialog(store: widget.store, existing: existing),
    );
    if (saved == true) {
      await widget.store.refreshAll();
    }
  }

  Future<void> _confirmDelete(Client client) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete client?'),
        content: Text('Delete "${client.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.store.clientRepo.deleteClient(client.id);
      await widget.store.refreshAll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final currency = widget.store.settings.defaultCurrency;
        final c = context.erpColors;
        final q = _search.trim().toLowerCase();
        final list = widget.store.clients.where((cs) {
          if (q.isEmpty) return true;
          return cs.client.name.toLowerCase().contains(q) ||
              (cs.client.company?.toLowerCase().contains(q) ?? false) ||
              (cs.client.email?.toLowerCase().contains(q) ?? false);
        }).toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add Client',
            onPressed: () => _openForm(),
            child: const Icon(Icons.add),
          ),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search, size: 19),
                          hintText: 'Search clients...',
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _search = v),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: list.isEmpty
                          ? EmptyStateView(
                              icon: Icons.business_outlined,
                              title: 'No clients yet',
                              actionLabel: 'Add Client',
                              onAction: () => _openForm(),
                            )
                          : Align(
                              alignment: Alignment.topCenter,
                              child: Card(
                                clipBehavior: Clip.antiAlias,
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: list.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, index) {
                                    final item = list[index];
                                    final cl = item.client;
                                    final meta = [
                                      '${item.activeProjectCount}/${item.projectCount} projects',
                                      if (cl.contactChannel != null &&
                                          cl.contactChannel!.isNotEmpty)
                                        cl.contactChannel!
                                      else if (cl.email != null &&
                                          cl.email!.isNotEmpty)
                                        cl.email!,
                                    ].join(' · ');

                                    return InkWell(
                                      onTap: () => _openForm(cl),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          13,
                                          6,
                                          13,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    cl.displayName,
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
                                                    meta,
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
                                                CurrencyText(
                                                  item.totalCollected,
                                                  currency: currency,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13.5,
                                                    color: c.profitGreen,
                                                  ),
                                                ),
                                                if (item.remainingBalance > 0)
                                                  Text(
                                                    'Due ${formatCurrencyShort(item.remainingBalance, currency)}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: c.warningAmber,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            PopupMenuButton<String>(
                                              tooltip: 'Actions',
                                              icon: const Icon(
                                                Icons.more_vert_rounded,
                                                size: 18,
                                              ),
                                              onSelected: (v) {
                                                if (v == 'edit') {
                                                  _openForm(cl);
                                                } else if (v == 'delete') {
                                                  _confirmDelete(cl);
                                                }
                                              },
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                  value: 'edit',
                                                  child: Text('Edit'),
                                                ),
                                                PopupMenuItem(
                                                  value: 'delete',
                                                  child: Text('Delete'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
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

String formatCurrencyShort(double amount, String currency) {
  if (amount >= 1000) {
    return '$currency ${(amount / 1000).toStringAsFixed(1)}k';
  }
  return '$currency ${amount.toStringAsFixed(0)}';
}

class _ClientFormDialog extends StatefulWidget {
  const _ClientFormDialog({required this.store, this.existing});
  final ErpStore store;
  final Client? existing;

  @override
  State<_ClientFormDialog> createState() => _ClientFormDialogState();
}

class _ClientFormDialogState extends State<_ClientFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _company =
      TextEditingController(text: widget.existing?.company ?? '');
  late final _email = TextEditingController(text: widget.existing?.email ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _channel =
      TextEditingController(text: widget.existing?.contactChannel ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _company.dispose();
    _email.dispose();
    _phone.dispose();
    _channel.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      if (widget.existing == null) {
        await widget.store.clientRepo.createClient(
          name: _name.text,
          company: _company.text,
          email: _email.text,
          phone: _phone.text,
          contactChannel: _channel.text,
          notes: _notes.text,
        );
      } else {
        await widget.store.clientRepo.updateClient(
          id: widget.existing!.id,
          name: _name.text,
          company: _company.text,
          email: _email.text,
          phone: _phone.text,
          contactChannel: _channel.text,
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
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Client' : 'Edit Client'),
      content: SizedBox(
        width: 420,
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
                TextFormField(
                  controller: _company,
                  decoration: const InputDecoration(labelText: 'Company'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _phone,
                        decoration: const InputDecoration(labelText: 'Phone'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _channel,
                        decoration: const InputDecoration(labelText: 'Channel'),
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
