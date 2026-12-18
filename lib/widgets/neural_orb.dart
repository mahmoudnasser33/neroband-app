import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../state/app_controller.dart';

/// Glassmorphic layered-ribbon AI voice orb styled to match the NeroBand app icon:
/// dark translucent core, overlapping glowing cyan/violet/blue silk rings,
/// expanding sonar ripples when active, and a crisp 5-bar symmetrical white waveform.
class NeuralOrb extends StatefulWidget {
  final NeroVoiceState state;
  final double size;
  final double soundLevel; // normalized 0.0 .. 1.0
  final VoidCallback onTap;

  const NeuralOrb({
    super.key,
    required this.state,
    required this.onTap,
    this.size = 210,
    this.soundLevel = 0.0,
  });

  @override
  State<NeuralOrb> createState() => _NeuralOrbState();
}

class _NeuralOrbState extends State<NeuralOrb> with TickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  late final AnimationController _pulseCtrl;
  late final AnimationController _rippleCtrl;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant NeuralOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      switch (widget.state) {
        case NeroVoiceState.idle:
          _spinCtrl.duration = const Duration(seconds: 12);
          _pulseCtrl.duration = const Duration(milliseconds: 1800);
        case NeroVoiceState.listening:
          _spinCtrl.duration = const Duration(milliseconds: 3600);
          _pulseCtrl.duration = const Duration(milliseconds: 520);
          _rippleCtrl.duration = const Duration(milliseconds: 1400);
        case NeroVoiceState.thinking:
          _spinCtrl.duration = const Duration(milliseconds: 2400);
          _pulseCtrl.duration = const Duration(milliseconds: 700);
          _rippleCtrl.duration = const Duration(milliseconds: 1700);
        case NeroVoiceState.speaking:
          _spinCtrl.duration = const Duration(milliseconds: 4200);
          _pulseCtrl.duration = const Duration(milliseconds: 520);
          _rippleCtrl.duration = const Duration(milliseconds: 1500);
      }
      _spinCtrl.repeat();
      _pulseCtrl.repeat(reverse: true);
      _rippleCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    _pulseCtrl.dispose();
    _rippleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    final isActive = st != NeroVoiceState.idle;
    final sz = widget.size;
    final compact = sz < 72;
    final level = widget.soundLevel.clamp(0.0, 1.0);

    final Color glowPrimary;
    final Color glowSecondary;
    switch (st) {
      case NeroVoiceState.listening:
        glowPrimary = const Color(0xFF00F5D4);
        glowSecondary = const Color(0xFF38BDF8);
      case NeroVoiceState.thinking:
        glowPrimary = const Color(0xFFA855F7);
        glowSecondary = const Color(0xFF38BDF8);
      case NeroVoiceState.speaking:
      case NeroVoiceState.idle:
        glowPrimary = const Color(0xFF38BDF8);
        glowSecondary = const Color(0xFFA855F7);
    }

    // Symmetrical 5-bar waveform matching the exact NeroBand app icon
    final baseFractions = const [0.14, 0.27, 0.42, 0.27, 0.14];
    final barWidth = compact ? 2.8 : (sz * 0.048).clamp(6.0, 11.0);
    final barGap = compact ? 1.4 : (sz * 0.025).clamp(3.0, 5.5);

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_spinCtrl, _pulseCtrl, _rippleCtrl]),
        builder: (context, _) {
          final pulse = Curves.easeInOutSine.transform(_pulseCtrl.value);
          final angle = _spinCtrl.value * 2 * math.pi;
          final ripple = _rippleCtrl.value;
          final audioBoost = st == NeroVoiceState.listening ? level * 0.09 : 0.0;
          final scale = isActive
              ? (0.98 + pulse * 0.045 + audioBoost)
              : (0.99 + pulse * 0.02);
          final outerPad = compact ? 8.0 : 50.0;

          return SizedBox(
            width: sz + outerPad,
            height: sz + outerPad,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Smooth expanding sonar rings when listening/speaking
                if (isActive && !compact) ...[
                  for (final offset in const [0.0, 0.33, 0.66])
                    _buildRipple(sz, (ripple + offset) % 1.0, glowPrimary),
                ],

                // Soft ambient neon halo behind the glass orb
                Container(
                  width: sz * (0.96 + pulse * 0.06 + audioBoost),
                  height: sz * (0.96 + pulse * 0.06 + audioBoost),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: glowPrimary.withValues(
                          alpha: isActive ? 0.45 : 0.24,
                        ),
                        blurRadius: compact ? 12 : (isActive ? 48 : 34),
                        spreadRadius: compact ? 1 : (isActive ? 6 : 2),
                      ),
                      BoxShadow(
                        color: glowSecondary.withValues(
                          alpha: isActive ? 0.38 : 0.22,
                        ),
                        blurRadius: compact ? 12 : (isActive ? 50 : 34),
                      ),
                    ],
                  ),
                ),

                // Layered translucent glassmorphic petal ribbons (app icon style!)
                Transform.scale(
                  scale: scale,
                  child: CustomPaint(
                    size: Size(sz, sz),
                    painter: _GlassOrbPainter(
                      angle: angle,
                      pulse: pulse,
                      state: st,
                    ),
                  ),
                ),

                // Crisp 5-bar symmetrical white rounded waveform (exact app icon look)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final baseH = sz * baseFractions[i];
                      final wave =
                          math.sin(angle * 3.5 + i * 1.15).abs();
                      final double h;
                      if (st == NeroVoiceState.listening) {
                        h = baseH * (0.58 + 0.38 * wave + 0.48 * level);
                      } else if (st == NeroVoiceState.speaking) {
                        h = baseH * (0.55 + 0.58 * wave);
                      } else if (st == NeroVoiceState.thinking) {
                        h = baseH * (0.65 + 0.25 * wave);
                      } else {
                        h = baseH * (0.92 + 0.08 * pulse);
                      }
                      return Container(
                        margin: EdgeInsets.symmetric(horizontal: barGap),
                        width: barWidth,
                        height: h.clamp(compact ? 4.5 : 14.0, sz * 0.48),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(barWidth),
                          boxShadow: [
                            BoxShadow(
                              color: glowPrimary.withValues(alpha: 0.55),
                              blurRadius: compact ? 3 : 8,
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRipple(double sz, double t, Color color) {
    final size = sz * (0.95 + t * 0.40);
    final opacity = (1.0 - t) * 0.45;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: opacity),
          width: 2.0 * (1.0 - t * 0.5),
        ),
      ),
    );
  }
}

class _GlassOrbPainter extends CustomPainter {
  final double angle;
  final double pulse;
  final NeroVoiceState state;

  _GlassOrbPainter({
    required this.angle,
    required this.pulse,
    required this.state,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final coreR = radius * 0.86;
    final coreRect = Rect.fromCircle(center: center, radius: coreR);

    // 1. Deep dark-navy translucent glass sphere core
    final corePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.22, -0.28),
        radius: 1.0,
        colors: state == NeroVoiceState.listening
            ? const [
                Color(0xFF153E5C),
                Color(0xFF0C2446),
                Color(0xFF07132A),
              ]
            : const [
                Color(0xFF1A3566),
                Color(0xFF0E2044),
                Color(0xFF071126),
              ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(coreRect);
    canvas.drawCircle(center, coreR, corePaint);

    // 2. Overlapping silky glassmorphic oval petals (matching the app icon!)
    final Color c1 = state == NeroVoiceState.listening
        ? const Color(0xFF2DD4BF)
        : const Color(0xFF38BDF8);
    final Color c2 = state == NeroVoiceState.thinking
        ? const Color(0xFFE879F9)
        : const Color(0xFFA855F7);
    final Color c3 = const Color(0xFF60A5FA);

    _drawGlassPetal(canvas, center, radius, angle, c1, c2, 1.00, 0.80);
    _drawGlassPetal(canvas, center, radius, -angle * 0.85 + 1.05, c2, c1, 0.98, 0.78);
    _drawGlassPetal(canvas, center, radius, angle * 0.65 + 2.1, c3, c2, 0.96, 0.82);

    // 3. Soft glossy specular highlight at top-left
    final specRect = Rect.fromCenter(
      center: Offset(center.dx - coreR * 0.28, center.dy - coreR * 0.34),
      width: coreR * 0.95,
      height: coreR * 0.45,
    );
    final specPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.28),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(specRect);
    canvas.save();
    canvas.clipPath(Path()..addOval(coreRect));
    canvas.drawOval(specRect, specPaint);
    canvas.restore();
  }

  void _drawGlassPetal(
    Canvas canvas,
    Offset center,
    double radius,
    double rot,
    Color startColor,
    Color endColor,
    double rx,
    double ry,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rot);
    final oval = Rect.fromCenter(
      center: Offset.zero,
      width: radius * 1.92 * rx,
      height: radius * 1.92 * ry,
    );

    // Soft translucent glass fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          startColor.withValues(alpha: 0.16),
          endColor.withValues(alpha: 0.08),
          startColor.withValues(alpha: 0.14),
        ],
      ).createShader(oval);
    canvas.drawOval(oval, fillPaint);

    // Glowing outer silk rim
    final glowStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (radius * 0.065).clamp(1.6, 5.5)
      ..shader = SweepGradient(
        colors: [
          startColor.withValues(alpha: 0.85),
          endColor.withValues(alpha: 0.45),
          Colors.white.withValues(alpha: 0.72),
          endColor.withValues(alpha: 0.75),
          startColor.withValues(alpha: 0.85),
        ],
      ).createShader(oval)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, (radius * 0.04).clamp(1.0, 3.5));
    canvas.drawOval(oval, glowStroke);

    // Crisp inner glass edge highlight
    final crispStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (radius * 0.022).clamp(0.9, 2.0)
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.72),
          startColor.withValues(alpha: 0.45),
          endColor.withValues(alpha: 0.55),
        ],
      ).createShader(oval);
    canvas.drawOval(oval, crispStroke);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassOrbPainter old) =>
      old.angle != angle || old.pulse != pulse || old.state != state;
}
