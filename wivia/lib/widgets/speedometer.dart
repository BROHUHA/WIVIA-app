import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/wivia_theme.dart';
import '../widgets/glass_card.dart';

/// High-tech cyber neon Speedometer with Glassmorphic design
/// Features: Gradient sweep, neon glow, and fluid haptic needle
class Speedometer extends StatefulWidget {
  final double speedMBps;
  final double progress;
  final double size;

  const Speedometer({
    super.key,
    required this.speedMBps,
    required this.progress,
    this.size = 200,
  });

  @override
  State<Speedometer> createState() => _SpeedometerState();
}

class _SpeedometerState extends State<Speedometer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _speedAnimation;
  late Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();
    // SHORTER DURATION: 200ms is the sweet spot for network jitter
    // Prevents animation stacking when updates come faster than animation completes
    _controller = AnimationController(
        duration: const Duration(milliseconds: 200), vsync: this);
    _speedAnimation = Tween<double>(begin: 0, end: 0).animate(_controller);
    _progressAnimation = Tween<double>(begin: 0, end: 0).animate(_controller);
  }

  @override
  void didUpdateWidget(Speedometer oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // Check if the data has actually changed
    if (widget.speedMBps != oldWidget.speedMBps ||
        widget.progress != oldWidget.progress) {
      
      // Haptic "tick" only on significant jumps (5+ MB/s) to avoid battery drain
      if ((widget.speedMBps - oldWidget.speedMBps).abs() > 5) {
        HapticFeedback.selectionClick();
      }

      // STOP CURRENT ANIMATION: Prevent "animation stacking"
      _controller.stop();

      // Start from CURRENT VISUAL POSITION, not old widget value
      // This prevents the arc from "jumping backward" mid-animation
      _speedAnimation = Tween<double>(
        begin: _speedAnimation.value,
        end: widget.speedMBps,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.linear));

      _progressAnimation = Tween<double>(
        begin: _progressAnimation.value,
        end: widget.progress,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size(widget.size, widget.size),
                painter: SpeedometerPainter(
                  progress: _progressAnimation.value,
                  speedMBps: _speedAnimation.value,
                  primaryColor: WiviaTheme.primary,
                  accentColor: WiviaTheme.accent,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) =>
                        WiviaTheme.primaryGradient.createShader(bounds),
                    child: Text(
                      _speedAnimation.value.toStringAsFixed(1),
                      style: TextStyle(
                        fontSize: widget.size * 0.22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFamily: 'monospace'
                      ),
                    ),
                  ),
                  Text(
                    'MB/s',
                    style: TextStyle(
                      fontSize: widget.size * 0.08,
                      color: WiviaTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: WiviaTheme.glassTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${(_progressAnimation.value * 100).toInt()}%',
                      style: TextStyle(
                        fontSize: widget.size * 0.08,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class SpeedometerPainter extends CustomPainter {
  final double progress;
  final double speedMBps;
  final Color primaryColor;
  final Color accentColor;

  SpeedometerPainter({
    required this.progress,
    required this.speedMBps,
    required this.primaryColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final strokeWidth = size.width * 0.06;

    // Background Arc (270 degrees)
    final bgPaint = Paint()
      ..color = Colors.white.withOpacity(0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - strokeWidth),
      0.75 * pi,
      1.5 * pi,
      false,
      bgPaint,
    );

    // Progress Arc (Glow)
    final glowPaint = Paint()
      ..shader = SweepGradient(
        colors: [primaryColor.withOpacity(0.5), accentColor.withOpacity(0.5)],
        startAngle: 0.75 * pi,
        endAngle: 2.25 * pi,
        transform: GradientRotation(pi / 2),
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 4
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - strokeWidth),
      0.75 * pi,
      1.5 * pi * progress,
      false,
      glowPaint,
    );

    // Progress Arc (Solid)
    final progressPaint = Paint()
      ..shader = SweepGradient(
        colors: [primaryColor, accentColor],
        startAngle: 0.75 * pi,
        endAngle: 2.25 * pi,
        transform: GradientRotation(pi / 2),
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - strokeWidth),
      0.75 * pi,
      1.5 * pi * progress,
      false,
      progressPaint,
    );

    // Speed Needle
    // CONSTANT max speed for consistent visual reference during transfers
    // 100 MB/s covers most WiFi Direct scenarios while keeping needle responsive
    const double maxSpeed = 100.0;
    final needleAngle = 0.75 * pi + (1.5 * pi * (speedMBps / maxSpeed).clamp(0.0, 1.0));
    final needleLength = radius * 0.75;
    
    final needlePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(colors: [primaryColor, Colors.white])
          .createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final needleEnd = Offset(
      center.dx + needleLength * cos(needleAngle),
      center.dy + needleLength * sin(needleAngle),
    );

    canvas.drawLine(center, needleEnd, needlePaint);
    
    // Needle pivot
    canvas.drawCircle(center, 6, Paint()..color = Colors.white);
    canvas.drawCircle(center, 10, Paint()..color = primaryColor.withOpacity(0.3));
  }

  @override
  bool shouldRepaint(covariant SpeedometerPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.speedMBps != speedMBps;
  }
}
