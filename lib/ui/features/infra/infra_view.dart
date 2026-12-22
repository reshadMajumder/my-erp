import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/infra_asset.dart';
import '../../core/erp_store.dart';
import '../../core/widgets/countdown_chip.dart';
import '../../core/widgets/empty_state_view.dart';
import '../projects/dialogs/infra_form_dialog.dart';

class InfraView extends StatefulWidget {
  const InfraView({super.key, required this.store});

  final ErpStore store;

  @override
  State<InfraView> createState() => _InfraViewState();
}

class _InfraViewState extends State<InfraView> {
  String _filter = 'all';

  Future<void> _openForm([InfraAsset? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => InfraFormDialog(store: widget.store, existing: existing),
    );
    if (saved == true) await widget.store.refreshAll();
  }

  Future<void> _confirmDelete(InfraAsset asset) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete asset?'),
        content: Text('Delete "${asset.name}"?'),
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
    await widget.store.infraRepo.deleteAsset(asset.id);
    await widget.store.refreshAll();
  }

  Future<void> _renew(InfraAsset asset) async {
    final next = await widget.store.infraRepo.renewAsset(asset);
    await widget.store.refreshAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Renewed until ${formatDate(next)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final items = widget.store.infraAssets.where((a) {
          switch (_filter) {
            case 'expiring':
              return a.daysUntilRenewal() <= 30;
            case 'agency':
              return a.paidBy == PaidBy.agency;
            case 'client':
              return a.paidBy == PaidBy.client;
            default:
              return true;
          }
        }).toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton(
            tooltip: 'Add Asset',
            onPressed: _openForm,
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label:
                              Text('All (${widget.store.infraAssets.length})'),
                          visualDensity: VisualDensity.compact,
                          selected: _filter == 'all',
                          onSelected: (_) => setState(() => _filter = 'all'),
                        ),
                        ChoiceChip(
                          label: const Text('≤ 30d'),
                          visualDensity: VisualDensity.compact,
                          selected: _filter == 'expiring',
                          onSelected: (_) =>
                              setState(() => _filter = 'expiring'),
                        ),
                        ChoiceChip(
                          label: const Text('Agency'),
                          visualDensity: VisualDensity.compact,
                          selected: _filter == 'agency',
                          onSelected: (_) => setState(() => _filter = 'agency'),
                        ),
                        ChoiceChip(
                          label: const Text('Client'),
                          visualDensity: VisualDensity.compact,
                          selected: _filter == 'client',
                          onSelected: (_) => setState(() => _filter = 'client'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: items.isEmpty
                          ? EmptyStateView(
                              icon: Icons.dns_outlined,
                              title: 'No domains or hosting',
                              actionLabel: 'Add Asset',
                              onAction: _openForm,
                            )
                          : Align(
                              alignment: Alignment.topCenter,
                              child: Card(
                                clipBehavior: Clip.antiAlias,
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, idx) {
                                    final a = items[idx];
                                    return InkWell(
                                      onTap: () => _openForm(a),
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
                                                    a.name,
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
                                                    '${a.provider} · ${formatDate(a.renewalDate)} · ${formatCurrency(a.cost, a.currency, compact: true)} · ${a.paidBy.label}',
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
                                            const SizedBox(width: 8),
                                            CountdownChip(
                                              targetDate: a.renewalDate,
                                              urgentDays: 7,
                                            ),
                                            PopupMenuButton<String>(
                                              tooltip: 'Actions',
                                              icon: const Icon(
                                                Icons.more_vert_rounded,
                                                size: 18,
                                              ),
                                              onSelected: (v) {
                                                if (v == 'renew') {
                                                  _renew(a);
                                                } else if (v == 'edit') {
                                                  _openForm(a);
                                                } else if (v == 'delete') {
                                                  _confirmDelete(a);
                                                }
                                              },
                                              itemBuilder: (_) => [
                                                if (a.billingCycle !=
                                                    BillingCycle.oneTime)
                                                  const PopupMenuItem(
                                                    value: 'renew',
                                                    child:
                                                        Text('Mark Renewed'),
                                                  ),
                                                const PopupMenuItem(
                                                  value: 'edit',
                                                  child: Text('Edit'),
                                                ),
                                                const PopupMenuItem(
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
