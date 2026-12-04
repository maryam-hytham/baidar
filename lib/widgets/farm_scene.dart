import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'anim.dart';

/// A small drawn farm that follows the time of day and the weather: sky colour, sun or moon,
/// drifting clouds, rain, hills and a row of crops moving in the wind.
class FarmScene extends StatefulWidget {
  const FarmScene({super.key, this.rain = false, this.cloudy = false, this.hour});
  final bool rain, cloudy;

  /// Hour of the day (0–23); null = now.
  final int? hour;

  /// Fixed hour for previews and tests.
  static int? debugHour;
  @override
  State<FarmScene> createState() => _FarmSceneState();
}

class _FarmSceneState extends State<FarmScene> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _ScenePainter(
        _c,
        hour: widget.hour ?? FarmScene.debugHour ?? DateTime.now().hour,
        rain: widget.rain,
        cloudy: widget.cloudy || widget.rain,
        rtl: Directionality.of(context) == TextDirection.rtl,
      ),
      child: const SizedBox.expand(),
    ),
  );
}

enum _Phase { morning, day, evening, night }

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.anim, {required this.hour, required this.rain, required this.cloudy, required this.rtl})
    : super(repaint: anim);
  final Animation<double> anim;
  final int hour;
  final bool rain, cloudy, rtl;

  _Phase get phase => hour >= 5 && hour < 10
      ? _Phase.morning
      : hour >= 10 && hour < 16
      ? _Phase.day
      : hour >= 16 && hour < 19
      ? _Phase.evening
      : _Phase.night;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value; // 0 → 1, repeating
    final w = size.width, h = size.height;
    final p = phase;

    // ---- Sky ----
    final sky = switch (p) {
      _Phase.morning => [const Color(0xFFF6D9A8), const Color(0xFFBFDCE0)],
      _Phase.day => [const Color(0xFF8EC3D6), const Color(0xFFDDEFE9)],
      _Phase.evening => [const Color(0xFFE59A5F), const Color(0xFFF3C98B)],
      _Phase.night => [const Color(0xFF1F2E45), const Color(0xFF3D4E63)],
    };
    final skyColors = rain
        ? [Color.lerp(sky[0], const Color(0xFF7D8A93), 0.55)!, Color.lerp(sky[1], const Color(0xFFA9B3B5), 0.55)!]
        : sky;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyColors,
        ).createShader(Offset.zero & size),
    );

    // ---- Stars ----
    if (p == _Phase.night && !rain) {
      final r = math.Random(7);
      for (var i = 0; i < 26; i++) {
        final x = r.nextDouble() * w, y = r.nextDouble() * h * 0.55;
        final tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(2 * math.pi * (t * 3 + i * 0.37)));
        canvas.drawCircle(
          Offset(x, y),
          0.6 + r.nextDouble() * 0.9,
          Paint()..color = Colors.white.withValues(alpha: tw * 0.85),
        );
      }
    }

    // ---- Sun or moon (on the end side, away from the greeting text) ----
    final sunEnd = switch (p) {
      _Phase.morning => 0.50,
      _Phase.day => 0.58,
      _Phase.evening => 0.64,
      _Phase.night => 0.56,
    };
    final sunX = w * (rtl ? 1 - sunEnd : sunEnd);
    final sunY = switch (p) {
      _Phase.morning => h * 0.42,
      _Phase.day => h * 0.26,
      _Phase.evening => h * 0.52,
      _Phase.night => h * 0.28,
    };
    final glow = 0.5 + 0.5 * math.sin(2 * math.pi * t * 2);
    if (p == _Phase.night) {
      final c = Offset(sunX, sunY);
      canvas.drawCircle(c, 22 + glow * 3, Paint()..color = Colors.white.withValues(alpha: 0.08));
      canvas.drawCircle(c, 13, Paint()..color = const Color(0xFFF4EBC8));
      canvas.drawCircle(c.translate(rtl ? -5 : 5, -3), 11, Paint()..color = skyColors[0]);
    } else {
      final c = Offset(sunX, sunY);
      final core = p == _Phase.evening ? const Color(0xFFFFC46B) : const Color(0xFFFFE08A);
      canvas.drawCircle(c, 30 + glow * 5, Paint()..color = core.withValues(alpha: rain ? 0.08 : 0.18));
      canvas.drawCircle(c, 21 + glow * 2, Paint()..color = core.withValues(alpha: rain ? 0.12 : 0.28));
      canvas.drawCircle(c, 15, Paint()..color = core.withValues(alpha: rain ? 0.5 : 1));
    }

    // ---- Clouds drifting ----
    final cloudPaint = Paint()
      ..color = (rain ? const Color(0xFFE3E6E6) : Colors.white).withValues(alpha: p == _Phase.night ? 0.22 : 0.85);
    final clouds = cloudy
        ? const [(0.05, 0.22, 1.0), (0.45, 0.12, 0.8), (0.8, 0.30, 1.1)]
        : const [(0.2, 0.2, 0.75), (0.7, 0.14, 0.6)];
    for (final (x0, y0, s) in clouds) {
      final x = ((x0 + t * (0.6 / s)) % 1.3 - 0.15) * w;
      _cloud(canvas, Offset(x, h * y0), 16 * s, cloudPaint);
    }

    // ---- Hills ----
    void hill(double base, double amp, double phaseShift, Color color) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w; x += 6) {
        path.lineTo(x, h * base - amp * math.sin(x / w * math.pi * 1.6 + phaseShift));
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    final dim = p == _Phase.night ? 0.45 : (rain ? 0.2 : 0.0);
    Color shade(Color c) => Color.lerp(c, const Color(0xFF1B2430), dim)!;
    hill(0.66, 10, 0.4, shade(const Color(0xFFB7C48F)));
    hill(0.76, 8, 2.2, shade(C.oliveSoft));
    hill(0.88, 5, 1.0, shade(const Color(0xFF6B7F45)));

    // ---- A row of crops moving in the wind ----
    final stem = Paint()
      ..color = shade(const Color(0xFF55692F))
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final head = Paint()..color = shade(C.sand);
    const n = 34;
    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) / n * w;
      final ground = h * 0.88 - 5 * math.sin(x / w * math.pi * 1.6 + 1.0) + 4;
      final tall = 14.0 + (i * 7 % 5) * 2;
      final sway = math.sin(2 * math.pi * (t * 4) + i * 0.45) * 3.2;
      final top = Offset(x + sway, ground - tall);
      canvas.drawLine(Offset(x, ground), top, stem);
      canvas.drawOval(Rect.fromCenter(center: top, width: 3.6, height: 8), head);
    }

    // ---- Rain ----
    if (rain) {
      final drop = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      final r = math.Random(3);
      for (var i = 0; i < 46; i++) {
        final x0 = r.nextDouble() * w, speed = 0.8 + r.nextDouble() * 0.6, off = r.nextDouble();
        final y = ((t * 6 * speed + off) % 1) * (h + 20) - 10;
        final x = x0 - y * 0.12;
        canvas.drawLine(Offset(x, y), Offset(x - 2, y + 8), drop);
      }
    }
  }

  void _cloud(Canvas canvas, Offset c, double r, Paint paint) {
    canvas.drawCircle(c, r, paint);
    canvas.drawCircle(c.translate(r * 0.9, r * 0.25), r * 0.8, paint);
    canvas.drawCircle(c.translate(-r * 0.9, r * 0.3), r * 0.7, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(c.dx - r * 1.5, c.dy, c.dx + r * 1.6, c.dy + r * 0.95), Radius.circular(r)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.hour != hour || old.rain != rain || old.cloudy != cloudy || old.rtl != rtl;
}
