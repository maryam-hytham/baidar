import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A little plant that grows with the season and reacts to the field:
/// it is taller late in the season, its leaves turn yellow when soil health is low, and they droop when it needs water.
/// It grows in when it first appears and then sways gently.
class GrowingPlant extends StatefulWidget {
  const GrowingPlant({super.key, required this.progress, this.health = 1, this.thirsty = false, this.size = 160});

  /// Season progress, 0 to 1.
  final double progress;

  /// Soil health, 0 (poor) to 1 (good). Changes the leaf colour.
  final double health;

  /// Leaves droop when the field needs water.
  final bool thirsty;
  final double size;

  @override
  State<GrowingPlant> createState() => _GrowingPlantState();
}

class _GrowingPlantState extends State<GrowingPlant> with TickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..forward();
  late final AnimationController _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _grow.dispose();
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.size,
    height: widget.size * 1.1,
    child: AnimatedBuilder(
      animation: Listenable.merge([_grow, _sway]),
      builder: (context, _) => CustomPaint(
        painter: _PlantPainter(
          grow: Curves.easeOutCubic.transform(_grow.value),
          sway: Curves.easeInOut.transform(_sway.value) * 2 - 1,
          progress: widget.progress.clamp(0.0, 1.0),
          health: widget.health.clamp(0.0, 1.0),
          thirsty: widget.thirsty,
        ),
      ),
    ),
  );
}

class _PlantPainter extends CustomPainter {
  _PlantPainter({
    required this.grow,
    required this.sway,
    required this.progress,
    required this.health,
    required this.thirsty,
  });
  final double grow, sway, progress, health;
  final bool thirsty;

  Color get _leafColor {
    const good = Color(0xFF4FA23A), mid = Color(0xFFB7C23A), poor = Color(0xFFA88B3C);
    if (health >= 0.7) return good;
    if (health >= 0.45) return Color.lerp(mid, good, (health - 0.45) / 0.25)!;
    return Color.lerp(poor, mid, (health / 0.45).clamp(0.0, 1.0))!;
  }

  void _leaf(Canvas canvas, Offset base, double len, double angle, Color color) {
    if (len < 1) return;
    final dir = Offset(math.cos(angle), math.sin(angle));
    final n = Offset(-dir.dy, dir.dx);
    final tip = base + dir * len;
    final w = len * 0.34;
    final mid = base + dir * (len * 0.5);
    final path = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(mid.dx + n.dx * w, mid.dy + n.dy * w, tip.dx, tip.dy)
      ..quadraticBezierTo(mid.dx - n.dx * w, mid.dy - n.dy * w, base.dx, base.dy);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawLine(
      base,
      tip,
      Paint()
        ..color = Color.lerp(color, Colors.black, 0.25)!
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final groundY = h * 0.86;
    final cx = w / 2;

    // soil mound
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, groundY + h * 0.04), width: w * 0.82, height: h * 0.17),
      Paint()..color = const Color(0xFF8B5A2B),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, groundY + h * 0.02), width: w * 0.62, height: h * 0.1),
      Paint()..color = const Color(0xFF6B4423),
    );

    // stem: a curve from the soil to the top, swaying a little
    final height = h * 0.7 * (0.18 + 0.82 * progress) * grow;
    final top = Offset(cx + sway * w * 0.04 * grow, groundY - height);
    final ctrl = Offset(cx + sway * w * 0.012, groundY - height * 0.55);
    final start = Offset(cx, groundY);
    Offset pointAt(double t) => start * ((1 - t) * (1 - t)) + ctrl * (2 * (1 - t) * t) + top * (t * t);
    canvas.drawPath(
      Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, top.dx, top.dy),
      Paint()
        ..color = const Color(0xFF3F7F2A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035 + progress * w * 0.015
        ..strokeCap = StrokeCap.round,
    );

    // leaves: more of them as the season goes on
    final leafCount = 1 + (progress * 4.999).floor();
    final color = _leafColor;
    final droop = thirsty ? 0.95 : 0.0;
    for (var i = 0; i < leafCount; i++) {
      final base = pointAt(0.25 + i * 0.13);
      final right = i.isEven;
      final len = w * (0.2 + 0.1 * math.sin(math.pi * (i + 1) / (leafCount + 1))) * (0.65 + 0.35 * progress) * grow;
      final angle = right ? (-0.55 + droop + sway * 0.05) : (math.pi + 0.55 - droop - sway * 0.05);
      _leaf(canvas, base, len, angle, color);
    }
    // a small pair at the top while the plant is young
    if (progress < 0.75) {
      final len = w * 0.1 * grow;
      _leaf(canvas, top, len, -1.1 + droop * 0.6, color);
      _leaf(canvas, top, len, math.pi + 1.1 - droop * 0.6, color);
    } else if (grow > 0.85) {
      // late in the season: a flower
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3;
        canvas.drawCircle(
          top + Offset(math.cos(a), math.sin(a)) * (w * 0.045),
          w * 0.036,
          Paint()..color = const Color(0xFFF7D23E),
        );
      }
      canvas.drawCircle(top, w * 0.032, Paint()..color = const Color(0xFFE08A2B));
    }
  }

  @override
  bool shouldRepaint(_PlantPainter old) => true;
}
