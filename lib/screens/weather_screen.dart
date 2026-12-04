import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Icon and label for a WMO weather code (Open-Meteo).
(IconData, String) weatherLook(int code) => switch (code) {
  0 => (Icons.wb_sunny_rounded, 'wx_clear'),
  1 || 2 => (Icons.wb_cloudy_outlined, 'wx_partly'),
  3 => (Icons.cloud_rounded, 'wx_cloudy'),
  45 || 48 => (Icons.foggy, 'wx_fog'),
  >= 51 && <= 67 || >= 80 && <= 82 => (Icons.umbrella_rounded, 'wx_rain'),
  >= 71 && <= 77 || 85 || 86 => (Icons.ac_unit_rounded, 'wx_snow'),
  >= 95 => (Icons.thunderstorm_rounded, 'wx_storm'),
  _ => (Icons.wb_cloudy_outlined, 'wx_partly'),
};

/// Today's weather and the next days for a field, and how it changes the advice.
class WeatherScreen extends StatelessWidget {
  const WeatherScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        FieldScope(
          fieldId: fieldId,
          builder: (context, f, r, w) => WeatherBody(field: f, weather: w),
        ),
      ],
    ),
  );
}

/// The weather page's content (also used by the sample-data preview).
class WeatherBody extends StatelessWidget {
  const WeatherBody({super.key, required this.field, required this.weather});
  final Field field;
  final Weather? weather;

  @override
  Widget build(BuildContext context) {
    final f = field, w = weather;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DisplayTitle(context.tr('weather_word'), null, 32),
        const SizedBox(height: 2),
        Text(f.name, style: const TextStyle(color: C.muted)),
        gap16,
        if (w == null)
          EmptyState(icon: Icons.cloud_off_outlined, title: context.tr('wx_unavailable'))
        else ...[
          _Today(w: w, f: f),
          gap12,
          if (w.rain48h > 25) ...[
            InfoBanner(context.tr('al_rain_b', {'v': f0(w.rain48h)}), tone: Tone.ok, icon: Icons.umbrella),
            gap12,
          ],
          if (w.days.length > 1) _NextDays(days: w.days),
          gap16,
          SectionCard(
            title: context.tr('wx_how_used'),
            child: Text(context.tr('wx_how_used_b'), style: const TextStyle(height: 1.4)),
          ),
          gap8,
          Text(context.tr('wx_source'), style: const TextStyle(color: C.muted, fontSize: 12)),
        ],
      ],
    );
  }
}

class _Today extends StatelessWidget {
  const _Today({required this.w, required this.f});
  final Weather w;
  final Field f;
  @override
  Widget build(BuildContext context) {
    final (icon, label) = weatherLook(w.days.isEmpty ? 0 : w.days.first.code);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3C7A8C), Color(0xFF6FA3B0)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('today_word'),
            style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${w.tMax.round()}°',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 54,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      '${context.tr(label)} · ${context.tr('low_x', {'x': w.tMin.round()})}',
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Icon(icon, size: 72, color: Colors.white.withValues(alpha: 0.95)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Fact(Icons.water_drop_outlined, context.tr('mm_x', {'x': f1(w.rainToday)}), context.tr('rain_word')),
              _Fact(
                Icons.wb_sunny_outlined,
                w.sunHours == null ? '—' : context.tr('h_x', {'x': f1(w.sunHours!)}),
                context.tr('sun_word'),
              ),
              _Fact(Icons.air_rounded, '${w.humidity.round()}%', context.tr('humidity_word')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.value, this.label);
  final IconData icon;
  final String value, label;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Row(
      children: [
        Icon(icon, size: 18, color: Colors.white70),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
              ),
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _NextDays extends StatelessWidget {
  const _NextDays({required this.days});
  final List<DayForecast> days;
  @override
  Widget build(BuildContext context) {
    final lo = days.map((d) => d.tMin).reduce((a, b) => a < b ? a : b);
    final hi = days.map((d) => d.tMax).reduce((a, b) => a > b ? a : b);
    final span = (hi - lo).abs() < 1 ? 1.0 : hi - lo;
    final locale = context.isAr ? 'ar' : 'en';
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('next_days'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          gap8,
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: C.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 74,
                    child: Text(
                      i == 0 ? context.tr('today_word') : DateFormat('EEE', locale).format(days[i].date),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                  Icon(weatherLook(days[i].code).$1, color: C.irrFg, size: 22),
                  SizedBox(
                    width: 58,
                    child: Text(
                      days[i].rain >= 0.1 ? context.tr('mm_x', {'x': f1(days[i].rain)}) : '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: C.irrFg, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text('${days[i].tMin.round()}°', style: const TextStyle(color: C.muted, fontSize: 14)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final start = (days[i].tMin - lo) / span * c.maxWidth;
                        final width = ((days[i].tMax - days[i].tMin) / span * c.maxWidth).clamp(6.0, c.maxWidth);
                        return SizedBox(
                          height: 6,
                          child: Stack(
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEDE8D4),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              PositionedDirectional(
                                start: start,
                                width: width,
                                top: 0,
                                bottom: 0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [C.sand, C.brown]),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${days[i].tMax.round()}°', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
