import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/weather.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/ai_cards.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';

/// Farm dashboard: key numbers for the selected field and charts of its readings over time.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _fields = Db.fields();
  final _devices = Db.devices();

  @override
  Widget build(BuildContext context) {
    final selectedId = context.select<AppState, String?>((a) => a.selectedFieldId);
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(context.tr('dash_t1'), context.tr('dash_t2')),
          gap12,
          StreamBuilder<List<Device>>(
            stream: _devices,
            builder: (context, dSnap) => StreamBuilder<List<Field>>(
              stream: _fields,
              builder: (context, snap) {
                if (!snap.hasData) return const Loading();
                final fields = snap.data!;
                if (fields.isEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EmptyState(icon: Icons.insights_outlined, title: context.tr('no_fields_title')),
                      gap12,
                      OutlinedButton.icon(
                        onPressed: () => context.read<AppState>().setTab(1),
                        icon: const Icon(Icons.edit_note_outlined),
                        label: Text(context.tr('try_manual')),
                      ),
                    ],
                  );
                }
                final field = fields.firstWhere((f) => f.id == selectedId, orElse: () => fields.first);
                final device = (dSnap.data ?? const <Device>[]).where((d) => d.id == field.deviceId).firstOrNull;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (fields.length > 1) ...[
                      SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final f in fields)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: ChoiceChip(
                                  label: Text(f.name),
                                  selected: f.id == field.id,
                                  selectedColor: C.fertBg,
                                  onSelected: (_) => context.read<AppState>().selectField(f.id),
                                ),
                              ),
                          ],
                        ),
                      ),
                      gap12,
                    ],
                    _DashHero(key: ValueKey('hero_${field.id}'), field: field, device: device),
                    const SizedBox(height: 22),
                    // ---------- Today at a glance: the readings as pictures ----------
                    const _SectionHeader(Icons.visibility_outlined, 'glance_title', 'glance_sub'),
                    gap12,
                    _Glance(key: ValueKey('glance_${field.id}'), field: field),
                    const SizedBox(height: 24),
                    // ---------- AI readings: the four models ----------
                    const _SectionHeader(Icons.auto_awesome_outlined, 'ai_readings', 'ai_readings_sub'),
                    gap12,
                    _AiSection(key: ValueKey('ai_${field.id}'), field: field),
                    const SizedBox(height: 24),
                    // ---------- Trends: 24 hours, 7 days, 30 days ----------
                    const _SectionHeader(Icons.show_chart, 'dash_trends', 'dash_trends_sub'),
                    gap12,
                    _FieldDashboard(key: ValueKey(field.id), field: field, device: device),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A title with a small icon and a plain-language line under it.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.icon, this.titleKey, this.subKey);
  final IconData icon;
  final String titleKey, subKey;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(color: C.cropBg, shape: BoxShape.circle),
        child: Icon(icon, color: C.olive, size: 22),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr(titleKey), style: headStyle(context.isAr, size: 28)),
            Text(context.tr(subKey), style: const TextStyle(color: C.muted, fontSize: 14)),
          ],
        ),
      ),
    ],
  );
}

/// The latest readings as pictures: a moisture gauge, temperature and humidity, a pH scale and nutrient bars.
class _Glance extends StatefulWidget {
  const _Glance({super.key, required this.field});
  final Field field;
  @override
  State<_Glance> createState() => _GlanceState();
}

class _GlanceState extends State<_Glance> {
  late final Stream<Reading?> _latest = Db.latestReading(widget.field.id);

  Widget _title(BuildContext context, IconData icon, Color color, String key) => Row(
    children: [
      Icon(icon, color: color, size: 24),
      const SizedBox(width: 8),
      Text(context.tr(key), style: headStyle(context.isAr, size: 22)),
    ],
  );

  Widget _stat(BuildContext context, IconData icon, Color bg, Color accent, String label, String value) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white, size: 23),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: C.text, fontSize: 14)),
              Text(value, style: headStyle(context.isAr, size: 26)),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => StreamBuilder<Reading?>(
    stream: _latest,
    builder: (context, snap) {
      final r = snap.data;
      if (r == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(context, Icons.water_drop_outlined, C.irrFg, 'r_moisture'),
                gap8,
                MoistureGauge(value: r.moisture),
              ],
            ),
          ),
          gap12,
          Row(
            children: [
              Expanded(
                child: _stat(
                  context,
                  Icons.thermostat,
                  const Color(0xFFFDE9D2),
                  const Color(0xFFE08A2B),
                  context.tr('r_temp'),
                  '${f0(r.temp)}°C',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _stat(
                  context,
                  Icons.cloud_outlined,
                  const Color(0xFFDDF0EE),
                  const Color(0xFF2A9D8F),
                  context.tr('r_humidity'),
                  '${f0(r.humidity)}%',
                ),
              ),
            ],
          ),
          gap12,
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(context, Icons.science_outlined, const Color(0xFF8A5AB0), 'ph_title'),
                gap12,
                PhBar(value: r.ph),
              ],
            ),
          ),
          gap12,
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(context, Icons.spa_outlined, C.cropFg, 'nutrients_title'),
                gap12,
                NutrientBars(reading: r),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// Green summary card at the top of the Dashboard: field, last reading, three key numbers and the soil health score.
class _DashHero extends StatefulWidget {
  const _DashHero({super.key, required this.field, required this.device});
  final Field field;
  final Device? device;
  @override
  State<_DashHero> createState() => _DashHeroState();
}

class _DashHeroState extends State<_DashHero> {
  late final Stream<Reading?> _latest = Db.latestReading(widget.field.id);
  bool _models = Models.loaded;

  @override
  void initState() {
    super.initState();
    if (!_models) Models.load().then((_) => mounted ? setState(() => _models = true) : null);
  }

  Widget _pill(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 16),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => StreamBuilder<Reading?>(
    stream: _latest,
    builder: (context, snap) {
      final r = snap.data;
      final soil = (r != null && _models) ? analyzeSoilHealth(r) : null;
      final score = soil?.score;
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF3F5A24), Color(0xFF6C8F3B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.field.name, style: headStyle(context.isAr, size: 28, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(
                    r == null
                        ? context.tr('dash_hero_none')
                        : context.tr('last_reading_ago', {'t': timeAgo(context, r.ts)}),
                    style: const TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  if (r != null) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _pill(Icons.water_drop_outlined, '${f0(r.moisture)}%'),
                        _pill(Icons.thermostat, '${f0(r.temp)}°C'),
                        _pill(Icons.science_outlined, 'pH ${f1(r.ph)}'),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (score != null) ...[
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 92,
                    height: 92,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 92,
                          height: 92,
                          child: CircularProgressIndicator(
                            value: score / 100,
                            strokeWidth: 9,
                            color: Colors.white,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${score.round()}', style: headStyle(context.isAr, size: 34, color: Colors.white)),
                            const Text('/100', style: TextStyle(color: Colors.white70, fontSize: 11, height: 0.9)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(context.tr('soil_health'), style: const TextStyle(color: Colors.white, fontSize: 13)),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// The four AI model cards for the latest reading of the field.
class _AiSection extends StatefulWidget {
  const _AiSection({super.key, required this.field});
  final Field field;
  @override
  State<_AiSection> createState() => _AiSectionState();
}

class _AiSectionState extends State<_AiSection> {
  late final Stream<Reading?> _latest = Db.latestReading(widget.field.id);
  bool _models = Models.loaded;
  Weather? _weather;

  @override
  void initState() {
    super.initState();
    if (!_models) Models.load().then((_) => mounted ? setState(() => _models = true) : null);
    WeatherService.get(widget.field.lat, widget.field.lng).then((w) => mounted ? setState(() => _weather = w) : null);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Reading?>(
    stream: _latest,
    builder: (context, snap) {
      if (!_models || snap.connectionState == ConnectionState.waiting) return const Loading();
      return AiReadings(field: widget.field, reading: snap.data, weather: _weather);
    },
  );
}

enum DashSpan { day, week, month }

extension on DashSpan {
  Duration get duration => switch (this) {
    DashSpan.day => const Duration(hours: 24),
    DashSpan.week => const Duration(days: 7),
    DashSpan.month => const Duration(days: 30),
  };
  String get key => 'span_$name';
}

class _FieldDashboard extends StatefulWidget {
  const _FieldDashboard({super.key, required this.field, required this.device});
  final Field field;
  final Device? device;
  @override
  State<_FieldDashboard> createState() => _FieldDashboardState();
}

class _FieldDashboardState extends State<_FieldDashboard> {
  DashSpan _span = DashSpan.week;
  late Stream<List<Reading>> _readings = _query();
  bool _models = Models.loaded;
  Weather? _weather;

  Stream<List<Reading>> _query() => Db.readingsSince(widget.field.id, DateTime.now().subtract(_span.duration));

  @override
  void initState() {
    super.initState();
    if (!_models) Models.load().then((_) => mounted ? setState(() => _models = true) : null);
    WeatherService.get(widget.field.lat, widget.field.lng).then((w) => mounted ? setState(() => _weather = w) : null);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<DashSpan>(
        segments: [for (final s in DashSpan.values) ButtonSegment(value: s, label: Text(context.tr(s.key)))],
        selected: {_span},
        showSelectedIcon: false,
        onSelectionChanged: (v) => setState(() {
          _span = v.first;
          _readings = _query();
        }),
      ),
      gap12,
      StreamBuilder<List<Reading>>(
        stream: _readings,
        builder: (context, snap) {
          if (!snap.hasData || !_models) return const Loading();
          final rs = snap.data!;
          if (rs.isEmpty) {
            return EmptyState(
              icon: Icons.show_chart,
              title: context.tr('dash_empty_t'),
              body: context.tr('dash_empty_b'),
            );
          }
          return DashboardContent(
            field: widget.field,
            device: widget.device,
            readings: rs,
            span: _span,
            weather: _weather,
          );
        },
      ),
    ],
  );
}

class DashboardContent extends StatelessWidget {
  const DashboardContent({
    super.key,
    required this.field,
    required this.device,
    required this.readings,
    required this.span,
    this.weather,
  });
  final Weather? weather;
  final Field field;
  final Device? device;
  final List<Reading> readings;
  final DashSpan span;

  @override
  Widget build(BuildContext context) {
    final last = readings.last;
    final a = analyze(field, last, weather);
    final warnings = alertsFor(field, last, device, weather).where((x) => x.warning).length;
    final irrLevels = [for (final r in readings) analyzeIrrigation(field, r, weather).level];
    final start = DateTime.now().subtract(span.duration);
    double x(Reading r) => r.ts.difference(start).inMinutes / 60.0; // hours since start
    final maxX = span.duration.inMinutes / 60.0;

    String fmtX(double v) {
      final t = start.add(Duration(minutes: (v * 60).round()));
      final loc = context.isAr ? 'ar' : 'en';
      return span == DashSpan.day ? DateFormat.Hm(loc).format(t) : DateFormat.Md(loc).format(t);
    }

    final online = device?.online ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- Key numbers ----------
        _KpiGrid(
          items: [
            _Kpi(
              Icons.water_drop_outlined,
              context.tr('soil_moisture'),
              '${f0(last.moisture)}%',
              moistureLevel(last).$2,
              context.tr(moistureLevel(last).$1),
            ),
            _Kpi(Icons.opacity, context.tr('irrigation'), context.tr(a.irr.level.key), a.irr.level.tone, null),
            _Kpi(
              Icons.shopping_bag_outlined,
              context.tr('fertilizer'),
              a.fert.locked ? context.tr('locked') : context.tr(a.fert.bestKey!),
              a.fert.locked ? Tone.warn : Tone.good,
              null,
            ),
            _Kpi(
              Icons.warning_amber_rounded,
              context.tr('warnings'),
              '$warnings',
              warnings == 0 ? Tone.good : Tone.bad,
              null,
            ),
            _Kpi(
              Icons.sensors,
              context.tr('device'),
              context.tr(field.deviceId == null ? 'no_device' : (online ? 'online' : 'offline_short')),
              field.deviceId == null ? Tone.neutral : (online ? Tone.good : Tone.warn),
              timeAgo(context, last.ts),
            ),
            _Kpi(Icons.timeline, context.tr('dash_readings'), '${readings.length}', Tone.neutral, context.tr(span.key)),
            if (weather != null)
              _Kpi(
                Icons.wb_sunny_outlined,
                context.tr('weather_today'),
                '${f0(weather!.tMax)}° / ${f0(weather!.tMin)}°',
                weather!.rain48h > 25 ? Tone.ok : Tone.neutral,
                context.tr('w_kpi_sub', {
                  'r': f1(weather!.rainToday),
                  's': weather!.sunHours == null ? '—' : f1(weather!.sunHours!),
                }),
              ),
          ],
        ),
        gap16,

        // ---------- Charts ----------
        _ChartCard(
          title: context.tr('soil_moisture'),
          subtitle: context.tr('dash_moist_sub'),
          legend: [(context.tr('soil_moisture'), C.irrFg)],
          chart: _line(
            maxX: maxX,
            minY: 0,
            maxY: 100,
            fmtX: fmtX,
            unit: '%',
            series: [
              (C.irrFg, [for (final r in readings) FlSpot(x(r), r.moisture)]),
            ],
            band: (40, 60),
            danger: 20,
          ),
        ),
        gap12,
        _ChartCard(
          title: context.tr('dash_npk'),
          subtitle: context.tr('dash_npk_sub'),
          legend: [(context.tr('r_n'), C.olive), (context.tr('r_p'), C.brown), (context.tr('r_k'), C.sand)],
          chart: _line(
            maxX: maxX,
            minY: 0,
            maxY: math.max(220, readings.map((r) => math.max(r.n, math.max(r.p, r.k))).reduce(math.max) + 10),
            fmtX: fmtX,
            unit: '',
            series: [
              (C.olive, [for (final r in readings) FlSpot(x(r), r.n)]),
              (C.brown, [for (final r in readings) FlSpot(x(r), r.p)]),
              (C.sand, [for (final r in readings) FlSpot(x(r), r.k)]),
            ],
          ),
        ),
        gap12,
        _ChartCard(
          title: context.tr('dash_weather'),
          subtitle: context.tr('dash_weather_sub'),
          legend: [(context.tr('r_temp'), Tone.warn.fg), (context.tr('r_humidity'), C.oliveSoft)],
          chart: _line(
            maxX: maxX,
            minY: 0,
            maxY: 100,
            fmtX: fmtX,
            unit: '',
            series: [
              (Tone.warn.fg, [for (final r in readings) FlSpot(x(r), r.temp)]),
              (C.oliveSoft, [for (final r in readings) FlSpot(x(r), r.humidity)]),
            ],
          ),
        ),
        gap12,
        _IrrigationShare(levels: irrLevels),
        gap8,
        Text(context.tr('dash_note'), style: const TextStyle(color: C.muted, fontSize: 13.5)),
      ],
    );
  }

  Widget _line({
    required double maxX,
    required double minY,
    required double maxY,
    required String Function(double) fmtX,
    required String unit,
    required List<(Color, List<FlSpot>)> series,
    (double, double)? band,
    double? danger,
  }) {
    const labelStyle = TextStyle(fontSize: 10, color: C.muted);
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: (maxY - minY) / 4,
          getDrawingHorizontalLine: (_) => const FlLine(color: C.line, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        rangeAnnotations: RangeAnnotations(
          horizontalRangeAnnotations: [
            if (band != null) HorizontalRangeAnnotation(y1: band.$1, y2: band.$2, color: Tone.good.bg),
          ],
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (danger != null) HorizontalLine(y: danger, color: Tone.bad.fg, strokeWidth: 1.2, dashArray: [5, 4]),
          ],
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              interval: (maxY - minY) / 4,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text('${v.round()}$unit', style: labelStyle),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: maxX / 4,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text(fmtX(v), style: labelStyle),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => Colors.white,
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  '${s.y.toStringAsFixed(s.y < 20 ? 1 : 0)}$unit',
                  TextStyle(color: s.bar.color, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ),
        lineBarsData: [
          for (final (color, spots) in series)
            LineChartBarData(
              spots: spots,
              color: color,
              barWidth: 2.4,
              isCurved: true,
              curveSmoothness: 0.2,
              preventCurveOverShooting: true,
              dotData: FlDotData(show: spots.length < 25),
            ),
        ],
      ),
    );
  }
}

class _Kpi {
  const _Kpi(this.icon, this.label, this.value, this.tone, this.sub);
  final IconData icon;
  final String label, value;
  final Tone tone;
  final String? sub;
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.items});
  final List<_Kpi> items;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth > 560 ? 3 : 2;
      final w = (c.maxWidth - 10 * (cols - 1)) / cols;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final k in items)
            SizedBox(
              width: w,
              child: AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: k.tone.bg,
                          child: Icon(k.icon, size: 16, color: k.tone.fg),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            k.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: C.muted, fontSize: 13.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      k.value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: k.tone == Tone.neutral ? C.text : k.tone.fg,
                      ),
                    ),
                    if (k.sub != null) Text(k.sub!, style: const TextStyle(color: C.muted, fontSize: 12.5)),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.subtitle, required this.legend, required this.chart});
  final String title, subtitle;
  final List<(String, Color)> legend;
  final Widget chart;
  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(subtitle, style: const TextStyle(color: C.muted, fontSize: 13.5)),
        gap8,
        Wrap(
          spacing: 12,
          children: [
            for (final (label, color) in legend)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 4),
                  Text(label, style: const TextStyle(fontSize: 13.5)),
                ],
              ),
          ],
        ),
        gap12,
        // Time runs left → right in both languages.
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(height: 190, child: chart),
        ),
      ],
    ),
  );
}

/// Share of readings in each watering level over the period.
class _IrrigationShare extends StatelessWidget {
  const _IrrigationShare({required this.levels});
  final List<IrrLevel> levels;
  @override
  Widget build(BuildContext context) {
    final n = levels.length;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('dash_irr_share'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text(context.tr('dash_irr_share_sub'), style: const TextStyle(color: C.muted, fontSize: 13.5)),
          gap12,
          for (final l in IrrLevel.values) ...[
            Row(
              children: [
                SizedBox(width: 78, child: Text(context.tr(l.key), style: const TextStyle(fontSize: 14.5))),
                Expanded(child: Bar(n == 0 ? 0 : levels.where((x) => x == l).length / n, l.tone.fg)),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${n == 0 ? 0 : (100 * levels.where((x) => x == l).length / n).round()}%',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            gap8,
          ],
        ],
      ),
    );
  }
}
