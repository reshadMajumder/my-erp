import 'dart:math' as math;

import 'package:flutter/material.dart';

enum AiOrbState { idle, listening, thinking, speaking }

/// Animated living AI orb with smooth breathing glow, reactive energy rings,
/// natural periodic blinking, and expressive moving eyes.
class AiLiveOrb extends StatefulWidget {
  const AiLiveOrb({
    super.key,
    this.size = 180,
    this.state = AiOrbState.idle,
    this.voiceLevel = 0.0,
    this.onTap,
    this.showOuterGlow = true,
  });

  final double size;
  final AiOrbState state;
  final double voiceLevel;
  final VoidCallback? onTap;
  final bool showOuterGlow;

  @override
  State<AiLiveOrb> createState() => _AiLiveOrbState();
}

class _AiLiveOrbState extends State<AiLiveOrb> with TickerProviderStateMixin {
  late final AnimationController _breathCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat(reverse: true);

  late final AnimationController _gazeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6800),
  )..repeat();

  late final AnimationController _blinkCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  )..repeat();

  late final Listenable _combined = Listenable.merge([
    _breathCtrl,
    _gazeCtrl,
    _blinkCtrl,
  ]);

  @override
  void dispose() {
    _breathCtrl.dispose();
    _gazeCtrl.dispose();
    _blinkCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final orb = RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _combined,
          builder: (context, _) {
            return CustomPaint(
              painter: _LiveOrbPainter(
                state: widget.state,
                breath: _breathCtrl.value,
                gazeT: _gazeCtrl.value,
                blinkT: _blinkCtrl.value,
                voiceLevel: widget.voiceLevel.clamp(0.0, 1.0),
                showOuterGlow: widget.showOuterGlow,
              ),
            );
          },
        ),
      ),
    );

    if (widget.onTap == null) return orb;

    return Semantics(
      button: true,
      label: switch (widget.state) {
        AiOrbState.listening => 'Stop listening',
        AiOrbState.thinking => 'AI is thinking',
        AiOrbState.speaking => 'Interrupt AI and speak',
        AiOrbState.idle => 'Tap orb to speak',
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: orb,
      ),
    );
  }
}

class _LiveOrbPainter extends CustomPainter {
  _LiveOrbPainter({
    required this.state,
    required this.breath,
    required this.gazeT,
    required this.blinkT,
    required this.voiceLevel,
    required this.showOuterGlow,
  });

  final AiOrbState state;
  final double breath;
  final double gazeT;
  final double blinkT;
  final double voiceLevel;
  final bool showOuterGlow;

  double _smoothstep(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
  }

  Offset _computeGazeOffset() {
    // Interpolated eye direction in normalized [-1..1] space.
    const idleWaypoints = [
      Offset(0.0, 0.0),
      Offset(0.55, -0.10),
      Offset(0.30, 0.18),
      Offset(-0.48, -0.14),
      Offset(-0.18, 0.12),
      Offset(0.0, 0.0),
    ];

    switch (state) {
      case AiOrbState.idle:
        final scaled = gazeT * (idleWaypoints.length - 1);
        final i = scaled.floor().clamp(0, idleWaypoints.length - 2);
        final local = _smoothstep(scaled - i);
        return Offset.lerp(idleWaypoints[i], idleWaypoints[i + 1], local)!;
      case AiOrbState.listening:
        final swayX = math.sin(gazeT * math.pi * 2) * 0.14;
        final swayY = math.cos(gazeT * math.pi * 4) * 0.06;
        return Offset(swayX, swayY);
      case AiOrbState.thinking:
        final scanX = math.sin(gazeT * math.pi * 4) * 0.58;
        final scanY = -0.36 + math.cos(gazeT * math.pi * 2) * 0.12;
        return Offset(scanX, scanY);
      case AiOrbState.speaking:
        final bounceX = math.sin(gazeT * math.pi * 2) * 0.22;
        final bounceY = math.sin(gazeT * math.pi * 6).abs() * -0.10;
        return Offset(bounceX, bounceY);
    }
  }

  double _computeBlinkScale() {
    // Natural quick blink once per ~4.2s cycle (~160ms total close/open).
    const start = 0.90;
    const mid = 0.922;
    const end = 0.945;
    if (blinkT < start || blinkT > end) return 1.0;
    if (blinkT <= mid) {
      final p = (blinkT - start) / (mid - start);
      return 1.0 - _smoothstep(p) * 0.92;
    }
    final p = (blinkT - mid) / (end - mid);
    return 0.08 + _smoothstep(p) * 0.92;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final minDim = math.min(size.width, size.height);
    final sphereScale = switch (state) {
      AiOrbState.listening => 0.97 + breath * 0.03 + voiceLevel * 0.065,
      AiOrbState.speaking =>
        0.98 + math.sin(gazeT * math.pi * 8).abs() * 0.045,
      AiOrbState.thinking => 0.96 + breath * 0.025,
      AiOrbState.idle => 0.96 + breath * 0.035,
    };

    final baseRadius = showOuterGlow ? minDim * 0.34 : minDim * 0.49;
    final radius = baseRadius * sphereScale;

    final accentColor = switch (state) {
      AiOrbState.listening => const Color(0xFF22D3EE),
      AiOrbState.thinking => const Color(0xFFA78BFA),
      AiOrbState.speaking => const Color(0xFF38BDF8),
      AiOrbState.idle => const Color(0xFF6366F1),
    };

    // 1. Soft multi-layer ambient glow & reactive rings
    if (showOuterGlow) {
      final haloRadius = radius *
          (1.42 +
              breath * 0.10 +
              (state == AiOrbState.listening ? voiceLevel * 0.25 : 0.0));
      final haloPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            accentColor.withValues(alpha: 0.42),
            const Color(0xFF7C3AED).withValues(alpha: 0.20),
            Colors.transparent,
          ],
          stops: const [0.35, 0.72, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: haloRadius));
      canvas.drawCircle(center, haloRadius, haloPaint);

      if (state == AiOrbState.listening || state == AiOrbState.speaking) {
        final wavePhase = (gazeT * 2.5) % 1.0;
        final ringRadius =
            radius * (1.06 + wavePhase * (0.34 + voiceLevel * 0.22));
        final ringPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, minDim * 0.012)
          ..color =
              accentColor.withValues(alpha: (1.0 - wavePhase) * 0.55);
        canvas.drawCircle(center, ringRadius, ringPaint);
      }

      if (state == AiOrbState.thinking) {
        final arcPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(2.0, minDim * 0.016)
          ..color = const Color(0xFFC4B5FD).withValues(alpha: 0.75);
        final arcRect =
            Rect.fromCircle(center: center, radius: radius * 1.15);
        final startAngle = gazeT * math.pi * 6;
        canvas.drawArc(arcRect, startAngle, math.pi * 0.58, false, arcPaint);
        canvas.drawArc(
          arcRect,
          startAngle + math.pi,
          math.pi * 0.36,
          false,
          arcPaint..color = const Color(0xFF22D3EE).withValues(alpha: 0.55),
        );
      }
    }

    // 2. Main 3D glowing orb body
    final coreShift = _computeGazeOffset() * (radius * 0.14);
    final bodyGrad = RadialGradient(
      center: Alignment(
        -0.30 + (coreShift.dx / radius) * 0.4,
        -0.32 + (coreShift.dy / radius) * 0.4,
      ),
      radius: 1.05,
      colors: switch (state) {
        AiOrbState.listening => const [
            Color(0xFF67E8F9),
            Color(0xFF3B82F6),
            Color(0xFF312E81),
          ],
        AiOrbState.speaking => const [
            Color(0xFF7DD3FC),
            Color(0xFF6366F1),
            Color(0xFF3B0764),
          ],
        AiOrbState.thinking => const [
            Color(0xFFC4B5FD),
            Color(0xFF6D28D9),
            Color(0xFF1E1B4B),
          ],
        AiOrbState.idle => const [
            Color(0xFF818CF8),
            Color(0xFF4F46E5),
            Color(0xFF1E1B4B),
          ],
      },
      stops: const [0.0, 0.54, 1.0],
    );

    final bodyRect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = bodyGrad.createShader(bodyRect),
    );

    // Subtle specular sheen & rim light
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, radius * 0.03)
      ..color = Colors.white.withValues(alpha: showOuterGlow ? 0.24 : 0.45);
    canvas.drawCircle(center, radius - rimPaint.strokeWidth / 2, rimPaint);

    final highlightCenter =
        center + Offset(-radius * 0.28, -radius * 0.32);
    final highlightRadius = radius * 0.46;
    canvas.drawCircle(
      highlightCenter,
      highlightRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(center: highlightCenter, radius: highlightRadius),
        ),
    );

    // 3. Expressive moving & blinking eyes
    final gaze = _computeGazeOffset();
    final blink = _computeBlinkScale();
    final maxEyeOffsetX = radius * 0.20;
    final maxEyeOffsetY = radius * 0.17;
    final eyeCenter = center +
        Offset(
          gaze.dx * maxEyeOffsetX,
          gaze.dy * maxEyeOffsetY,
        );

    final eyeSpacing = radius * 0.31;
    final eyeW = radius * (state == AiOrbState.listening ? 0.215 : 0.195);
    final baseEyeH = radius *
        switch (state) {
          AiOrbState.listening => 0.31,
          AiOrbState.thinking => 0.23,
          AiOrbState.speaking => 0.29,
          AiOrbState.idle => 0.275,
        };
    final eyeH = math.max(radius * 0.035, baseEyeH * blink);

    final eyeCenters = [
      eyeCenter + Offset(-eyeSpacing, 0),
      eyeCenter + Offset(eyeSpacing, 0),
    ];

    final glowPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.38)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.075);
    final eyePaint = Paint()..color = const Color(0xFFF8FAFC);

    for (final ec in eyeCenters) {
      if (state == AiOrbState.speaking && blink > 0.45) {
        // Warm happy crescent-oval eyes when speaking
        final rrect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: ec, width: eyeW, height: eyeH),
          Radius.circular(eyeW * 0.5),
        );
        canvas.drawRRect(rrect, glowPaint);
        canvas.drawRRect(rrect, eyePaint);
        final cheekCut = Offset(ec.dx, ec.dy + eyeH * 0.52);
        canvas.drawOval(
          Rect.fromCenter(
            center: cheekCut,
            width: eyeW * 1.12,
            height: eyeH * 0.58,
          ),
          Paint()..color = const Color(0xFF4F46E5).withValues(alpha: 0.65),
        );
      } else {
        final rrect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: ec, width: eyeW, height: eyeH),
          Radius.circular(math.min(eyeW, eyeH) * 0.55),
        );
        canvas.drawRRect(rrect, glowPaint);
        canvas.drawRRect(rrect, eyePaint);

        // Subtle inner glint when eyes are open on larger orbs
        if (radius >= 24 && blink > 0.5) {
          canvas.drawCircle(
            ec + Offset(-eyeW * 0.16, -eyeH * 0.18),
            eyeW * 0.16,
            Paint()..color = const Color(0xFFE0F2FE).withValues(alpha: 0.9),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LiveOrbPainter oldDelegate) {
    return oldDelegate.state != state ||
        oldDelegate.breath != breath ||
        oldDelegate.gazeT != gazeT ||
        oldDelegate.blinkT != blinkT ||
        oldDelegate.voiceLevel != voiceLevel ||
        oldDelegate.showOuterGlow != showOuterGlow;
  }
}
