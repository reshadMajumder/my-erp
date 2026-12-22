import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../domain/models/reminder.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/empty_state_view.dart';

class RemindersView extends StatefulWidget {
  const RemindersView({super.key, required this.store});

  final ErpStore store;

  @override
  State<RemindersView> createState() => _RemindersViewState();
}

class _RemindersViewState extends State<RemindersView> {
  AlertCategory? _category;
  bool _showHidden = false;

  Future<void> _snooze(String key, Duration duration) async {
    await widget.store.reminderRepo.snoozeReminder(key, duration);
    await widget.store.refreshAll();
  }

  Future<void> _dismiss(String key) async {
    await widget.store.reminderRepo.dismissReminder(key);
    await widget.store.refreshAll();
  }

  Future<void> _restore(String key) async {
    await widget.store.reminderRepo.restoreReminder(key);
    await widget.store.refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final c = context.erpColors;
          final theme = Theme.of(context);
          final now = DateTime.now();
          final items = widget.store.alerts
              .where((a) => _category == null || a.category == _category)
              .toList();
          final hiddenStates = widget.store.reminderStates.values
              .where((rs) => rs.isHidden(now))
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text('All (${widget.store.alerts.length})'),
                          visualDensity: VisualDensity.compact,
                          selected: !_showHidden && _category == null,
                          onSelected: (_) => setState(() {
                            _showHidden = false;
                            _category = null;
                          }),
                        ),
                        for (final cat in AlertCategory.values)
                          ChoiceChip(
                            label: Text(cat.label),
                            visualDensity: VisualDensity.compact,
                            selected: !_showHidden && _category == cat,
                            onSelected: (_) => setState(() {
                              _showHidden = false;
                              _category = cat;
                            }),
                          ),
                        FilterChip(
                          label: Text('Hidden (${hiddenStates.length})'),
                          visualDensity: VisualDensity.compact,
                          selected: _showHidden,
                          onSelected: (v) => setState(() => _showHidden = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: _showHidden
                          ? (hiddenStates.isEmpty
                              ? const EmptyStateView(
                                  icon: Icons.visibility_outlined,
                                  title: 'No hidden alerts',
                                )
                              : Align(
                                  alignment: Alignment.topCenter,
                                  child: Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      itemCount: hiddenStates.length,
                                      separatorBuilder: (_, _) =>
                                          const Divider(height: 1),
                                      itemBuilder: (context, idx) {
                                        final rs = hiddenStates[idx];
                                        final isSnoozed = rs.status ==
                                            ReminderStateStatus.snoozed;
                                        return ListTile(
                                          title: Text(
                                            rs.reminderKey,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            isSnoozed && rs.snoozedUntil != null
                                                ? 'Snoozed until ${formatDateTime(rs.snoozedUntil!)}'
                                                : 'Dismissed ${formatDate(rs.updatedAt)}',
                                          ),
                                          trailing: TextButton(
                                            onPressed: () =>
                                                _restore(rs.reminderKey),
                                            child: const Text('Restore'),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ))
                          : (items.isEmpty
                              ? const EmptyStateView(
                                  icon: Icons.notifications_none_rounded,
                                  title: 'All caught up',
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
                                        final dotColor = switch (a.severity) {
                                          AlertSeverity.critical =>
                                            c.dangerRose,
                                          AlertSeverity.urgent =>
                                            c.warningAmber,
                                          AlertSeverity.upcoming => c.infoBlue,
                                        };
                                        return InkWell(
                                          onTap: () =>
                                              context.go(a.targetRoute),
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              16,
                                              13,
                                              6,
                                              13,
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    color: dotColor,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        a.title,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          fontSize: 14,
                                                        ),
                                                      ),
                                                      Text(
                                                        '${a.category.label} · ${a.subtitle}',
                                                        style: theme
                                                            .textTheme.bodySmall
                                                            ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                PopupMenuButton<String>(
                                                  tooltip: 'Snooze or dismiss',
                                                  icon: const Icon(
                                                    Icons.more_vert_rounded,
                                                    size: 18,
                                                  ),
                                                  onSelected: (value) {
                                                    if (value == '1d') {
                                                      _snooze(
                                                        a.reminderKey,
                                                        const Duration(days: 1),
                                                      );
                                                    } else if (value == '3d') {
                                                      _snooze(
                                                        a.reminderKey,
                                                        const Duration(days: 3),
                                                      );
                                                    } else if (value == '7d') {
                                                      _snooze(
                                                        a.reminderKey,
                                                        const Duration(days: 7),
                                                      );
                                                    } else if (value ==
                                                        'dismiss') {
                                                      _dismiss(a.reminderKey);
                                                    }
                                                  },
                                                  itemBuilder: (_) => const [
                                                    PopupMenuItem(
                                                      value: '1d',
                                                      child:
                                                          Text('Snooze 1 day'),
                                                    ),
                                                    PopupMenuItem(
                                                      value: '3d',
                                                      child:
                                                          Text('Snooze 3 days'),
                                                    ),
                                                    PopupMenuItem(
                                                      value: '7d',
                                                      child:
                                                          Text('Snooze 7 days'),
                                                    ),
                                                    PopupMenuDivider(),
                                                    PopupMenuItem(
                                                      value: 'dismiss',
                                                      child: Text('Dismiss'),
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
                                )),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
