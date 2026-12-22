import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'brand_logo.dart';

class NavDestinationItem {
  const NavDestinationItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.route,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String route;
}

const List<NavDestinationItem> kPrimaryNavItems = [
  NavDestinationItem(
    label: 'Dashboard',
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard_rounded,
    route: '/dashboard',
  ),
  NavDestinationItem(
    label: 'Projects',
    icon: Icons.rocket_launch_outlined,
    selectedIcon: Icons.rocket_launch_rounded,
    route: '/projects',
  ),
  NavDestinationItem(
    label: 'Clients',
    icon: Icons.business_outlined,
    selectedIcon: Icons.business_rounded,
    route: '/clients',
  ),
  NavDestinationItem(
    label: 'Finance',
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet_rounded,
    route: '/finance',
  ),
  NavDestinationItem(
    label: 'Team',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups_rounded,
    route: '/team',
  ),
  NavDestinationItem(
    label: 'Domains',
    icon: Icons.dns_outlined,
    selectedIcon: Icons.dns_rounded,
    route: '/infra',
  ),
  NavDestinationItem(
    label: 'Notes',
    icon: Icons.sticky_note_2_outlined,
    selectedIcon: Icons.sticky_note_2_rounded,
    route: '/notes',
  ),
  NavDestinationItem(
    label: 'EMI Assets',
    icon: Icons.credit_score_outlined,
    selectedIcon: Icons.credit_score_rounded,
    route: '/emi',
  ),
];

class AdaptiveShellScaffold extends StatelessWidget {
  const AdaptiveShellScaffold({
    super.key,
    required this.navigationShell,
    required this.agencyName,
    required this.alertCount,
    this.isRefreshing = false,
    required this.onRefresh,
    this.onLock,
    this.onOpenAiChat,
    this.aiUnreadCount = 0,
  });

  final StatefulNavigationShell navigationShell;
  final String agencyName;
  final int alertCount;
  final bool isRefreshing;
  final VoidCallback onRefresh;
  final VoidCallback? onLock;
  final VoidCallback? onOpenAiChat;
  final int aiUnreadCount;

  void _onSelectBranch(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  bool get _isMacOS => defaultTargetPlatform == TargetPlatform.macOS;

  String get _modPrefix => _isMacOS ? '⌘' : 'Ctrl+';

  Map<ShortcutActivator, VoidCallback> _buildShortcutBindings(
    BuildContext context,
  ) {
    final useMeta = _isMacOS;
    final useCtrl = !_isMacOS;
    final digitKeys = const [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
    ];
    return {
      for (var i = 0; i < digitKeys.length && i < kPrimaryNavItems.length; i++)
        SingleActivator(digitKeys[i], meta: useMeta, control: useCtrl): () =>
            _onSelectBranch(i),
      SingleActivator(
        LogicalKeyboardKey.keyR,
        meta: useMeta,
        control: useCtrl,
      ): () {
        if (!isRefreshing) onRefresh();
      },
      SingleActivator(
        LogicalKeyboardKey.keyK,
        meta: useMeta,
        control: useCtrl,
      ): () {
        if (onOpenAiChat != null) onOpenAiChat!();
      },
      SingleActivator(
        LogicalKeyboardKey.comma,
        meta: useMeta,
        control: useCtrl,
      ): () => context.push('/settings'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedIndex = navigationShell.currentIndex;

    return CallbackShortcuts(
      bindings: _buildShortcutBindings(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (width >= 1024) {
            return Scaffold(
              body: Row(
                children: [
                  _DesktopSidebar(
                    agencyName: agencyName,
                    selectedIndex: selectedIndex,
                    alertCount: alertCount,
                    modPrefix: _modPrefix,
                    onSelectBranch: _onSelectBranch,
                    onOpenReminders: () => context.push('/reminders'),
                    onOpenSettings: () => context.push('/settings'),
                    onLock: onLock,
                    onOpenAiChat: onOpenAiChat,
                    aiUnreadCount: aiUnreadCount,
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Column(
                      children: [
                        _TopUtilityBar(
                          title: kPrimaryNavItems[selectedIndex].label,
                          alertCount: alertCount,
                          isRefreshing: isRefreshing,
                          modPrefix: _modPrefix,
                          aiUnreadCount: aiUnreadCount,
                          onRefresh: onRefresh,
                          onOpenReminders: () => context.push('/reminders'),
                          onOpenSettings: () => context.push('/settings'),
                          onOpenAiChat: onOpenAiChat,
                        ),
                        const Divider(height: 1),
                        Expanded(child: navigationShell),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          if (width >= 600) {
            return Scaffold(
              appBar: AppBar(
                title: Text(kPrimaryNavItems[selectedIndex].label),
                actions: [
                  _AlertBellButton(
                    count: alertCount,
                    onPressed: () => context.push('/reminders'),
                  ),
                  IconButton(
                    tooltip: 'Refresh cloud data',
                    onPressed: isRefreshing ? null : onRefresh,
                    icon: isRefreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => context.push('/settings'),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
              body: Row(
                children: [
                  LayoutBuilder(
                    builder: (context, railConstraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: railConstraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: NavigationRail(
                              selectedIndex: selectedIndex,
                              onDestinationSelected: _onSelectBranch,
                              labelType: NavigationRailLabelType.all,
                              destinations: kPrimaryNavItems
                                  .map(
                                    (item) => NavigationRailDestination(
                                      icon: Icon(item.icon),
                                      selectedIcon: Icon(item.selectedIcon),
                                      label: Text(item.label),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: navigationShell),
                ],
              ),
            );
          }

          // Mobile layout (< 600px) — 4 primary bottom nav tabs + drawer for the rest
          final mobileIndex = selectedIndex < 4 ? selectedIndex : 0;
          return Scaffold(
            appBar: AppBar(
              title: Text(kPrimaryNavItems[selectedIndex].label),
              actions: [
                _AlertBellButton(
                  count: alertCount,
                  onPressed: () => context.push('/reminders'),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: isRefreshing ? null : onRefresh,
                  icon: isRefreshing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            drawer: Drawer(
              child: SafeArea(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
                      child: Row(
                        children: [
                          const BrandLogo(size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              agencyName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(),
                    for (var i = 0; i < 7 && i < kPrimaryNavItems.length; i++)
                      ListTile(
                        leading: Icon(
                          selectedIndex == i
                              ? kPrimaryNavItems[i].selectedIcon
                              : kPrimaryNavItems[i].icon,
                        ),
                        title: Text(kPrimaryNavItems[i].label),
                        selected: selectedIndex == i,
                        onTap: () {
                          Navigator.of(context).pop();
                          _onSelectBranch(i);
                        },
                      ),
                    if (kPrimaryNavItems.length > 7) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                        child: Text(
                          'INDEPENDENT',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 0.9,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      for (var i = 7; i < kPrimaryNavItems.length; i++)
                        ListTile(
                          leading: Icon(
                            selectedIndex == i
                                ? kPrimaryNavItems[i].selectedIcon
                                : kPrimaryNavItems[i].icon,
                          ),
                          title: Text(kPrimaryNavItems[i].label),
                          selected: selectedIndex == i,
                          onTap: () {
                            Navigator.of(context).pop();
                            _onSelectBranch(i);
                          },
                        ),
                    ],
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Reminders'),
                      trailing: alertCount > 0
                          ? Badge(label: Text('$alertCount'))
                          : null,
                      onTap: () {
                        Navigator.of(context).pop();
                        context.push('/reminders');
                      },
                    ),
                    if (onOpenAiChat != null)
                      ListTile(
                        leading: const Icon(Icons.auto_awesome_rounded),
                        title: const Text('AI Chief of Staff'),
                        trailing: aiUnreadCount > 0
                            ? Badge(label: Text('$aiUnreadCount'))
                            : null,
                        onTap: () {
                          Navigator.of(context).pop();
                          onOpenAiChat!();
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.settings_outlined),
                      title: const Text('Settings & Neon DB'),
                      onTap: () {
                        Navigator.of(context).pop();
                        context.push('/settings');
                      },
                    ),
                    if (onLock != null)
                      ListTile(
                        leading: const Icon(Icons.lock_outline_rounded),
                        title: const Text('Lock / Sign Out'),
                        onTap: () {
                          Navigator.of(context).pop();
                          onLock!();
                        },
                      ),
                  ],
                ),
              ),
            ),
            body: navigationShell,
            bottomNavigationBar: NavigationBar(
              selectedIndex: mobileIndex,
              onDestinationSelected: _onSelectBranch,
              destinations: kPrimaryNavItems
                  .take(4)
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: item.label,
                    ),
                  )
                  .toList(),
            ),
          );
        },
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.agencyName,
    required this.selectedIndex,
    required this.alertCount,
    required this.modPrefix,
    required this.onSelectBranch,
    required this.onOpenReminders,
    required this.onOpenSettings,
    this.onLock,
    this.onOpenAiChat,
    this.aiUnreadCount = 0,
  });

  final String agencyName;
  final int selectedIndex;
  final int alertCount;
  final String modPrefix;
  final ValueChanged<int> onSelectBranch;
  final VoidCallback onOpenReminders;
  final VoidCallback onOpenSettings;
  final VoidCallback? onLock;
  final VoidCallback? onOpenAiChat;
  final int aiUnreadCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hintStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
    );

    return Material(
      color: theme.colorScheme.surface,
      child: SizedBox(
        width: 244,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                child: Row(
                  children: [
                    const BrandLogo(size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        agencyName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                    for (var i = 0; i < 7 && i < kPrimaryNavItems.length; i++)
                      _SidebarTile(
                        item: kPrimaryNavItems[i],
                        selected: selectedIndex == i,
                        shortcutHint: '$modPrefix${i + 1}',
                        onTap: () => onSelectBranch(i),
                      ),
                    if (kPrimaryNavItems.length > 7) ...[
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                        child: Text(
                          'INDEPENDENT',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 0.9,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      for (var i = 7; i < kPrimaryNavItems.length; i++)
                        _SidebarTile(
                          item: kPrimaryNavItems[i],
                          selected: selectedIndex == i,
                          shortcutHint: '$modPrefix${i + 1}',
                          onTap: () => onSelectBranch(i),
                        ),
                    ],
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading:
                          const Icon(Icons.notifications_outlined, size: 20),
                      title: const Text('Reminders'),
                      trailing: alertCount > 0
                          ? Badge(label: Text('$alertCount'))
                          : null,
                      onTap: onOpenReminders,
                    ),
                    if (onOpenAiChat != null)
                      ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading:
                            const Icon(Icons.auto_awesome_rounded, size: 20),
                        title: const Text('AI Chief of Staff'),
                        trailing: aiUnreadCount > 0
                            ? Badge(label: Text('$aiUnreadCount'))
                            : Text('${modPrefix}K', style: hintStyle),
                        onTap: onOpenAiChat,
                      ),
                    ListTile(
                      dense: true,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: const Icon(Icons.settings_outlined, size: 20),
                      title: const Text('Settings'),
                      trailing: Text('$modPrefix,', style: hintStyle),
                      onTap: onOpenSettings,
                    ),
                    if (onLock != null)
                      ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading:
                            const Icon(Icons.lock_outline_rounded, size: 20),
                        title: const Text('Lock / Sign Out'),
                        onTap: onLock,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.item,
    required this.selected,
    required this.onTap,
    this.shortcutHint,
  });

  final NavDestinationItem item;
  final bool selected;
  final VoidCallback onTap;
  final String? shortcutHint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.65)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: ListTile(
          dense: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          leading: Icon(
            selected ? item.selectedIcon : item.icon,
            size: 20,
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          title: Text(
            item.label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
            ),
          ),
          trailing: shortcutHint != null
              ? Text(
                  shortcutHint!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: (selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant)
                        .withValues(alpha: 0.65),
                  ),
                )
              : null,
          onTap: onTap,
        ),
      ),
    );
  }
}

class _TopUtilityBar extends StatelessWidget {
  const _TopUtilityBar({
    required this.title,
    required this.alertCount,
    required this.isRefreshing,
    required this.modPrefix,
    this.aiUnreadCount = 0,
    required this.onRefresh,
    required this.onOpenReminders,
    required this.onOpenSettings,
    this.onOpenAiChat,
  });

  final String title;
  final int alertCount;
  final bool isRefreshing;
  final String modPrefix;
  final int aiUnreadCount;
  final VoidCallback onRefresh;
  final VoidCallback onOpenReminders;
  final VoidCallback onOpenSettings;
  final VoidCallback? onOpenAiChat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 60,
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (onOpenAiChat != null) ...[
            Tooltip(
              message: 'Open AI Chief of Staff (${modPrefix}K)',
              child: FilledButton.tonalIcon(
                onPressed: onOpenAiChat,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                label: Text(
                  aiUnreadCount > 0 ? 'AI ($aiUnreadCount)' : 'AI',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          IconButton(
            tooltip: 'Refresh (${modPrefix}R)',
            onPressed: isRefreshing ? null : onRefresh,
            icon: isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          _AlertBellButton(count: alertCount, onPressed: onOpenReminders),
          IconButton(
            tooltip: 'Settings ($modPrefix,)',
            onPressed: onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
    );
  }
}

class _AlertBellButton extends StatelessWidget {
  const _AlertBellButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Reminders & Alerts',
      onPressed: onPressed,
      icon: count > 0
          ? Badge(
              label: Text('$count'),
              child: const Icon(Icons.notifications_outlined),
            )
          : const Icon(Icons.notifications_outlined),
    );
  }
}
