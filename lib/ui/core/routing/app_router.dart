import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../features/ai_manager/floating_chat_bubble.dart';
import '../../features/clients/clients_view.dart';
import '../../features/dashboard/dashboard_view.dart';
import '../../features/emi/emi_assets_view.dart';
import '../../features/finance/finance_view.dart';
import '../../features/infra/infra_view.dart';
import '../../features/notes/notes_view.dart';
import '../../features/projects/project_detail_view.dart';
import '../../features/projects/projects_view.dart';
import '../../features/reminders/reminders_view.dart';
import '../../features/settings/settings_view.dart';
import '../../features/team/team_view.dart';
import '../erp_store.dart';
import '../widgets/adaptive_shell_scaffold.dart';

CustomTransitionPage<void> _fadeSlidePage(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

GoRouter buildAppRouter(ErpStore store) {
  return GoRouter(
    initialLocation: '/dashboard',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              return FloatingAiChatOverlay(
                aiStore: store.aiManager,
                child: AdaptiveShellScaffold(
                  navigationShell: navigationShell,
                  agencyName: store.settings.agencyName,
                  alertCount: store.urgentAlertCount,
                  isRefreshing: store.isRefreshing,
                  onRefresh: store.refreshAll,
                  onLock: store.lockAndLogout,
                  onOpenAiChat: store.aiManager.restoreBubbleAndOpenChat,
                  aiUnreadCount: store.aiManager.unreadCount,
                ),
              );
            },
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => DashboardView(store: store),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/projects',
                builder: (context, state) => ProjectsView(store: store),
                routes: [
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) {
                      final id = state.pathParameters['id']!;
                      final tabStr = state.uri.queryParameters['tab'];
                      final tabIndex = int.tryParse(tabStr ?? '0') ?? 0;
                      return _fadeSlidePage(
                        state,
                        ProjectDetailView(
                          store: store,
                          projectId: id,
                          initialTab: tabIndex,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/clients',
                builder: (context, state) => ClientsView(store: store),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/finance',
                builder: (context, state) => FinanceView(store: store),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/team',
                builder: (context, state) => TeamView(store: store),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/infra',
                builder: (context, state) => InfraView(store: store),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/notes',
                builder: (context, state) => NotesView(store: store),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/emi',
                builder: (context, state) => EmiAssetsView(store: store),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/reminders',
        pageBuilder: (context, state) => _fadeSlidePage(
          state,
          RemindersView(store: store),
        ),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) => _fadeSlidePage(
          state,
          SettingsView(store: store),
        ),
      ),
    ],
  );
}
