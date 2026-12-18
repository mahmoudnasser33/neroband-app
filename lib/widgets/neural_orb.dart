import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../state/app_controller.dart';

/// Flagship glowing, animated AI voice orb with expanding sonar ripple rings,
/// distinct per-state color shifts, and live microphone sound-level reactivity.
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
      duration: const Duration(seconds: 9),
    )..repeat();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant NeuralOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      switch (widget.state) {
        case NeroVoiceState.idle:
          _spinCtrl.duration = const Duration(seconds: 9);
          _pulseCtrl.duration = const Duration(milliseconds: 1400);
        case NeroVoiceState.listening:
          _spinCtrl.duration = const Duration(milliseconds: 2400);
          _pulseCtrl.duration = const Duration(milliseconds: 380);
          _rippleCtrl.duration = const Duration(milliseconds: 1300);
        case NeroVoiceState.thinking:
          _spinCtrl.duration = const Duration(milliseconds: 1800);
          _pulseCtrl.duration = const Duration(milliseconds: 650);
          _rippleCtrl.duration = const Duration(milliseconds: 1800);
        case NeroVoiceState.speaking:
          _spinCtrl.duration = const Duration(milliseconds: 3200);
          _pulseCtrl.duration = const Duration(milliseconds: 420);
          _rippleCtrl.duration = const Duration(milliseconds: 1400);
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
        glowSecondary = const Color(0xFF00BBF9);
      case NeroVoiceState.thinking:
        glowPrimary = const Color(0xFFA855F7);
        glowSecondary = const Color(0xFFEC4899);
      case NeroVoiceState.speaking:
        glowPrimary = const Color(0xFF00D4FF);
        glowSecondary = const Color(0xFF3B82F6);
      case NeroVoiceState.idle:
        glowPrimary = const Color(0xFF00D4FF);
        glowSecondary = const Color(0xFF7C3AED);
    }

    final barCount = compact ? 5 : 7;
    final baseHeights = compact
        ? const [6.0, 13.0, 18.0, 13.0, 6.0]
        : const [16.0, 30.0, 46.0, 34.0, 52.0, 28.0, 16.0];
    final barWidth = compact ? 2.6 : 5.2;
    final barMargin = compact ? 1.2 : 3.2;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_spinCtrl, _pulseCtrl, _rippleCtrl]),
        builder: (context, _) {
          final pulse = _pulseCtrl.value;
          final angle = _spinCtrl.value * 2 * math.pi;
          final ripple = _rippleCtrl.value;
          final audioBoost = st == NeroVoiceState.listening ? level * 0.12 : 0.0;
          final scale = isActive
              ? (0.97 + pulse * 0.06 + audioBoost)
              : (0.985 + pulse * 0.025);
          final outerPad = compact ? 10.0 : 56.0;

          return SizedBox(
            width: sz + outerPad,
            height: sz + outerPad,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Expanding concentric sonar ripple rings while active
                if (isActive && !compact) ...[
                  for (final offset in const [0.0, 0.33, 0.66])
                    _buildRipple(sz, (ripple + offset) % 1.0, glowPrimary),
                ],

                // Ambient outer glow aura
                Container(
                  width: sz * (1.02 + pulse * 0.08 + audioBoost),
                  height: sz * (1.02 + pulse * 0.08 + audioBoost),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: glowPrimary.withValues(
                          alpha: isActive ? 0.52 : 0.25,
                        ),
                        blurRadius: compact ? 14 : (isActive ? 54 : 34),
                        spreadRadius: compact ? 1 : (isActive ? 10 : 4),
                      ),
                      BoxShadow(
                        color: glowSecondary.withValues(
                          alpha: isActive ? 0.45 : 0.22,
                        ),
                        blurRadius: compact ? 14 : (isActive ? 56 : 36),
                        spreadRadius: compact ? 0 : 2,
                      ),
                    ],
                  ),
                ),

                // Rotating core sphere + swirling ribbons
                Transform.scale(
                  scale: scale,
                  child: CustomPaint(
                    size: Size(sz, sz),
                    painter: _OrbPainter(
                      angle: angle,
                      pulse: pulse,
                      state: st,
                    ),
                  ),
                ),

                // Thinking spinning bright arc around the rim
                if (st == NeroVoiceState.thinking && !compact)
                  Transform.rotate(
                    angle: angle * 2,
                    child: SizedBox(
                      width: sz + 14,
                      height: sz + 14,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2.8,
                        value: 0.28,
                        strokeCap: StrokeCap.round,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                  ),

                // Central reactive white waveform bars
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: List.generate(barCount, (i) {
                      final phase = math.sin(angle * 4 + i * 0.95).abs();
                      final double h;
                      if (st == NeroVoiceState.listening) {
                        h = baseHeights[i] * (0.42 + 0.55 * phase + 0.58 * level);
                      } else if (st == NeroVoiceState.speaking) {
                        h = baseHeights[i] * (0.45 + 0.72 * phase);
                      } else if (st == NeroVoiceState.thinking) {
                        h = baseHeights[i] * (0.35 + 0.28 * phase);
                      } else {
                        h = baseHeights[i] * (0.85 + 0.15 * phase);
                      }
                      return Container(
                        margin: EdgeInsets.symmetric(horizontal: barMargin),
                        width: barWidth,
                        height: h.clamp(compact ? 4.0 : 10.0, sz * 0.44),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [
                            BoxShadow(
                              color: glowPrimary.withValues(alpha: 0.75),
                              blurRadius: compact ? 4 : 9,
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
    final size = sz * (1.0 + t * 0.42);
    final opacity = (1.0 - t) * 0.55;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: opacity),
          width: 2.2 * (1.0 - t * 0.5),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  final double angle;
  final double pulse;
  final NeroVoiceState state;

  _OrbPainter({
    required this.angle,
    required this.pulse,
    required this.state,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));

    final List<Color> sphereColors;
    switch (state) {
      case NeroVoiceState.listening:
        sphereColors = const [
          Color(0xFF5EEAD4),
          Color(0xFF06B6D4),
          Color(0xFF2563EB),
          Color(0xFF0F172A),
        ];
      case NeroVoiceState.thinking:
        sphereColors = const [
          Color(0xFFE879F9),
          Color(0xFF9333EA),
          Color(0xFF4F46E5),
          Color(0xFF1E1B4B),
        ];
      case NeroVoiceState.speaking:
      case NeroVoiceState.idle:
        sphereColors = const [
          Color(0xFF38BDF8),
          Color(0xFF2563EB),
          Color(0xFF4F46E5),
          Color(0xFF1E1B4B),
        ];
    }

    final basePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.3),
        radius: 1.05,
        colors: sphereColors,
        stops: const [0.0, 0.42, 0.76, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius, basePaint);

    _drawSwirl(
      canvas,
      center,
      radius,
      angle,
      state == NeroVoiceState.listening
          ? const [Color(0x002DD4BF), Color(0xDD2DD4BF), Color(0x002DD4BF)]
          : const [Color(0x0000F0FF), Color(0xCC00F0FF), Color(0x0000F0FF)],
      1.18,
      0.66,
    );
    _drawSwirl(
      canvas,
      center,
      radius,
      -angle * 1.2 + 1.1,
      const [Color(0x00C084FC), Color(0xCCC084FC), Color(0x00C084FC)],
      1.14,
      0.62,
    );
    _drawSwirl(
      canvas,
      center,
      radius,
      angle * 0.7 + 2.3,
      const [Color(0x00F472B6), Color(0x99F472B6), Color(0x00F472B6)],
      1.08,
      0.58,
    );

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: state == NeroVoiceState.listening
            ? const [
                Color(0xCC5EEAD4),
                Color(0x5506B6D4),
                Color(0xCC38BDF8),
                Color(0xCC5EEAD4),
              ]
            : const [
                Color(0xAA67E8F9),
                Color(0x443B82F6),
                Color(0xAAC084FC),
                Color(0xAA67E8F9),
              ],
      ).createShader(rect)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(center, radius - 3, rimPaint);

    final specRect = Rect.fromCenter(
      center: Offset(center.dx - radius * 0.25, center.dy - radius * 0.32),
      width: radius * 0.9,
      height: radius * 0.48,
    );
    final specPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.34),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(specRect);
    canvas.drawOval(specRect, specPaint);

    canvas.restore();
  }

  void _drawSwirl(
    Canvas canvas,
    Offset center,
    double radius,
    double rot,
    List<Color> colors,
    double rxFactor,
    double ryFactor,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rot);
    final oval = Rect.fromCenter(
      center: Offset.zero,
      width: radius * 2 * rxFactor,
      height: radius * 2 * ryFactor,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.22
      ..shader = LinearGradient(colors: colors).createShader(oval)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.14);
    canvas.drawOval(oval, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) =>
      oldDelegate.angle != angle ||
      oldDelegate.pulse != pulse ||
      oldDelegate.state != state;
}
