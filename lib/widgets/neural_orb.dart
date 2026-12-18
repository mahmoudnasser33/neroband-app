import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../state/app_controller.dart';

/// Glowing, animated cyan/blue/purple AI orb with central waveform bars,
/// inspired by the NeroBand design mockup.
class NeuralOrb extends StatefulWidget {
  final NeroVoiceState state;
  final double size;
  final VoidCallback onTap;

  const NeuralOrb({
    super.key,
    required this.state,
    required this.onTap,
    this.size = 210,
  });

  @override
  State<NeuralOrb> createState() => _NeuralOrbState();
}

class _NeuralOrbState extends State<NeuralOrb> with TickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  late final AnimationController _pulseCtrl;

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
  }

  @override
  void didUpdateWidget(covariant NeuralOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      final isActive = widget.state != NeroVoiceState.idle;
      _spinCtrl.duration = Duration(seconds: isActive ? 3 : 9);
      if (_spinCtrl.isAnimating) _spinCtrl.repeat();
      _pulseCtrl.duration = Duration(milliseconds: isActive ? 520 : 1400);
      if (_pulseCtrl.isAnimating) _pulseCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isActive = widget.state != NeroVoiceState.idle;
    final sz = widget.size;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_spinCtrl, _pulseCtrl]),
        builder: (context, _) {
          final pulse = _pulseCtrl.value;
          final angle = _spinCtrl.value * 2 * math.pi;
          final scale = isActive ? (0.96 + pulse * 0.08) : (0.98 + pulse * 0.03);

          return SizedBox(
            width: sz + 36,
            height: sz + 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Ambient outer glow
                Container(
                  width: sz * (1.04 + pulse * 0.08),
                  height: sz * (1.04 + pulse * 0.08),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00D4FF).withValues(alpha: isActive ? 0.45 : 0.25),
                        blurRadius: isActive ? 48 : 34,
                        spreadRadius: isActive ? 10 : 4,
                      ),
                      BoxShadow(
                        color: const Color(0xFF7C3AED).withValues(alpha: isActive ? 0.42 : 0.24),
                        blurRadius: isActive ? 52 : 36,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),

                // Rotating core sphere + swirling ribbons
                Transform.scale(
                  scale: scale,
                  child: CustomPaint(
                    size: Size(sz, sz),
                    painter: _OrbPainter(angle: angle, pulse: pulse),
                  ),
                ),

                // Central white waveform bars
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: List.generate(7, (i) {
                      const baseHeights = [14.0, 26.0, 42.0, 28.0, 48.0, 24.0, 14.0];
                      final phase = math.sin(angle * 3 + i * 0.9).abs();
                      final h = isActive
                          ? (12.0 + baseHeights[i] * (0.45 + 0.65 * phase))
                          : (baseHeights[i] * (0.85 + 0.15 * phase));
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2.8),
                        width: 4.8,
                        height: h,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF00D4FF).withValues(alpha: 0.7),
                              blurRadius: 8,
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
}

class _OrbPainter extends CustomPainter {
  final double angle;
  final double pulse;

  _OrbPainter({required this.angle, required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Clip into orb sphere
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));

    // Base rich gradient sphere
    final basePaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.25, -0.3),
        radius: 1.05,
        colors: [
          Color(0xFF38BDF8),
          Color(0xFF2563EB),
          Color(0xFF4F46E5),
          Color(0xFF1E1B4B),
        ],
        stops: [0.0, 0.42, 0.76, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius, basePaint);

    // Swirling translucent plasma ribbons
    _drawSwirl(
      canvas,
      center,
      radius,
      angle,
      const [Color(0x0000F0FF), Color(0xCC00F0FF), Color(0x0000F0FF)],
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
    _drawSwirl(
      canvas,
      center,
      radius,
      -angle * 0.8 + 0.4,
      const [Color(0x0022D3EE), Color(0xB322D3EE), Color(0x0022D3EE)],
      1.02,
      0.72,
    );

    // Soft bright inner rim glow
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: const [
          Color(0xAA67E8F9),
          Color(0x443B82F6),
          Color(0xAAC084FC),
          Color(0xAA67E8F9),
        ],
      ).createShader(rect)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(center, radius - 3, rimPaint);

    // Subtle specular glass highlight at top-left
    final specRect = Rect.fromCenter(
      center: Offset(center.dx - radius * 0.25, center.dy - radius * 0.32),
      width: radius * 0.9,
      height: radius * 0.48,
    );
    final specPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.32),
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
      oldDelegate.angle != angle || oldDelegate.pulse != pulse;
}
