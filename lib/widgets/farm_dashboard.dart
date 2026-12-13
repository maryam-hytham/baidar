import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../theme.dart';
import 'anim.dart';
import 'common.dart';

/// Dashboard colours: the app theme (olive, sage, sand, brown on white cards).
/// Red and orange are kept for problems only, so a problem is the one thing that stands out.
class DashC {
  static const green = Color(0xFF6E8C3E);
  static const greenLight = Color(0xFFA9C46C);
  static const greenSoft = Color(0xFFE6EDD8);
  static const olive = C.olive;
  static const oliveLight = Color(0xFF7D9257);
  static const oliveSoft = Color(0xFFDDE4D2);
  static const sand = C.sand;
  static const sandLight = Color(0xFFF0C98E);
  static const sandSoft = Color(0xFFF8EBD0);
  static const brown = C.brown;
  static const card = Colors.white;
  static const grid = Color(0xFFEDEEE8);
  static const label = Color(0xFF66675C);

  // Problems
  static const bad = Color(0xFFC0392B);
  static const badSoft = Color(0xFFFBE7E4);
  static const warn = Color(0xFFD46A12);
  static const warnSoft = Color(0xFFFCEFDC);
}

/// How bad a card's problem is: 0 none, 1 needs attention (orange), 2 act now (red).
Color? sevColor(int sev) => sev >= 2 ? DashC.bad : (sev == 1 ? DashC.warn : null);
Color sevSoft(int sev) => sev >= 2 ? DashC.badSoft : DashC.warnSoft;

/// The two kinds of model in the app.
///
/// * Live: re-run on every new reading from the station and shown on Home straight away
///   (Irrigation and Soil Health: they change hour by hour with moisture, heat and salts).
/// * On request: run only when the farmer asks (Fertilizer and Crop: they are decisions taken
///   once in a while, before feeding or before planting, not every hour).
enum ModelUse { live, onRequest }

const modelUse = {
  'irrigation': ModelUse.live,
  'soil_health': ModelUse.live,
  'fertilizer': ModelUse.onRequest,
  'crop': ModelUse.onRequest,
};

/// What the dashboard opens when the farmer taps "Why?" or "Details". On the real Home these open the
/// full pages; in the demo they are left null and a short explanation sheet is shown instead.
class DashLinks {
  const DashLinks({this.soil, this.water, this.fertilizer, this.crop, this.moreCharts, this.weather, this.readings});
  final VoidCallback? soil, water, fertilizer, crop, moreCharts, weather, readings;
}

/// Home dashboard: plain cards and charts any farmer can read.
class FarmDashboard extends StatelessWidget {
  const FarmDashboard({
    super.key,
    required this.field,
    required this.reading,
    required this.history,
    this.weather,
    this.annualRain,
    this.links = const DashLinks(),
  });

  final Field field;
  final Reading reading;

  /// Readings of the last 7 days, any order.
  final List<Reading> history;
  final Weather? weather;

  /// Rain of the last 12 months at the field (for the Crop model); null = training median.
  final double? annualRain;
  final DashLinks links;

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final ready = Models.loaded;
    final irr = ready ? analyzeIrrigation(field, r, weather) : null;
    final soil = analyzeSoilHealth(r);
    final hist = [...history]..sort((a, b) => a.ts.compareTo(b.ts));
    if (hist.isEmpty || hist.last.ts != r.ts) hist.add(r);

    // How bad each card's problem is, and what to say about it.
    final soilSev = switch (soil?.cls) {
      SoilClass.critical => 2,
      SoilClass.nutrientDeficient || SoilClass.stressed => 1,
      _ => 0,
    };
    final waterSev = switch (irr?.level) {
      IrrLevel.urgent => 2,
      IrrLevel.medium => 1,
      _ => 0,
    };
    final hot = r.temp >= 40 ? 2 : (r.temp >= 35 ? 1 : 0);
    final cold = r.temp <= 5 ? 1 : 0;
    final dryAir = r.humidity < 20 ? 1 : 0;
    final climateSev = [hot, cold, dryAir].reduce(math.max);
    final saltSev = r.ec >= 4 ? 2 : (r.ec >= 2 ? 1 : 0);
    final phSev = (r.ph < 5 || r.ph > 8.5) ? 2 : ((r.ph < 5.5 || r.ph > 8) ? 1 : 0);
    final soilNowSev = math.max(saltSev, phSev);
    final low = [
      if (nRange.of(r.n) == Band.low) context.tr('dash_n'),
      if (pRange.of(r.p) == Band.low) context.tr('dash_p'),
      if (kRange.of(r.k) == Band.low) context.tr('dash_k'),
    ];
    final foodSev = low.isEmpty ? 0 : 1;

    final live = <(int, int, Widget)>[
      // (severity, width in columns, card)
      (
        soilSev,
        1,
        _SoilScoreCard(
          result: soil,
          onWhy: links.soil,
          sev: soilSev,
          problem: soil == null ? null : context.tr('dash_prob_soil', {'x': context.tr(soil.cls.key)}),
        ),
      ),
      (
        waterSev,
        1,
        _WaterCard(
          reading: r,
          irr: irr,
          onWhy: links.water,
          sev: waterSev,
          problem: context.tr(waterSev >= 2 ? 'dash_prob_thirsty' : 'dash_prob_water_soon'),
        ),
      ),
      (
        climateSev,
        1,
        _ClimateCard(
          history: hist,
          reading: r,
          weather: weather,
          onMore: links.weather,
          sev: climateSev,
          tips: [
            if (hot > 0) context.tr('dash_tip_hot'),
            if (cold > 0) context.tr('dash_tip_cold'),
            if (dryAir > 0) context.tr('dash_tip_dry_air'),
          ],
          problem: hot > 0
              ? context.tr('dash_prob_hot', {'t': f0(r.temp)})
              : (cold > 0 ? context.tr('dash_prob_cold', {'t': f0(r.temp)}) : context.tr('dash_prob_dry_air')),
        ),
      ),
      (0, 2, _WeekChart(history: hist, onMore: links.moreCharts)),
      (
        soilNowSev,
        1,
        _RingsCard(
          reading: r,
          onMore: links.readings,
          sev: soilNowSev,
          tips: [
            if (saltSev > 0) context.tr('dash_tip_salt'),
            if (phSev > 0) context.tr(r.ph < 7 ? 'dash_tip_acid' : 'dash_tip_alkaline'),
          ],
          problem: [
            if (saltSev > 0) context.tr('dash_prob_salt'),
            if (phSev > 0) context.tr(r.ph < 7 ? 'dash_prob_acid' : 'dash_prob_alkaline'),
          ].join(' · '),
        ),
      ),
      (
        foodSev,
        2,
        _NutrientBars(
          history: hist,
          reading: r,
          sev: foodSev,
          tips: [
            if (nRange.of(r.n) == Band.low) context.tr('dash_tip_n'),
            if (pRange.of(r.p) == Band.low) context.tr('dash_tip_p'),
            if (kRange.of(r.k) == Band.low) context.tr('dash_tip_k'),
          ],
          problem: context.tr('dash_prob_food', {'x': low.join('، ')}),
        ),
      ),
      (0, 1, _SeasonCard(field: field)),
    ];
    // Problem cards first (red, then orange), the rest in their usual order.
    final order = live.indexed.toList()
      ..sort((x, y) {
        final c = y.$2.$1.compareTo(x.$2.$1);
        return c != 0 ? c : x.$1.compareTo(y.$1);
      });

    return LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth >= 980 ? 3 : (box.maxWidth >= 620 ? 2 : 1);
        double w(int span) {
          final s = math.min(span, cols);
          return (box.maxWidth - 14 * (cols - 1)) / cols * s + 14 * (s - 1);
        }

        var step = 0;
        Widget cell(int span, Widget child) => SizedBox(
          width: w(span == 2 && cols < 3 ? 1 : span),
          child: FadeSlideIn(
            delay: Duration(milliseconds: 90 * step++),
            child: child,
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionLabel(
              icon: Icons.sensors,
              title: context.tr('dash_live'),
              sub: context.tr('dash_live_sub', {'t': timeAgo(context, r.ts)}),
              live: r.fresh,
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 14, children: [for (final (_, (_, span, card)) in order) cell(span, card)]),
            const SizedBox(height: 22),
            _SectionLabel(
              icon: Icons.touch_app_outlined,
              title: context.tr('dash_on_request'),
              sub: context.tr('dash_on_request_sub'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                cell(1, _FertilizerAsk(field: field, reading: r, irr: irr, onMore: links.fertilizer)),
                cell(1, _CropAsk(field: field, reading: r, annualRain: annualRain, onMore: links.crop)),
              ],
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Building blocks
// ---------------------------------------------------------------------------

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.title, required this.sub, this.live = false});
  final IconData icon;
  final String title, sub;
  final bool live;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: C.olive, size: 22),
      const SizedBox(width: 8),
      Text(title, style: headStyle(context.isAr, size: 21)),
      if (live) ...[const SizedBox(width: 8), const _LiveDot()],
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          sub,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: C.muted, fontSize: 13),
        ),
      ),
    ],
  );
}

/// A small pulsing green dot: the data is live.
class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = 1;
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
  Widget build(BuildContext context) => SizedBox(
    width: 16,
    height: 16,
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 6 + 10 * _c.value,
            height: 6 + 10 * _c.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF2FB36A).withValues(alpha: 0.35 * (1 - _c.value)),
            ),
          ),
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF2FB36A)),
          ),
        ],
      ),
    ),
  );
}

class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.icon,
    this.sev = 0,
    this.problem,
    this.footer,
  });
  final String title;
  final Widget child;

  /// Advice under the card's content (what to do, why).
  final Widget? footer;
  final Widget? trailing;
  final IconData? icon;

  /// 0 fine, 1 needs attention (orange), 2 act now (red).
  final int sev;

  /// What is wrong, in a few plain words (shown in a coloured band at the top of the card).
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final c = sevColor(sev);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: DashC.card,
        borderRadius: BorderRadius.circular(24),
        border: c == null ? Border.all(color: const Color(0xFFEFEBDD)) : Border.all(color: c, width: 2),
        boxShadow: [
          BoxShadow(
            color: c == null ? const Color(0x0F2A2E22) : c.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c != null && problem != null)
            Container(
              color: c,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Row(
                children: [
                  const _AlertIcon(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      problem!,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                  ),
                  Text(
                    context.tr(sev >= 2 ? 'dash_act_now' : 'dash_attention'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: c == null ? DashC.greenSoft : sevSoft(sev),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, size: 18, color: c ?? DashC.olive),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: headStyle(context.isAr, size: 19, color: C.text),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 12),
                child,
                if (footer != null) ...[const SizedBox(height: 12), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What to do and why, in the old app's words: the action, the reason with the farm's own numbers,
/// what the model looked at, and how sure it is.
class Advice extends StatelessWidget {
  const Advice({
    super.key,
    required this.todo,
    this.why,
    this.notes = const [],
    this.factors = const [],
    this.conf,
    this.sev = 0,
  });
  final String todo;
  final String? why;
  final List<String> notes;
  final List<Factor> factors;
  final double? conf;
  final int sev;

  @override
  Widget build(BuildContext context) {
    final c = sevColor(sev) ?? DashC.olive;
    Widget head(IconData i, String t) => Row(
      children: [
        Icon(i, size: 16, color: c),
        const SizedBox(width: 6),
        Text(
          t,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: c, letterSpacing: 0.2),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: sev == 0 ? const Color(0xFFF7F4E8) : sevSoft(sev),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          head(sev == 0 ? Icons.task_alt_rounded : Icons.priority_high_rounded, context.tr('dash_todo')),
          const SizedBox(height: 4),
          Text(
            todo,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.text, height: 1.35),
          ),
          if (why != null && why!.isNotEmpty) ...[
            const SizedBox(height: 10),
            head(Icons.lightbulb_outline_rounded, context.tr('dash_because')),
            const SizedBox(height: 4),
            Text(why!, style: const TextStyle(fontSize: 14, color: C.text, height: 1.4)),
          ],
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(Icons.wb_sunny_outlined, size: 15, color: C.brown),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(n, style: const TextStyle(fontSize: 13.5, color: C.text)),
                  ),
                ],
              ),
            ),
          if (factors.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(context.tr('dash_looked'), style: const TextStyle(fontSize: 12.5, color: C.muted)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in factors.take(3))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      factorLine(context, f),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ],
          if (conf != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  context.tr('dash_conf', {'p': (conf! * 100).round()}),
                  style: const TextStyle(fontSize: 12.5, color: C.muted),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: conf,
                      minHeight: 5,
                      color: DashC.olive,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A warning sign that gently pulses, so the eye goes to the problem.
class _AlertIcon extends StatefulWidget {
  const _AlertIcon();
  @override
  State<_AlertIcon> createState() => _AlertIconState();
}

class _AlertIconState extends State<_AlertIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween(begin: 0.85, end: 1.15).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
    child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 22),
  );
}

/// The amber pill button from the reference picture.
class _PillButton extends StatelessWidget {
  const _PillButton(this.label, this.onTap, {this.icon});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Material(
    color: DashC.sand,
    borderRadius: BorderRadius.circular(30),
    child: InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[Icon(icon, size: 18, color: const Color(0xFF4A2E10)), const SizedBox(width: 6)],
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF4A2E10), fontSize: 14.5),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.tone);
  final String text;
  final Tone tone;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(20)),
    child: Text(
      text,
      style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700, fontSize: 12.5),
    ),
  );
}

/// A ring like the "75%" one in the reference picture, drawn in from empty.
class Ring extends StatelessWidget {
  const Ring({
    super.key,
    required this.value,
    required this.center,
    this.size = 120,
    this.stroke = 12,
    this.colors = const [DashC.greenLight, DashC.green],
    this.track = DashC.greenSoft,
  });
  final double value; // 0..1
  final Widget center;
  final double size, stroke;
  final List<Color> colors;
  final Color track;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
    duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
        ? Duration.zero
        : const Duration(milliseconds: 1100),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(v, stroke, colors, track),
        child: Center(child: center),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.stroke, this.colors, this.track);
  final double v, stroke;
  final List<Color> colors;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (v <= 0) return;
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: 3 * math.pi / 2,
          colors: colors,
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v;
}

// ---------------------------------------------------------------------------
// Live cards
// ---------------------------------------------------------------------------

/// Soil health score 0–100 (Soil Health model, live).
class _SoilScoreCard extends StatelessWidget {
  const _SoilScoreCard({required this.result, required this.onWhy, this.sev = 0, this.problem});
  final int sev;
  final String? problem;
  final SoilHealthResult? result;
  final VoidCallback? onWhy;
  @override
  Widget build(BuildContext context) {
    final s = result;
    final score = s?.score ?? (s == null ? null : _classScore(s.cls));
    return DashCard(
      sev: sev,
      problem: problem,
      title: context.tr('dash_soil_title'),
      icon: Icons.eco_outlined,
      trailing: s == null ? null : _Chip(context.tr(s.cls.key), s.cls.tone),
      child: Column(
        children: [
          Ring(
            value: (score ?? 0) / 100,
            size: 132,
            colors: sev == 0
                ? const [DashC.greenLight, DashC.green]
                : [sevColor(sev)!.withValues(alpha: 0.55), sevColor(sev)!],
            track: sev == 0 ? DashC.greenSoft : sevSoft(sev),
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (score == null)
                  const Text(
                    '—',
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: C.text),
                  )
                else
                  CountUp(
                    value: score,
                    builder: (context, v) => Text(
                      '${v.round()}%',
                      style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: sevColor(sev) ?? C.text),
                    ),
                  ),
                Text(context.tr('dash_score'), style: const TextStyle(color: DashC.label, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (s == null)
            Text(context.tr('dash_loading_model'), style: const TextStyle(fontSize: 14, color: C.muted))
          else
            Advice(
              todo: context.tr(s.cls.whenKey),
              why: context.tr(s.cls.whyKey),
              factors: s.factors,
              conf: s.confidence,
              sev: sev,
            ),
          const SizedBox(height: 10),
          _PillButton(
            context.tr('dash_details'),
            s == null
                ? null
                : (onWhy ?? () => _whySheet(context, context.tr(s.cls.key), context.tr(s.cls.whyKey), s.factors)),
            icon: Icons.open_in_new_rounded,
          ),
        ],
      ),
    );
  }

  static double _classScore(SoilClass c) => switch (c) {
    SoilClass.healthy => 85,
    SoilClass.stressed => 60,
    SoilClass.nutrientDeficient => 45,
    SoilClass.critical => 25,
  };
}

/// Watering today (Irrigation model, live) with the soil moisture as a gauge.
class _WaterCard extends StatelessWidget {
  const _WaterCard({required this.reading, required this.irr, required this.onWhy, this.sev = 0, this.problem});
  final int sev;
  final String? problem;
  final Reading reading;
  final IrrResult? irr;
  final VoidCallback? onWhy;
  @override
  Widget build(BuildContext context) {
    final m = moistureLevel(reading);
    final level = irr?.level;
    final headline = switch (level) {
      null => context.tr('dash_loading_model'),
      IrrLevel.none => context.tr('dash_water_none'),
      IrrLevel.low => context.tr('dash_water_low'),
      IrrLevel.medium => context.tr('dash_water_medium'),
      IrrLevel.urgent => context.tr('dash_water_urgent'),
    };
    return DashCard(
      sev: sev,
      problem: problem,
      title: context.tr('dash_water_title'),
      icon: Icons.water_drop_outlined,
      trailing: level == null ? null : _Chip(context.tr(level.key), level.tone),
      child: Column(
        children: [
          Row(
            children: [
              Ring(
                value: reading.moisture / 70,
                size: 104,
                stroke: 11,
                colors: sev == 0
                    ? const [DashC.oliveLight, DashC.olive]
                    : [sevColor(sev)!.withValues(alpha: 0.55), sevColor(sev)!],
                track: sev == 0 ? DashC.oliveSoft : sevSoft(sev),
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CountUp(
                      value: reading.moisture,
                      builder: (context, v) => Text(
                        '${f0(v)}%',
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: sevColor(sev) ?? C.text),
                      ),
                    ),
                    Text(context.tr('dash_soil_water'), style: const TextStyle(color: DashC.label, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(headline, style: headStyle(context.isAr, size: 20, color: C.text)),
                    const SizedBox(height: 6),
                    _Chip(context.tr(m.$1), m.$2),
                  ],
                ),
              ),
            ],
          ),
          if (irr != null) ...[
            const SizedBox(height: 12),
            Advice(
              todo: context.tr(irr!.level.whenKey),
              why: context.tr(irr!.level.whyKey, {'m': f0(reading.moisture)}),
              notes: [for (final n in irr!.notes) context.tr(n)],
              factors: irr!.factors,
              conf: irr!.confidence,
              sev: sev,
            ),
          ],
          const SizedBox(height: 10),
          _PillButton(
            context.tr('dash_details'),
            irr == null
                ? null
                : (onWhy ??
                      () => _whySheet(
                        context,
                        headline,
                        context.tr(irr!.level.whyKey, {'m': f0(reading.moisture)}),
                        irr!.factors,
                      )),
            icon: Icons.open_in_new_rounded,
          ),
        ],
      ),
    );
  }
}

/// Temperature and air humidity now, each with a small wave of the week (like "1205 | 840").
class _ClimateCard extends StatelessWidget {
  const _ClimateCard({
    required this.history,
    required this.reading,
    this.weather,
    this.onMore,
    this.sev = 0,
    this.problem,
    this.tips = const [],
  });
  final List<String> tips;
  final VoidCallback? onMore;
  final int sev;
  final String? problem;
  final List<Reading> history;
  final Reading reading;
  final Weather? weather;
  @override
  Widget build(BuildContext context) {
    Widget kpi(String value, String label, List<double> ys, Color color) => Expanded(
      child: Column(
        children: [
          CountUp(
            value: double.tryParse(value.replaceAll(RegExp('[^0-9.-]'), '')) ?? 0,
            builder: (context, v) => Text(
              value.replaceAll(RegExp('[0-9.-]+'), f0(v)),
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: C.text),
            ),
          ),
          Text(label, style: const TextStyle(color: DashC.label, fontSize: 12.5)),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: _Spark(ys: ys, color: color),
          ),
        ],
      ),
    );
    final w = weather;
    final days = _daily(history);
    return DashCard(
      sev: sev,
      problem: problem,
      footer: tips.isEmpty ? null : Advice(todo: tips.join('\n\n'), sev: sev),
      title: context.tr('dash_climate_title'),
      trailing: onMore == null
          ? null
          : TextButton(
              onPressed: onMore,
              style: TextButton.styleFrom(minimumSize: const Size(0, 32), visualDensity: VisualDensity.compact),
              child: Text(context.tr('dash_5_days')),
            ),
      icon: Icons.thermostat,
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                kpi('${f0(reading.temp)}°', context.tr('dash_temp'), [for (final d in days) d.$2.temp], DashC.sand),
                const VerticalDivider(color: DashC.grid, thickness: 1.2, width: 20),
                kpi('${f0(reading.humidity)}%', context.tr('dash_hum'), [
                  for (final d in days) d.$2.humidity,
                ], DashC.green),
              ],
            ),
          ),
          if (w != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: DashC.greenSoft, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Icon(w.rain48h > 5 ? Icons.umbrella_outlined : Icons.wb_sunny_outlined, size: 20, color: C.text),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('dash_weather_line', {'hi': f0(w.tMax), 'lo': f0(w.tMin), 'r': f1(w.rainToday)}),
                      style: const TextStyle(fontSize: 13.5, color: C.text),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Spark extends StatelessWidget {
  const _Spark({required this.ys, required this.color});
  final List<double> ys;
  final Color color;
  @override
  Widget build(BuildContext context) {
    if (ys.length < 2) return const SizedBox.shrink();
    final pts = ys;
    final lo = pts.reduce(math.min), hi = pts.reduce(math.max);
    return LineChart(
      LineChartData(
        minY: lo - 1,
        maxY: hi + 1,
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        lineTouchData: const LineTouchData(enabled: false),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < pts.length; i++) FlSpot(i.toDouble(), pts[i])],
            isCurved: true,
            color: color,
            barWidth: 2.4,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}

/// Daily averages of the last 7 days: soil water and temperature (two lines, like the reference).
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.history, this.onMore});
  final List<Reading> history;
  final VoidCallback? onMore;
  @override
  Widget build(BuildContext context) {
    final days = _daily(history);
    final moist = [for (final d in days) d.$2.moisture];
    final temp = [for (final d in days) d.$2.temp];
    final top = [...moist, ...temp, 10.0].reduce(math.max);
    final maxY = (top / 20).ceil() * 20.0;
    final loc = Localizations.localeOf(context).languageCode;
    String dayName(DateTime d) {
      const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      const ar = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
      return (loc == 'ar' ? ar : en)[d.weekday - 1];
    }

    LineChartBarData line(List<double> ys, Color c, {bool fill = false}) => LineChartBarData(
      spots: [for (var i = 0; i < ys.length; i++) FlSpot(i.toDouble(), ys[i])],
      isCurved: true,
      curveSmoothness: 0.3,
      preventCurveOverShooting: true,
      color: c,
      barWidth: 3,
      dotData: FlDotData(
        show: true,
        checkToShowDot: (s, _) => s.x == ys.length - 1,
        getDotPainter: (s, p, b, i) =>
            FlDotCirclePainter(radius: 5, color: Colors.white, strokeWidth: 3, strokeColor: c),
      ),
      belowBarData: BarAreaData(
        show: fill,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c.withValues(alpha: 0.28), c.withValues(alpha: 0.0)],
        ),
      ),
    );

    return DashCard(
      title: context.tr('dash_week_title'),
      icon: Icons.show_chart,
      trailing: onMore == null
          ? null
          : TextButton(
              onPressed: onMore,
              style: TextButton.styleFrom(minimumSize: const Size(0, 32), visualDensity: VisualDensity.compact),
              child: Text(context.tr('dash_more_charts')),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 190,
            child: days.length < 2
                ? Center(
                    child: Text(context.tr('dash_need_days'), style: const TextStyle(color: C.muted)),
                  )
                : _Grow(
                    builder: (t) => LineChart(
                      LineChartData(
                        minY: 0,
                        maxY: maxY,
                        minX: 0,
                        maxX: (days.length - 1).toDouble(),
                        gridData: FlGridData(
                          drawVerticalLine: false,
                          horizontalInterval: maxY / 4,
                          getDrawingHorizontalLine: (_) => const FlLine(color: DashC.grid, strokeWidth: 1),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 30,
                              interval: maxY / 4,
                              getTitlesWidget: (v, m) =>
                                  Text(f0(v), style: const TextStyle(color: DashC.label, fontSize: 10.5)),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: 1,
                              reservedSize: 24,
                              getTitlesWidget: (v, m) {
                                final i = v.round();
                                if (i < 0 || i >= days.length || v != i.toDouble()) return const SizedBox.shrink();
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    dayName(days[i].$1),
                                    style: const TextStyle(color: DashC.label, fontSize: 10),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        lineTouchData: LineTouchData(
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipColor: (_) => C.text,
                            getTooltipItems: (spots) => [
                              for (final s in spots)
                                LineTooltipItem(
                                  s.barIndex == 0 ? '${f0(s.y)}%' : '${f0(s.y)}°',
                                  const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                            ],
                          ),
                        ),
                        lineBarsData: [
                          line([for (final y in moist) y * t], DashC.olive),
                          line([for (final y in temp) y * t], DashC.sand, fill: true),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 18,
            children: [
              _Legend(DashC.olive, context.tr('dash_soil_water_pct')),
              _Legend(DashC.sand, context.tr('dash_temp_c')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 18,
        height: 4,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(color: DashC.label, fontSize: 12.5)),
    ],
  );
}

/// Daily averages, oldest first, at most 7 days.
List<(DateTime, Reading)> _daily(List<Reading> rs) {
  final by = <DateTime, List<Reading>>{};
  for (final r in rs) {
    final d = DateTime(r.ts.year, r.ts.month, r.ts.day);
    (by[d] ??= []).add(r);
  }
  final keys = by.keys.toList()..sort();
  final last = keys.length > 7 ? keys.sublist(keys.length - 7) : keys;
  double avg(List<Reading> l, double Function(Reading) f) => l.map(f).reduce((a, b) => a + b) / l.length;
  return [
    for (final d in last)
      (
        d,
        Reading(
          ts: d,
          ph: avg(by[d]!, (r) => r.ph),
          ec: avg(by[d]!, (r) => r.ec),
          n: avg(by[d]!, (r) => r.n),
          p: avg(by[d]!, (r) => r.p),
          k: avg(by[d]!, (r) => r.k),
          moisture: avg(by[d]!, (r) => r.moisture),
          om: avg(by[d]!, (r) => r.om),
          temp: avg(by[d]!, (r) => r.temp),
          humidity: avg(by[d]!, (r) => r.humidity),
        ),
      ),
  ];
}

/// Two small rings like "25K / 90K": soil acidity (pH) and salt (EC), each with a plain word.
class _RingsCard extends StatelessWidget {
  const _RingsCard({required this.reading, this.onMore, this.sev = 0, this.problem, this.tips = const []});
  final List<String> tips;
  final VoidCallback? onMore;
  final int sev;
  final String? problem;
  final Reading reading;
  @override
  Widget build(BuildContext context) {
    final ph = reading.ph, ec = reading.ec;
    final (phKey, phTone) = ph < 5.5
        ? ('dash_ph_acid', Tone.warn)
        : (ph > 8.0 ? ('dash_ph_alkaline', Tone.warn) : ('dash_ph_ok', Tone.good));
    final (ecKey, ecTone) = ec < 2
        ? ('dash_ec_ok', Tone.good)
        : (ec < 4 ? ('dash_ec_some', Tone.ok) : ('dash_ec_high', Tone.bad));
    Widget one(double v, String big, String label, String word, Tone tone, List<Color> colors, Color track) => Expanded(
      child: Column(
        children: [
          Ring(
            value: v,
            size: 92,
            stroke: 9,
            colors: colors,
            track: track,
            center: Text(
              big,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.text),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: C.text),
          ),
          const SizedBox(height: 4),
          _Chip(context.tr(word), tone),
        ],
      ),
    );
    return DashCard(
      sev: sev,
      problem: problem,
      footer: tips.isEmpty ? null : Advice(todo: tips.join('\n\n'), sev: sev),
      title: context.tr('dash_soil_now'),
      trailing: onMore == null
          ? null
          : TextButton(
              onPressed: onMore,
              style: TextButton.styleFrom(minimumSize: const Size(0, 32), visualDensity: VisualDensity.compact),
              child: Text(context.tr('dash_all_readings')),
            ),
      icon: Icons.science_outlined,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          one(ph / 14, f1(ph), context.tr('dash_acidity'), phKey, phTone, const [
            DashC.sand,
            DashC.sandLight,
          ], DashC.sandSoft),
          one((ec / 8).clamp(0, 1).toDouble(), f1(ec), context.tr('dash_salt'), ecKey, ecTone, const [
            DashC.olive,
            DashC.oliveLight,
          ], DashC.oliveSoft),
        ],
      ),
    );
  }
}

/// Plant food (N, P, K) per day as grouped bars, with a plain word for each today.
class _NutrientBars extends StatelessWidget {
  const _NutrientBars({required this.history, required this.reading, this.sev = 0, this.problem, this.tips = const []});
  final List<String> tips;
  final int sev;
  final String? problem;
  final List<Reading> history;
  final Reading reading;
  @override
  Widget build(BuildContext context) {
    final days = _daily(history);
    final top = [
      for (final d in days) ...[d.$2.n, d.$2.p, d.$2.k],
      50.0,
    ].reduce(math.max);
    final maxY = (top / 40).ceil() * 40.0;
    final loc = Localizations.localeOf(context).languageCode;
    const colors = [DashC.olive, DashC.green, DashC.sand];
    String word(Band b) => context.tr(switch (b) {
      Band.low => 'lvl_low',
      Band.medium => 'lvl_ok',
      Band.high => 'lvl_high',
    });
    Tone tone(Band b) => switch (b) {
      Band.low => Tone.warn,
      Band.medium => Tone.good,
      Band.high => Tone.ok,
    };
    final bands = [nRange.of(reading.n), pRange.of(reading.p), kRange.of(reading.k)];
    final names = [context.tr('dash_n'), context.tr('dash_p'), context.tr('dash_k')];
    return DashCard(
      sev: sev,
      problem: problem,
      footer: tips.isEmpty ? null : Advice(todo: tips.join('\n\n'), sev: sev),
      title: context.tr('dash_food_title'),
      icon: Icons.spa_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 170,
            child: _Grow(
              builder: (t) => BarChart(
                BarChartData(
                  maxY: maxY,
                  alignment: BarChartAlignment.spaceAround,
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: maxY / 4,
                    getDrawingHorizontalLine: (_) => const FlLine(color: DashC.grid, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => C.text,
                      getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
                        '${names[ri]}: ${f0(rod.toY)}',
                        const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: maxY / 4,
                        getTitlesWidget: (v, m) =>
                            Text(f0(v), style: const TextStyle(color: DashC.label, fontSize: 10.5)),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        getTitlesWidget: (v, m) {
                          final i = v.toInt();
                          if (i < 0 || i >= days.length) return const SizedBox.shrink();
                          final d = days[i].$1;
                          return Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              loc == 'ar' ? '${d.day}/${d.month}' : '${d.day}/${d.month}',
                              style: const TextStyle(color: DashC.label, fontSize: 10),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < days.length; i++)
                      BarChartGroupData(
                        x: i,
                        barsSpace: 3,
                        barRods: [
                          for (final (j, v) in [days[i].$2.n, days[i].$2.p, days[i].$2.k].indexed)
                            BarChartRodData(
                              toY: v * t,
                              width: 7,
                              color: colors[j],
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var j = 0; j < 3; j++)
                Expanded(
                  child: Column(
                    children: [
                      _Legend(colors[j], names[j]),
                      const SizedBox(height: 5),
                      _Chip(word(bands[j]), tone(bands[j])),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The season as a timeline: planted → today → expected harvest.
class _SeasonCard extends StatelessWidget {
  const _SeasonCard({required this.field});
  final Field field;
  @override
  Widget build(BuildContext context) {
    final day = field.seasonDay, total = field.seasonDays;
    final p = (day / total).clamp(0.0, 1.0).toDouble();
    final harvest = field.seasonStart.add(Duration(days: total));
    final left = math.max(0, total - day);
    String d(DateTime t) => DateFormat('d MMM y', context.isAr ? 'ar' : 'en').format(t);
    return DashCard(
      title: context.tr('dash_season_title'),
      icon: Icons.calendar_month_outlined,
      trailing: _Chip(context.tr('dash_day_x', {'x': day, 'y': total}), Tone.good),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 26),
          LayoutBuilder(
            builder: (context, box) {
              final rtl = Directionality.of(context) == TextDirection.rtl;
              final x = box.maxWidth * (rtl ? 1 - p : p);
              return SizedBox(
                height: 34,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 15,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(color: DashC.oliveSoft, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    Positioned(
                      left: rtl ? x : 0,
                      right: rtl ? 0 : box.maxWidth - x,
                      top: 15,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(color: DashC.olive, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    for (final (pos, color) in [(0.0, DashC.olive), (1.0, DashC.sand)])
                      Positioned(
                        left: box.maxWidth * (rtl ? 1 - pos : pos) - 7,
                        top: 10,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: color, width: 3),
                          ),
                        ),
                      ),
                    Positioned(
                      left: (x - 34).clamp(0, box.maxWidth - 68).toDouble(),
                      top: -24,
                      child: Container(
                        width: 68,
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        decoration: BoxDecoration(color: DashC.green, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          context.tr('dash_today'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      ),
                    ),
                    Positioned(
                      left: x - 8,
                      top: 9,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: const BoxDecoration(color: DashC.green, shape: BoxShape.circle),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _when(context.tr('dash_planted'), d(field.seasonStart), DashC.olive)),
              Expanded(child: _when(context.tr('dash_harvest'), d(harvest), DashC.sand, end: true)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('dash_days_left', {'n': left}),
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _when(String label, String date, Color c, {bool end = false}) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
        child: Text(
          label,
          style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12),
        ),
      ),
      const SizedBox(height: 3),
      Text(date, style: const TextStyle(fontSize: 13, color: C.text)),
    ],
  );
}

// ---------------------------------------------------------------------------
// On-request cards
// ---------------------------------------------------------------------------

/// Fertilizer model: runs only when the farmer taps "Check now".
class _FertilizerAsk extends StatefulWidget {
  const _FertilizerAsk({required this.field, required this.reading, required this.irr, this.onMore});
  final Field field;
  final Reading reading;
  final IrrResult? irr;
  final VoidCallback? onMore;
  @override
  State<_FertilizerAsk> createState() => _FertilizerAskState();
}

class _FertilizerAskState extends State<_FertilizerAsk> {
  FertResult? _res;
  bool _busy = false;

  Future<void> _run() async {
    if (widget.irr == null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 450)); // let the spinner show
    final res = analyzeFertilizer(widget.field, widget.reading, widget.irr!);
    if (mounted) setState(() => (_res = res, _busy = false));
  }

  @override
  void didUpdateWidget(_FertilizerAsk old) {
    super.didUpdateWidget(old);
    if (old.reading.ts != widget.reading.ts || old.field.id != widget.field.id) _res = null;
  }

  @override
  Widget build(BuildContext context) {
    final res = _res;
    return _AskCard(
      icon: Icons.science,
      color: DashC.sand,
      soft: DashC.sandSoft,
      title: context.tr('dash_fert_title'),
      question: context.tr('dash_fert_q'),
      busy: _busy,
      onRun: widget.irr == null ? null : _run,
      result: res == null
          ? null
          : res.locked
          ? _AskResult(
              headline: context.tr('water_first'),
              lines: [
                context.tr('fert_why_locked', {'x': f0(widget.reading.moisture)}),
              ],
              tone: Tone.warn,
            )
          : _AskResult(
              headline: context.tr(res.bestKey!),
              lines: [
                if (res.whatKey != null) context.tr(res.whatKey!),
                if (res.factors.isNotEmpty)
                  '${context.tr('dash_because')}: ${[for (final f in res.factors.take(3)) factorLine(context, f)].join(' · ')}',
                for (final n in res.notes) context.tr(n),
                if (res.ranked.length > 1)
                  '${context.tr('dash_other_options')}: ${[for (final (k, p) in res.ranked.skip(1).take(2)) '${context.tr(k)} ${(p * 100).round()}%'].join('، ')}',
                context.tr('dash_conf', {'p': (res.confidence * 100).round()}),
              ],
              tone: Tone.good,
              onWhy:
                  widget.onMore ??
                  () => _whySheet(context, context.tr(res.bestKey!), context.tr('dash_fert_why'), res.factors),
            ),
    );
  }
}

/// Crop model: runs only when the farmer taps "Check now" (before planting).
class _CropAsk extends StatefulWidget {
  const _CropAsk({required this.field, required this.reading, this.annualRain, this.onMore});
  final Field field;
  final Reading reading;
  final double? annualRain;
  final VoidCallback? onMore;
  @override
  State<_CropAsk> createState() => _CropAskState();
}

class _CropAskState extends State<_CropAsk> {
  CropResult? _res;
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    await Models.load();
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final res = analyzeCrop(widget.field, widget.reading, widget.annualRain);
    if (mounted) setState(() => (_res = res, _busy = false));
  }

  @override
  void didUpdateWidget(_CropAsk old) {
    super.didUpdateWidget(old);
    if (old.reading.ts != widget.reading.ts || old.field.id != widget.field.id) _res = null;
  }

  @override
  Widget build(BuildContext context) {
    final res = _res;
    return _AskCard(
      icon: Icons.agriculture,
      color: DashC.green,
      soft: DashC.greenSoft,
      title: context.tr('dash_crop_title'),
      question: context.tr('dash_crop_q'),
      busy: _busy,
      onRun: _run,
      result: res == null
          ? null
          : _AskResult(
              headline: context.tr(res.bestKey),
              lines: [
                for (final (k, p) in _likely(res.ranked)) '${context.tr(k)} · ${(p * 100).round()}%',
                if (res.factors.isNotEmpty)
                  '${context.tr('dash_because')}: ${[for (final f in res.factors.take(3)) factorLine(context, f)].join(' · ')}',
              ],
              tone: Tone.good,
              bars: [for (final (_, p) in _likely(res.ranked)) p],
              onWhy:
                  widget.onMore ??
                  () => _whySheet(context, context.tr(res.bestKey), context.tr('dash_crop_why'), res.factors),
            ),
    );
  }
}

class _AskResult {
  const _AskResult({required this.headline, required this.lines, required this.tone, this.onWhy, this.bars});
  final String headline;
  final List<String> lines;
  final Tone tone;
  final VoidCallback? onWhy;
  final List<double>? bars;
}

class _AskCard extends StatelessWidget {
  const _AskCard({
    required this.icon,
    required this.color,
    required this.soft,
    required this.title,
    required this.question,
    required this.busy,
    required this.onRun,
    required this.result,
  });
  final IconData icon;
  final Color color, soft;
  final String title, question;
  final bool busy;
  final VoidCallback? onRun;
  final _AskResult? result;

  @override
  Widget build(BuildContext context) {
    final res = result;
    return DashCard(
      title: title,
      icon: icon,
      trailing: _Chip(context.tr('dash_on_request_chip'), Tone.neutral),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(question, style: const TextStyle(fontSize: 15, color: C.text)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (res != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(res.headline, style: headStyle(context.isAr, size: 21, color: C.text)),
                    const SizedBox(height: 6),
                    for (final (i, l) in res.lines.indexed) ...[
                      Text(l, style: const TextStyle(fontSize: 14, color: C.text)),
                      if (res.bars != null && i < res.bars!.length)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: res.bars![i],
                              minHeight: 7,
                              color: color,
                              backgroundColor: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: busy
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(6),
                            child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
                          ),
                        )
                      : _PillButton(
                          res == null ? context.tr('dash_check_now') : context.tr('dash_check_again'),
                          onRun,
                          icon: Icons.play_arrow_rounded,
                        ),
                ),
                if (res?.onWhy != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: res!.onWhy,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                    child: Text(context.tr('dash_why')),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// "Why?" sheet (used in the demo, and when no full page is linked)
// ---------------------------------------------------------------------------

void _whySheet(BuildContext context, String title, String why, List<Factor> factors) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: headStyle(context.isAr, size: 24)),
            const SizedBox(height: 8),
            Text(why, style: const TextStyle(fontSize: 15, color: C.text)),
            if (factors.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(context.tr('dash_what_counted'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final f in factors)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Icon(
                        f.weight >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                        size: 18,
                        color: f.weight >= 0 ? DashC.green : DashC.sand,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(factorLine(context, f), style: const TextStyle(fontSize: 14.5))),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// "Nitrogen: 42" style line for a model input, in plain words.
String factorLine(BuildContext context, Factor f) {
  final name = context.tr('dash_f_${f.feature}');
  final label = name == 'dash_f_${f.feature}' ? f.feature : name;
  if (f.feature == 'soil' || f.feature == 'crop') return label;
  final v = (f.feature == 'ph' || f.feature == 'ec' || f.feature == 'om') ? f1(f.value) : f0(f.value);
  return '$label: $v';
}

/// Up to three crops the model gives at least 1 % to.
List<(String, double)> _likely(List<(String, double)> ranked) => [
  for (final e in ranked.take(3))
    if (e.$2 >= 0.01 || identical(e, ranked.first)) e,
];

/// Grows a chart up from zero the first time it is shown.
class _Grow extends StatelessWidget {
  const _Grow({required this.builder});
  final Widget Function(double t) builder;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 1000),
    curve: Curves.easeOutCubic,
    builder: (context, t, _) => builder(t),
  );
}
