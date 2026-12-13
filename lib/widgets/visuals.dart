import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/reference.dart';
import '../models/models.dart';
import '../theme.dart';
import 'common.dart';

/// Pictures of the readings for the Dashboard: a moisture gauge, a pH scale and nutrient bars.

/// Half-circle gauge for soil moisture. The zones follow the app's rules: under 20 % too dry, 40–60 % just right.
class MoistureGauge extends StatelessWidget {
  const MoistureGauge({super.key, required this.value});
  final double value;

  static const _zones = [
    (0.0, 20.0, Color(0xFFD9534F)),
    (20.0, 40.0, Color(0xFFF0A030)),
    (40.0, 60.0, Color(0xFF4FA23A)),
    (60.0, 100.0, Color(0xFF3C8DBC)),
  ];

  (String, Color) get _word => value < 20
      ? ('gauge_dry', _zones[0].$3)
      : value < 40
      ? ('gauge_low', _zones[1].$3)
      : value <= 60
      ? ('gauge_ok', _zones[2].$3)
      : ('gauge_wet', _zones[3].$3);

  @override
  Widget build(BuildContext context) {
    final (key, color) = _word;
    // The arc on top, the number inside it, the word under it: nothing overlaps on any width.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 128,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned.fill(child: CustomPaint(painter: _GaugePainter(value, _zones))),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('${value.round()}%', style: headStyle(context.isAr, size: 34, color: C.text)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
          child: Text(
            context.tr(key),
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
        ),
      ],
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.value, this.zones);
  final double value;
  final List<(double, double, Color)> zones;

  @override
  void paint(Canvas canvas, Size s) {
    final r = math.min(s.width / 2 - 14, s.height - 14);
    final center = Offset(s.width / 2, s.height - 4);
    final rect = Rect.fromCircle(center: center, radius: r);
    for (final (a, b, c) in zones) {
      canvas.drawArc(
        rect,
        math.pi + a / 100 * math.pi + 0.01,
        (b - a) / 100 * math.pi - 0.02,
        false,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round,
      );
    }
    final ang = math.pi + value.clamp(0, 100) / 100 * math.pi;
    final p = center + Offset(math.cos(ang), math.sin(ang)) * r;
    canvas.drawCircle(p, 10, Paint()..color = Colors.white);
    canvas.drawCircle(
      p,
      10,
      Paint()
        ..color = C.text
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.value != value;
}

/// pH from 4 to 10 on a colour scale with a marker, and a word: acidic, balanced or alkaline.
class PhBar extends StatelessWidget {
  const PhBar({super.key, required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    final key = value < 6.5 ? 'ph_acid' : (value <= 7.5 ? 'ph_neutral' : 'ph_alk');
    final color = value < 6.5
        ? const Color(0xFFD9534F)
        : (value <= 7.5 ? const Color(0xFF4FA23A) : const Color(0xFF3C8DBC));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(f1(value), style: headStyle(context.isAr, size: 40, color: C.text)),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(context.tr(key), style: headStyle(context.isAr, size: 22, color: color)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, box) {
              final x = ((value - 4) / 6).clamp(0.0, 1.0) * box.maxWidth;
              return Column(
                children: [
                  SizedBox(
                    height: 30,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          top: 8,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(7),
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFFD9534F),
                                  Color(0xFFF0A030),
                                  Color(0xFFE6D84A),
                                  Color(0xFF4FA23A),
                                  Color(0xFF3C8DBC),
                                  Color(0xFF7A5AB0),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: x - 11,
                          top: 4,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: C.text, width: 3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(context.tr('ph_acid'), style: const TextStyle(color: C.muted, fontSize: 13)),
                      Text(context.tr('ph_neutral'), style: const TextStyle(color: C.muted, fontSize: 13)),
                      Text(context.tr('ph_alk'), style: const TextStyle(color: C.muted, fontSize: 13)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Nitrogen, phosphorus and potassium: a bar each, the normal range shaded, and the word Low / OK / High.
class NutrientBars extends StatelessWidget {
  const NutrientBars({super.key, required this.reading});
  final Reading reading;

  static const _low = Color(0xFFE08A2B), _ok = Color(0xFF4FA23A), _high = Color(0xFF3C8DBC);

  @override
  Widget build(BuildContext context) {
    final rows = refRows(fertSpecs.take(3).toList(), reading);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows) ...[_bar(context, row), if (row != rows.last) const SizedBox(height: 16)],
      ],
    );
  }

  Widget _bar(BuildContext context, RefRow row) {
    final spec = row.spec;
    final (key, tone, color) = switch (row.band) {
      Band.low => ('lvl_low', Tone.warn, _low),
      Band.medium => ('lvl_ok', Tone.good, _ok),
      Band.high => ('lvl_high', Tone.ok, _high),
    };
    final max = spec.hi * 1.8;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(context.tr(spec.labelKey), style: headStyle(context.isAr, size: 20))),
            Text('${f0(row.value)} mg/kg', style: const TextStyle(color: C.muted, fontSize: 14)),
            const SizedBox(width: 8),
            StatusChip(context.tr(key), tone),
          ],
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, box) {
              double at(double v) => (v / max).clamp(0.0, 1.0) * box.maxWidth;
              return SizedBox(
                height: 22,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      top: 5,
                      left: 0,
                      right: 0,
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE4E4E4),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 5,
                      left: at(spec.lo),
                      width: at(spec.hi) - at(spec.lo),
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(color: _ok.withAlpha(70), borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                    Positioned(
                      left: at(row.value) - 10,
                      top: 1,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 3)],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
