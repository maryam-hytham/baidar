import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/reference.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/speech.dart';
import '../services/thingspeak.dart';
import '../services/weather.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/anim.dart';
import '../widgets/common.dart';
import '../widgets/farm_dashboard.dart';
import '../widgets/farm_scene.dart';
import '../widgets/reference_table.dart';
import 'add_field_screen.dart';
import 'alerts_screen.dart';
import 'crop_screen.dart';
import 'edit_field_screen.dart';
import 'fertilizer_screen.dart';
import 'field_info_screen.dart';
import 'fields_screen.dart' show confirm;
import 'irrigation_screen.dart';
import 'pair_device_screen.dart';
import 'shell.dart';
import 'soil_health_screen.dart';
import 'trends_screen.dart';
import 'weather_screen.dart';

/// Home: what the farmer should do today on the selected field.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _fields = Db.fields();
  final _devices = Db.devices();
  Field? _shownField;
  Device? _shownDevice;

  /// Pull to refresh: fetch the newest readings of the shown field's station now.
  Future<void> _refresh() async {
    final f = _shownField, d = _shownDevice;
    try {
      if (f != null && d != null && d.isThingSpeak) await ThingSpeak.sync(f, d);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_network'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedId = context.select<AppState, String?>((a) => a.selectedFieldId);
    return Scaffold(
      body: PageBody(
        onMenu: () => openMenu(context),
        onRefresh: _refresh,
        children: [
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
                      const _Greeting(),
                      const SizedBox(height: 20),
                      EmptyState(
                        icon: Icons.add_location_alt_outlined,
                        photo: 'assets/photos/sprout.jpg',
                        title: context.tr('no_fields_title'),
                        body: context.tr('no_fields_sub'),
                        action: FilledButton.icon(
                          onPressed: () =>
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const AddFieldScreen())),
                          icon: const Icon(Icons.add),
                          label: Text(context.tr('add_field')),
                        ),
                      ),
                    ],
                  );
                }
                final field = fields.firstWhere((f) => f.id == selectedId, orElse: () => fields.first);
                final devices = dSnap.data ?? const <Device>[];
                return FieldScope(
                  fieldId: field.id,
                  builder: (context, f, r, w) {
                    _shownField = f;
                    _shownDevice = devices.where((d) => d.id == f.deviceId).firstOrNull;
                    return HomeContent(field: f, reading: r, weather: w, fields: fields, devices: devices);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class HomeContent extends StatelessWidget {
  const HomeContent({
    super.key,
    required this.field,
    required this.reading,
    required this.weather,
    required this.fields,
    required this.devices,
    this.history,
  });

  final Field field;
  final Reading? reading;
  final Weather? weather;
  final List<Field> fields;
  final List<Device> devices;

  /// The last 7 days of readings (sample data in the preview); null = read them from the database.
  final List<Reading>? history;

  void _push(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Alerts already turned into the watering and fertilizer tasks are not repeated.
  static const _shownElsewhere = {
    'al_irr_urgent_t',
    'al_irr_medium_t',
    'al_irr_low_t',
    'al_irr_none_t',
    'al_fert_ready_t',
    'al_fert_locked_t',
  };

  static IconData _iconFor(String titleKey) => switch (titleKey) {
    final k when k.startsWith('al_low_') => Icons.compost_rounded,
    'al_heat_t' => Icons.thermostat_rounded,
    'al_cold_t' => Icons.ac_unit_rounded,
    'al_humid_t' => Icons.water_rounded,
    'al_dry_t' => Icons.air_rounded,
    'al_rain_t' => Icons.umbrella_rounded,
    'al_old_crop_t' => Icons.edit_note_rounded,
    'al_no_device_t' => Icons.qr_code_scanner_rounded,
    _ => Icons.sensors_off_rounded,
  };

  Widget? _pageFor(AlertTarget t) => switch (t) {
    AlertTarget.irrigation => IrrigationScreen(fieldId: field.id),
    AlertTarget.fertilizer => FertilizerScreen(fieldId: field.id),
    AlertTarget.pair => PairDeviceScreen(fieldId: field.id),
    AlertTarget.editField => EditFieldScreen(field: field),
    AlertTarget.none => null,
  };

  static Map<String, Object?> _plainArgs(BuildContext context, AppAlert a) => {
    for (final e in a.args.entries)
      e.key: switch (e.value) {
        final DateTime t => timeAgo(context, t),
        final String s when e.key == 'f' => context.tr(s),
        final v => v,
      },
  };

  /// Today's alerts, most urgent first: watering, fertilizer, then every other warning.
  List<_HomeAlert> _alerts(BuildContext context, Analysis? a, List<AppAlert> warnings) {
    final out = <_HomeAlert>[];
    if (a != null) {
      final lvl = a.irr.level;
      out.add(
        _HomeAlert(
          'irr',
          lvl == IrrLevel.none ? Icons.water_drop_outlined : Icons.water_drop_rounded,
          lvl.tone,
          context.tr('al_irr_${lvl.name}_t', {'m': f0(reading!.moisture)}),
          context.tr(lvl.whenKey),
          onTap: () => _push(context, IrrigationScreen(fieldId: field.id)),
          info: lvl == IrrLevel.none,
        ),
      );
      final fert = a.fert;
      out.add(
        fert.locked
            ? _HomeAlert(
                'fert',
                Icons.hourglass_bottom_rounded,
                Tone.warn,
                context.tr('al_fert_locked_t'),
                context.tr('water_first'),
                onTap: () => _push(context, FertilizerScreen(fieldId: field.id)),
              )
            : _HomeAlert(
                'fert',
                Icons.spa_rounded,
                Tone.good,
                context.tr('task_fert', {'f': context.tr(fert.bestKey!)}),
                context.tr(confKey(fert.confidence)),
                onTap: () => _push(context, FertilizerScreen(fieldId: field.id)),
              ),
      );
    }
    for (final w in warnings) {
      final args = _plainArgs(context, w);
      final page = _pageFor(w.target);
      out.add(
        _HomeAlert(
          w.titleKey,
          _iconFor(w.titleKey),
          w.tone,
          context.tr(w.titleKey, args),
          context.tr(w.bodyKey, args),
          onTap: page == null ? () => openNotifications(context) : () => _push(context, page),
        ),
      );
    }
    // Most urgent first; "nothing to do" rows last. Ties keep their order.
    int rank(_HomeAlert t) => t.info ? 9 : (t.tone == Tone.bad ? 0 : (t.tone == Tone.warn ? 1 : 2));
    final indexed = out.indexed.toList()
      ..sort((x, y) {
        final c = rank(x.$2).compareTo(rank(y.$2));
        return c != 0 ? c : x.$1.compareTo(y.$1);
      });
    return [for (final e in indexed) e.$2];
  }

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final device = devices.where((d) => d.id == field.deviceId).firstOrNull;
    final hasDevice = field.deviceId != null;
    final a = r == null ? null : analyze(field, r, weather);
    final warnings = alertsFor(
      field,
      r,
      device,
      weather,
    ).where((x) => x.warning && !_shownElsewhere.contains(x.titleKey)).toList();
    final all = r == null ? const <_HomeAlert>[] : _alerts(context, a, warnings);
    final raining = (weather?.rainToday ?? 0) >= 1;

    // Read-aloud: the field, then today's alerts in order.
    final spoken = a == null ? null : [field.name, context.tr('today_alerts'), for (final t in all) t.title].join('. ');
    var step = 0;
    Widget enter(Widget child) => FadeSlideIn(
      delay: Duration(milliseconds: 70 * step++),
      child: child,
    );

    // Order: what to do today first, then which field, then today's numbers. One phone screen.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        enter(
          _Greeting(
            speech: spoken,
            rain: raining,
            cloudy: (weather?.days.firstOrNull?.code ?? 0) >= 3,
            field: field,
            weather: weather,
            onWeather: () => _push(context, WeatherScreen(fieldId: field.id)),
            onSeason: () => _push(context, FieldInfoScreen(fieldId: field.id)),
          ),
        ),
        gap12,
        if (fields.length > 1) ...[
          enter(_FieldChips(fields: fields, selectedId: field.id, onAdd: () => _push(context, const AddFieldScreen()))),
          gap12,
        ],
        if (hasDevice || r != null) ...[enter(_DeviceBar(field: field, device: device)), gap12],

        // ---------- No data yet ----------
        if (r == null && !hasDevice)
          EmptyState(
            icon: Icons.sensors_off_outlined,
            title: context.tr('no_device_title'),
            body: context.tr('no_device_sub'),
            action: FilledButton.icon(
              onPressed: () => _push(context, PairDeviceScreen(fieldId: field.id)),
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(context.tr('pair_a_device')),
            ),
          )
        else if (r == null)
          EmptyState(
            icon: Icons.hourglass_top_rounded,
            title: context.tr('waiting_title'),
            body: context.tr('waiting_sub'),
            action: device != null && !device.isThingSpeak
                ? OutlinedButton.icon(
                    onPressed: () => Db.sendTestReading(field.id),
                    icon: const Icon(Icons.science_outlined),
                    label: Text(context.tr('send_test_reading')),
                  )
                : null,
          ),

        // ---------- 3. The dashboard: live models, then the ones run on request ----------
        if (r != null) enter(_LiveDashboard(field: field, reading: r, weather: weather, history: history)),
      ],
    );
  }
}

class _HomeAlert {
  const _HomeAlert(this.id, this.icon, this.tone, this.title, this.sub, {this.onTap, this.info = false});
  final String id;
  final IconData icon;
  final Tone tone;
  final String title;
  final String? sub;
  final VoidCallback? onTap;

  /// "Nothing needed" rows: shown with a green tick, nothing to tick off.
  final bool info;
}

/// Today's date, then "Good morning".
class _Greeting extends StatelessWidget {
  const _Greeting({
    this.speech,
    this.rain = false,
    this.cloudy = false,
    this.field,
    this.weather,
    this.onWeather,
    this.onSeason,
  });
  final Field? field;
  final Weather? weather;
  final VoidCallback? onWeather, onSeason;

  /// Today's advice as one paragraph to read aloud; null hides the button.
  final String? speech;

  /// Today's weather, drawn in the little farm behind the greeting.
  final bool rain, cloudy;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final key = now.hour < 12
        ? 'good_morning'
        : now.hour < 18
        ? 'good_afternoon'
        : 'good_evening';
    const shadow = [Shadow(color: Color(0x66000000), blurRadius: 8)];
    final f = field;
    final growth = f == null ? 0.6 : (f.seasonDay / f.seasonDays).clamp(0.0, 1.0);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Color(0x162A2E22), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FarmScene(rain: rain, cloudy: cloudy, growth: growth),
                // A soft shade behind the text so it reads on every sky.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.centerStart,
                      end: AlignmentDirectional.centerEnd,
                      colors: [Color(0x8C2A2E22), Color(0x002A2E22)],
                      stops: [0, 0.75],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat(
                                context.isAr ? 'EEEE، d MMMM' : 'EEEE, d MMMM',
                                context.isAr ? 'ar' : 'en',
                              ).format(now),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                shadows: shadow,
                              ),
                            ),
                            Text(
                              context.tr(key),
                              style: displayStyle(
                                context.isAr,
                                size: 28,
                                color: Colors.white,
                              ).copyWith(shadows: shadow),
                            ),
                            Text(
                              context.tr('baidar_line'),
                              style: const TextStyle(color: Colors.white, fontSize: 13, shadows: shadow),
                            ),
                          ],
                        ),
                      ),
                      if (speech != null) _ListenButton(text: speech!),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Weather and season, under the scene in the same card.
          if (f != null)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: onWeather,
                      child: _WeatherPanel(weather: weather),
                    ),
                  ),
                  const VerticalDivider(width: 1, thickness: 1, indent: 14, endIndent: 14, color: Color(0xFFEFEBDD)),
                  Expanded(
                    child: InkWell(
                      onTap: onSeason,
                      child: _SeasonPanel(field: f),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Today's weather: a moving icon, the high and low, and the next three days.
class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel({this.weather});
  final Weather? weather;
  @override
  Widget build(BuildContext context) {
    final w = weather;
    final today = w?.days.firstOrNull;
    final kind = _wxKind(today?.code ?? 0, (w?.rainToday ?? 0) >= 1);
    final next = w == null ? const <DayForecast>[] : w.days.skip(1).take(3).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('wx_today'),
            style: const TextStyle(fontSize: 12, color: C.muted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              WxIcon(kind: kind, size: 44),
              const SizedBox(width: 8),
              Expanded(
                child: w == null
                    ? Text(context.tr('weather_word'), style: const TextStyle(fontWeight: FontWeight.w700))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${f0(w.tMax)}°',
                                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: C.text),
                                ),
                                TextSpan(
                                  text: '  ${f0(w.tMin)}°',
                                  style: const TextStyle(fontSize: 15, color: C.muted, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            w.rain48h >= 1
                                ? context.tr('rain_mm', {'r': f1(w.rain48h)})
                                : context.tr(weatherLook(today?.code ?? 0).$2),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: C.muted),
                          ),
                        ],
                      ),
              ),
            ],
          ),
          if (next.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final d in next)
                  Column(
                    children: [
                      Text(
                        DateFormat.E(context.isAr ? 'ar' : 'en').format(d.date),
                        style: const TextStyle(fontSize: 11, color: C.muted),
                      ),
                      Icon(weatherLook(d.code).$1, size: 18, color: C.irrFg),
                      Text('${f0(d.tMax)}°', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The season: a ring filling up to today, the crop's stage and the days left to harvest.
class _SeasonPanel extends StatelessWidget {
  const _SeasonPanel({required this.field});
  final Field field;
  @override
  Widget build(BuildContext context) {
    final f = field;
    final t = (f.seasonDay / f.seasonDays).clamp(0.0, 1.0);
    final left = (f.seasonDays - f.seasonDay).clamp(0, f.seasonDays);
    final stage = t < 0.15
        ? 'stage_sprout'
        : t < 0.45
        ? 'stage_grow'
        : t < 0.75
        ? 'stage_flower'
        : t < 1
        ? 'stage_ripen'
        : 'stage_harvest';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${context.tr('season_word')} · ${context.tr('crop_${f.crop}')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: C.muted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: t),
                duration: const Duration(milliseconds: 1400),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => SizedBox(
                  width: 58,
                  height: 58,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: v,
                          strokeWidth: 6,
                          strokeCap: StrokeCap.round,
                          color: C.lime,
                          backgroundColor: C.cropBg,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${(v * f.seasonDays).round().clamp(1, f.seasonDays)}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1),
                          ),
                          Text(context.tr('days_word'), style: const TextStyle(fontSize: 9.5, color: C.muted)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(stage),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: C.olive),
                    ),
                    Text(
                      left == 0 ? context.tr('harvest_now') : context.tr('harvest_in', {'n': left}),
                      style: const TextStyle(fontSize: 12.5, color: C.text),
                    ),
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

enum WxKind { sun, moon, cloud, rain }

WxKind _wxKind(int code, bool raining) {
  final night = DateTime.now().hour >= 19 || DateTime.now().hour < 5;
  if (raining || (code >= 51 && code <= 99)) return WxKind.rain;
  if (code >= 2) return WxKind.cloud;
  return night ? WxKind.moon : WxKind.sun;
}

/// A small moving weather icon: the sun's rays turn, a cloud floats, rain falls.
class WxIcon extends StatefulWidget {
  const WxIcon({super.key, required this.kind, this.size = 44});
  final WxKind kind;
  final double size;
  @override
  State<WxIcon> createState() => _WxIconState();
}

class _WxIconState extends State<WxIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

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
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: CustomPaint(painter: _WxPainter(_c, widget.kind)),
  );
}

class _WxPainter extends CustomPainter {
  _WxPainter(this.a, this.kind) : super(repaint: a);
  final Animation<double> a;
  final WxKind kind;

  void _cloud(Canvas c, Offset o, double s, Color col) {
    final p = Paint()..color = col;
    c.drawCircle(o + Offset(-s * 0.32, s * 0.06), s * 0.24, p);
    c.drawCircle(o + Offset(0, -s * 0.08), s * 0.32, p);
    c.drawCircle(o + Offset(s * 0.34, s * 0.08), s * 0.22, p);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o.dx - s * 0.55, o.dy + s * 0.02, s * 1.1, s * 0.3),
        Radius.circular(s * 0.15),
      ),
      p,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = a.value;
    final s = size.width;
    final ctr = Offset(s / 2, s / 2);
    switch (kind) {
      case WxKind.sun:
        final ray = Paint()
          ..color = const Color(0xFFF2B33D)
          ..strokeWidth = s * 0.06
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 8; i++) {
          final ang = 2 * math.pi * (i / 8 + t / 4);
          final pulse = 1 + 0.08 * math.sin(2 * math.pi * t * 2 + i);
          canvas.drawLine(
            ctr + Offset(math.cos(ang), math.sin(ang)) * s * 0.3,
            ctr + Offset(math.cos(ang), math.sin(ang)) * s * 0.44 * pulse,
            ray,
          );
        }
        canvas.drawCircle(ctr, s * 0.22, Paint()..color = const Color(0xFFF6C453));
      case WxKind.moon:
        canvas.drawCircle(ctr, s * 0.3, Paint()..color = const Color(0xFFF3E3A8));
        canvas.drawCircle(ctr + Offset(s * 0.14, -s * 0.1), s * 0.26, Paint()..color = Colors.white);
        final tw = 0.5 + 0.5 * math.sin(2 * math.pi * t * 2);
        canvas.drawCircle(Offset(s * 0.82, s * 0.2), s * 0.035 * (0.6 + tw), Paint()..color = const Color(0xFFE0C36A));
      case WxKind.cloud:
        canvas.drawCircle(Offset(s * 0.66, s * 0.34), s * 0.18, Paint()..color = const Color(0xFFF6C453));
        _cloud(
          canvas,
          Offset(s * 0.46 + math.sin(2 * math.pi * t) * s * 0.05, s * 0.55),
          s * 0.62,
          const Color(0xFFB9C7CF),
        );
      case WxKind.rain:
        _cloud(canvas, Offset(s / 2, s * 0.38), s * 0.66, const Color(0xFF9FB0BA));
        final drop = Paint()
          ..color = const Color(0xFF3C7A8C)
          ..strokeWidth = s * 0.045
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 4; i++) {
          final y = ((t * 3 + i * 0.27) % 1);
          final x = s * (0.26 + i * 0.16);
          canvas.drawLine(Offset(x, s * (0.62 + y * 0.3)), Offset(x - s * 0.03, s * (0.7 + y * 0.3)), drop);
        }
    }
  }

  @override
  bool shouldRepaint(_WxPainter o) => o.kind != kind;
}

/// "Listen": reads today's advice aloud; tap again to stop.
class _ListenButton extends StatefulWidget {
  const _ListenButton({required this.text});
  final String text;
  @override
  State<_ListenButton> createState() => _ListenButtonState();
}

class _ListenButtonState extends State<_ListenButton> {
  bool _on = false;

  Future<void> _toggle() async {
    if (_on) {
      await Speech.stop();
      if (mounted) setState(() => _on = false);
      return;
    }
    setState(() => _on = true);
    final ok = await Speech.say(widget.text, ar: context.isAr);
    if (!mounted) return;
    if (!ok) {
      setState(() => _on = false);
      toast(context, context.tr('no_voice'));
    } else {
      // Reset the button after a reasonable reading time.
      Future<void>.delayed(Duration(milliseconds: 400 + widget.text.length * 75), () {
        if (mounted) setState(() => _on = false);
      });
    }
  }

  @override
  void dispose() {
    Speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Material(
      color: _on ? C.olive : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: _on ? C.olive : C.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: _toggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_on ? Icons.stop_rounded : Icons.volume_up_rounded, size: 18, color: _on ? Colors.white : C.olive),
              const SizedBox(width: 6),
              Text(
                context.tr(_on ? 'stop_word' : 'listen_word'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: _on ? Colors.white : C.olive),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One pill per field to switch quickly, plus "add".
class _FieldChips extends StatelessWidget {
  const _FieldChips({required this.fields, required this.selectedId, required this.onAdd});
  final List<Field> fields;
  final String selectedId;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final f in fields) ...[
          Pill(
            label: f.name,
            icon: Icons.grass,
            selected: f.id == selectedId,
            onTap: () => context.read<AppState>().selectField(f.id),
          ),
          const SizedBox(width: 8),
        ],
        Pill(label: context.tr('add_field'), icon: Icons.add, dashed: true, onTap: onAdd),
      ],
    ),
  );
}

class ReadingsScreen extends StatelessWidget {
  const ReadingsScreen({super.key, required this.fieldId});
  final String fieldId;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        FieldScope(
          fieldId: fieldId,
          builder: (context, f, r, w) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DisplayTitle(context.tr('latest_readings'), null, 32),
              const SizedBox(height: 4),
              Text(f.name, style: const TextStyle(color: C.muted)),
              gap16,
              if (r == null)
                EmptyState(icon: Icons.sensors_off_outlined, title: context.tr('waiting_title'))
              else ...[
                SourceLine(r),
                gap12,
                ReadingsOverview(rows: refRows(fertSpecs, r), time: r.ts),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Streams the last 7 days of readings for the charts and hands them to the dashboard.
class _LiveDashboard extends StatefulWidget {
  const _LiveDashboard({required this.field, required this.reading, required this.weather, this.history});
  final Field field;
  final Reading reading;
  final Weather? weather;

  /// Sample readings (preview); null = read them from the database.
  final List<Reading>? history;
  @override
  State<_LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<_LiveDashboard> {
  Stream<List<Reading>>? _week;
  double? _rain;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_LiveDashboard old) {
    super.didUpdateWidget(old);
    if (old.field.id != widget.field.id) _load();
  }

  void _load() {
    final f = widget.field;
    // The week before the newest reading, so a device that went quiet still shows its last week.
    _week = widget.history != null ? null : Db.readingsSince(f.id, widget.reading.ts.subtract(const Duration(days: 7)));
    _rain = null;
    WeatherService.annualRain(f.lat, f.lng).then((v) {
      if (mounted && f.id == widget.field.id) setState(() => _rain = v);
    });
  }

  void _push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Widget _board(List<Reading> history) {
    final id = widget.field.id;
    return FarmDashboard(
      field: widget.field,
      reading: widget.reading,
      history: history,
      weather: widget.weather,
      annualRain: _rain,
      links: DashLinks(
        soil: () => _push(SoilHealthScreen(fieldId: id)),
        water: () => _push(IrrigationScreen(fieldId: id)),
        fertilizer: () => _push(FertilizerScreen(fieldId: id)),
        crop: () => _push(CropScreen(fieldId: id)),
        weather: () => _push(WeatherScreen(fieldId: id)),
        readings: () => _push(ReadingsScreen(fieldId: id)),
        moreCharts: () => _push(TrendsScreen(fieldId: id, fieldName: widget.field.name, until: widget.reading.ts)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.history != null
      ? _board(widget.history!)
      : StreamBuilder<List<Reading>>(stream: _week, builder: (context, snap) => _board(snap.data ?? const []));
}

void _go(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

/// The field's device at a glance: online or not, when it last sent, and pair / unpair from a sheet.
class _DeviceBar extends StatelessWidget {
  const _DeviceBar({required this.field, required this.device});
  final Field field;
  final Device? device;

  void _sheet(BuildContext context, Device d) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _DeviceIcon(online: d.online, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.id, style: headStyle(context.isAr, size: 20)),
                      Text(
                        '${context.tr(d.online ? 'device_online' : 'device_offline')} · ${context.tr('device_seen', {'t': timeAgo(context, d.lastSeen)})}',
                        style: const TextStyle(color: C.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (!d.isThingSpeak)
              ListTile(
                leading: const Icon(Icons.science_outlined, color: C.olive),
                title: Text(context.tr('send_test_reading')),
                onTap: () async {
                  Navigator.pop(sheet);
                  await Db.sendTestReading(field.id);
                  if (context.mounted) toast(context, context.tr('test_sent'));
                },
              ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner_rounded, color: C.olive),
              title: Text(context.tr('device_other')),
              onTap: () {
                Navigator.pop(sheet);
                _go(context, PairDeviceScreen(fieldId: field.id));
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_off_rounded, color: DashC.bad),
              title: Text(context.tr('unpair'), style: const TextStyle(color: DashC.bad)),
              onTap: () async {
                Navigator.pop(sheet);
                if (!await confirm(context, context.tr('unpair_q'), context.tr('unpair'))) return;
                try {
                  await Db.unpairDevice(d);
                } catch (_) {
                  if (context.mounted) toast(context, context.tr('err_generic'));
                }
              },
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = device;
    final none = field.deviceId == null;
    final online = d?.online ?? false;
    final tint = none ? C.cropBg : (online ? DashC.greenSoft : DashC.warnSoft);
    return Material(
      color: tint,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: none || d == null ? () => _go(context, PairDeviceScreen(fieldId: field.id)) : () => _sheet(context, d),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              _DeviceIcon(online: online, none: none),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      none
                          ? context.tr('device_bar_none')
                          : '${field.deviceId} · ${context.tr(online ? 'device_online' : 'device_offline')}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (!none && d?.lastSeen != null)
                      Text(
                        context.tr('device_seen', {'t': timeAgo(context, d!.lastSeen)}),
                        style: const TextStyle(fontSize: 12.5, color: C.muted),
                      ),
                  ],
                ),
              ),
              if (none)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => _go(context, PairDeviceScreen(fieldId: field.id)),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: Text(context.tr('device_bar_pair')),
                )
              else
                const Icon(Icons.tune_rounded, color: C.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round device badge with a pulsing ring while it is online.
class _DeviceIcon extends StatefulWidget {
  const _DeviceIcon({required this.online, this.none = false, this.size = 40});
  final bool online, none;
  final double size;
  @override
  State<_DeviceIcon> createState() => _DeviceIconState();
}

class _DeviceIconState extends State<_DeviceIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.online && !reduceMotion(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.none ? C.olive : (widget.online ? DashC.green : DashC.warn);
    final s = widget.size;
    return SizedBox.square(
      dimension: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            if (widget.online)
              Container(
                width: s * (0.7 + 0.3 * _c.value),
                height: s * (0.7 + 0.3 * _c.value),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: col.withValues(alpha: 0.25 * (1 - _c.value)),
                ),
              ),
            child!,
          ],
        ),
        child: Container(
          width: s * 0.72,
          height: s * 0.72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: col, width: 1.6),
          ),
          child: Icon(
            widget.none ? Icons.sensors_rounded : (widget.online ? Icons.sensors_rounded : Icons.sensors_off_rounded),
            color: col,
            size: s * 0.38,
          ),
        ),
      ),
    );
  }
}
