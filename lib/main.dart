import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/config/env_config.dart';
import 'data/services/biometric_auth_service.dart';
import 'data/services/notification_service.dart';
import 'ui/core/erp_store.dart';
import 'ui/core/routing/app_router.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/core/widgets/animated_splash_view.dart';
import 'ui/features/ai_manager/ai_chat_sheet.dart';
import 'ui/features/auth/login_view.dart';
import 'ui/features/auth/super_user_setup_view.dart';
import 'ui/features/setup/neon_setup_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final envConfig = await EnvConfig.load();
  final store = ErpStore(
    envConfig: envConfig,
    notificationService: LocalNotificationService(),
    biometricService: LocalBiometricAuthService(),
  );
  runApp(MyErpApp(store: store));
  store.initialize();
}

class MyErpApp extends StatefulWidget {
  const MyErpApp({super.key, required this.store});

  final ErpStore store;

  @override
  State<MyErpApp> createState() => _MyErpAppState();
}

class _MyErpAppState extends State<MyErpApp> with WidgetsBindingObserver {
  late final GoRouter _router = buildAppRouter(widget.store);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.store.aiManager.onAppLifecycleChanged(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    widget.store.dispose();
    super.dispose();
  }

  void _exitChatToDashboard() {
    widget.store.aiManager.exitChatOnlyToFullErp();
    _router.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, widget.store.aiManager]),
      builder: (context, _) {
        if (widget.store.status == ConnectionStatus.ready &&
            widget.store.authStatus == AuthStatus.authenticated) {
          if (widget.store.aiManager.isChatOnlyMode) {
            return MaterialApp(
              title: 'ShipSprint AI',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.system,
              home: AiChatSheet(
                aiStore: widget.store.aiManager,
                isChatOnlyMode: true,
                onClose: _exitChatToDashboard,
                onOpenFullErp: _exitChatToDashboard,
              ),
            );
          }

          return MaterialApp.router(
            title: widget.store.settings.agencyName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.system,
            routerConfig: _router,
          );
        }

        final home = switch (widget.store.status) {
          ConnectionStatus.initializing || ConnectionStatus.connecting =>
            const AnimatedSplashView(
              key: ValueKey('splash'),
              statusText: 'Connecting to workspace...',
            ),
          ConnectionStatus.ready => switch (widget.store.authStatus) {
              AuthStatus.needsSuperUserSetup => SuperUserSetupView(
                  key: const ValueKey('super_user_setup'),
                  store: widget.store,
                ),
              _ => LoginView(
                  key: const ValueKey('login'),
                  store: widget.store,
                ),
            },
          _ => NeonSetupView(
              key: const ValueKey('neon_setup'),
              store: widget.store,
            ),
        };

        return MaterialApp(
          title: 'ShipSprint',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.system,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final scale = Tween<double>(begin: 0.985, end: 1.0).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              );
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: scale, child: child),
              );
            },
            child: home,
          ),
        );
      },
    );
  }
}
