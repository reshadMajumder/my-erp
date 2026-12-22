import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/config/env_config.dart';
import 'package:my_erp/ui/core/erp_store.dart';
import 'package:my_erp/ui/core/routing/app_router.dart';
import 'package:my_erp/ui/core/theme/app_theme.dart';

void main() {
  testWidgets('AdaptiveShellScaffold renders cleanly across breakpoints', (
    tester,
  ) async {
    final store = ErpStore(
      envConfig: EnvConfig(databaseUrl: null, source: EnvUrlSource.none),
    );
    final router = buildAppRouter(store);

    for (final size in const [
      Size(1280, 800), // Desktop sidebar
      Size(768, 800), // Tablet rail
      Size(390, 844), // Mobile bottom nav
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    router.dispose();
    store.dispose();
  });
}
