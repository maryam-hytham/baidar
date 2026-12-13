import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// A field's readings over time: one small chart per measure, with its low, average and high.
/// This is the "More" of the week chart on Home, so it only shows what Home does not.
class TrendsScreen extends StatefulWidget {
  const TrendsScreen({super.key, required this.fieldId, required this.fieldName, required this.until});
  final String fieldId, fieldName;

  /// The newest reading's time: the range counts back from it.
  final DateTime until;
  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> {
  int _days = 7;
  late Stream<List<Reading>> _stream = _open();

  Stream<List<Reading>> _open() => Db.readingsSince(widget.fieldId, widget.until.subtract(Duration(days: _days)));

  static final _measures = <(String, String, IconData, Color, double Function(Reading))>[
    ('trends_moist', '%', Icons.water_drop_rounded, C.irrFg, (r) => r.moisture),
    ('trends_temp', '°C', Icons.thermostat_rounded, const Color(0xFFE08A2B), (r) => r.temp),
    ('trends_hum', '%', Icons.cloud_rounded, const Color(0xFF5C8FA8), (r) => r.humidity),
    ('pH', '', Icons.science_rounded, C.olive, (r) => r.ph),
    ('EC', 'dS/m', Icons.bolt_rounded, const Color(0xFF8A6BB8), (r) => r.ec),
    ('N', 'mg/kg', Icons.grass_rounded, const Color(0xFF4FA23A), (r) => r.n),
    ('P', 'mg/kg', Icons.local_florist_rounded, const Color(0xFFC9852B), (r) => r.p),
    ('K', 'mg/kg', Icons.spa_rounded, const Color(0xFFB0573A), (r) => r.k),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(context.tr('trends_title'), null, 32),
        const SizedBox(height: 4),
        Text(widget.fieldName, style: const TextStyle(color: C.muted)),
        gap12,
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 7, label: Text(context.tr('trends_7'))),
            ButtonSegment(value: 30, label: Text(context.tr('trends_30'))),
          ],
          selected: {_days},
          onSelectionChanged: (v) => setState(() {
            _days = v.first;
            _stream = _open();
          }),
        ),
        gap16,
        StreamBuilder<List<Reading>>(
          stream: _stream,
          builder: (context, snap) {
            if (!snap.hasData) return const Loading();
            final rs = [...snap.data!]..sort((a, b) => a.ts.compareTo(b.ts));
            if (rs.length < 2) {
              return EmptyState(icon: Icons.show_chart_rounded, title: context.tr('trends_empty'));
            }
            return LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 900 ? 3 : (box.maxWidth >= 560 ? 2 : 1);
                final w = (box.maxWidth - 12 * (cols - 1)) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final m in _measures)
                      SizedBox(
                        width: w,
                        child: _TrendCard(
                          label: m.$1.length <= 2 ? m.$1 : context.tr(m.$1),
                          unit: m.$2,
                          icon: m.$3,
                          color: m.$4,
                          readings: rs,
                          value: m.$5,
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ],
    ),
  );
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.label,
    required this.unit,
    required this.icon,
    required this.color,
    required this.readings,
    required this.value,
  });
  final String label, unit;
  final IconData icon;
  final Color color;
  final List<Reading> readings;
  final double Function(Reading) value;

  String _f(double v) => v.abs() < 20 ? v.toStringAsFixed(1) : v.round().toString();

  @override
  Widget build(BuildContext context) {
    final ys = [for (final r in readings) value(r)];
    final lo = ys.reduce(math.min), hi = ys.reduce(math.max);
    final avg = ys.reduce((a, b) => a + b) / ys.length;
    final now = ys.last, first = ys.first;
    final up = now - first;
    final t0 = readings.first.ts.millisecondsSinceEpoch.toDouble();
    final pad = math.max((hi - lo) * 0.15, 0.5);
    Widget stat(String k, double v) => Expanded(
      child: Column(
        children: [
          Text(_f(v), style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(context.tr(k), style: const TextStyle(fontSize: 11.5, color: C.muted)),
        ],
      ),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
              ),
              Text(
                '${_f(now)} $unit',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color),
              ),
              const SizedBox(width: 4),
              Icon(
                up.abs() < (hi - lo) * 0.05 + 1e-9
                    ? Icons.trending_flat_rounded
                    : (up > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded),
                size: 18,
                color: C.muted,
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 90,
            child: LineChart(
              LineChartData(
                minY: lo - pad,
                maxY: hi + pad,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(show: false),
                lineTouchData: const LineTouchData(enabled: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < readings.length; i++)
                        FlSpot((readings[i].ts.millisecondsSinceEpoch - t0) / 3.6e6, ys[i]),
                    ],
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: color,
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [stat('trends_low', lo), stat('trends_avg', avg), stat('trends_high', hi)]),
        ],
      ),
    );
  }
}
