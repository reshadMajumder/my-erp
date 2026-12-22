import 'package:flutter/material.dart';

/// Soft, modern ambient gradient wash placed behind content.
/// Uses subtle indigo + cyan/violet radial glows that stay clean and legible
/// in both light and dark modes.
class AmbientBackdrop extends StatefulWidget {
  const AmbientBackdrop({
    super.key,
    required this.child,
    this.animate = false,
    this.intense = false,
  });

  final Widget child;
  final bool animate;
  final bool intense;

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 8),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = _ctrl;
    if (ctrl == null) return;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    if (disableAnim && ctrl.isAnimating) {
      ctrl.stop();
    } else if (!disableAnim && !ctrl.isAnimating) {
      ctrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant AmbientBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && _ctrl == null) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 8),
      );
      if (!MediaQuery.disableAnimationsOf(context)) {
        _ctrl!.repeat(reverse: true);
      }
    } else if (!widget.animate && _ctrl != null) {
      _ctrl!.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  Widget _buildGradientLayers(BuildContext context, double t) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alpha1 = isDark
        ? (widget.intense ? 0.24 : 0.16)
        : (widget.intense ? 0.13 : 0.08);
    final alpha2 = isDark
        ? (widget.intense ? 0.18 : 0.12)
        : (widget.intense ? 0.10 : 0.065);

    final indigo = const Color(0xFF4F46E5).withValues(alpha: alpha1);
    final cyan = const Color(0xFF06B6D4).withValues(alpha: alpha2);
    final violet = const Color(0xFF7C3AED).withValues(alpha: alpha2 * 0.85);

    final drift = (t - 0.5) * 0.22;

    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.82 + drift, -0.86 - drift * 0.4),
                  radius: 1.05,
                  colors: [indigo, Colors.transparent],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-0.85 - drift * 0.6, 0.88 + drift * 0.3),
                  radius: 0.95,
                  colors: [cyan, Colors.transparent],
                ),
              ),
            ),
            if (widget.intense)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-0.3 + drift * 0.4, -0.35 + drift * 0.5),
                    radius: 0.85,
                    colors: [violet, Colors.transparent],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: ctrl == null
              ? _buildGradientLayers(context, 0.5)
              : AnimatedBuilder(
                  animation: ctrl,
                  builder: (ctx, _) => _buildGradientLayers(
                    ctx,
                    Curves.easeInOut.transform(ctrl.value),
                  ),
                ),
        ),
        widget.child,
      ],
    );
  }
}

/// GPU-composited staggered entrance using a single AnimationController
/// (zero Timer/Future.delayed leaks, respects reduced-motion preferences).
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 420),
    this.offsetY = 12.0,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final totalMs =
        (widget.delay.inMilliseconds + widget.duration.inMilliseconds)
            .clamp(1, 5000);
    final startFrac = (widget.delay.inMilliseconds / totalMs).clamp(0.0, 0.95);
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: Interval(startFrac, 1.0, curve: Curves.easeOutCubic),
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: Offset(0, widget.offsetY),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.value = 1.0;
    } else {
      _ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      child: widget.child,
      builder: (context, child) {
        if (_ctrl.value >= 1.0) return child!;
        return Opacity(
          opacity: _opacity.value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: _slide.value,
            child: child,
          ),
        );
      },
    );
  }
}

/// Smoothly counts a numeric KPI value using tabular figures.
class AnimatedCurrencyValue extends StatelessWidget {
  const AnimatedCurrencyValue({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.duration = const Duration(milliseconds: 620),
  });

  final double value;
  final String Function(double) formatter;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final mergedStyle = (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    if (disableAnim) {
      return Text(
        formatter(value),
        style: mergedStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) => Text(
        formatter(animated),
        style: mergedStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
