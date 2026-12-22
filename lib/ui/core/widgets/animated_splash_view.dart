import 'package:flutter/material.dart';

import 'brand_logo.dart';
import 'motion_widgets.dart';

/// Refined animated splash screen shown while ShipSprint connects to Neon.
class AnimatedSplashView extends StatefulWidget {
  const AnimatedSplashView({
    super.key,
    this.statusText = 'Connecting to workspace...',
  });

  final String statusText;

  @override
  State<AnimatedSplashView> createState() => _AnimatedSplashViewState();
}

class _AnimatedSplashViewState extends State<AnimatedSplashView>
    with TickerProviderStateMixin {
  late final AnimationController _entranceCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  );
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  late final Animation<double> _logoFade = CurvedAnimation(
    parent: _entranceCtrl,
    curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
  );
  late final Animation<double> _logoScale = Tween<double>(
    begin: 0.82,
    end: 1.0,
  ).animate(
    CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
    ),
  );
  late final Animation<double> _titleFade = CurvedAnimation(
    parent: _entranceCtrl,
    curve: const Interval(0.28, 0.80, curve: Curves.easeOut),
  );
  late final Animation<Offset> _titleSlide = Tween<Offset>(
    begin: const Offset(0, 12),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.28, 0.82, curve: Curves.easeOutCubic),
    ),
  );
  late final Animation<double> _statusFade = CurvedAnimation(
    parent: _entranceCtrl,
    curve: const Interval(0.48, 1.0, curve: Curves.easeOut),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entranceCtrl.value = 1.0;
    } else {
      _entranceCtrl.forward();
      _pulseCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: AmbientBackdrop(
        animate: true,
        intense: true,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Logo with gentle breathing ambient halo
                AnimatedBuilder(
                  animation: Listenable.merge([_entranceCtrl, _pulseCtrl]),
                  builder: (context, child) {
                    final glowScale = 1.0 + _pulseCtrl.value * 0.14;
                    final glowAlpha =
                        (isDark ? 0.34 : 0.22) + _pulseCtrl.value * 0.10;
                    return Opacity(
                      opacity: _logoFade.value.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: _logoScale.value,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Transform.scale(
                              scale: glowScale,
                              child: Container(
                                width: 112,
                                height: 112,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      theme.colorScheme.primary
                                          .withValues(alpha: glowAlpha),
                                      const Color(0xFF06B6D4)
                                          .withValues(alpha: glowAlpha * 0.45),
                                      Colors.transparent,
                                    ],
                                    stops: const [0.15, 0.62, 1.0],
                                  ),
                                ),
                              ),
                            ),
                            child!,
                          ],
                        ),
                      ),
                    );
                  },
                  child: const BrandLogo(size: 80, borderRadius: 22),
                ),
                const SizedBox(height: 18),
                // Brand title
                AnimatedBuilder(
                  animation: _entranceCtrl,
                  builder: (context, child) => Opacity(
                    opacity: _titleFade.value.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: _titleSlide.value,
                      child: child,
                    ),
                  ),
                  child: Text(
                    'ShipSprint',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                // Minimal progress bar + subtle status copy
                FadeTransition(
                  opacity: _statusFade,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 148,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            backgroundColor: theme.colorScheme.primary
                                .withValues(alpha: isDark ? 0.22 : 0.12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.statusText,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
