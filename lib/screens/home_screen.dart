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
import 'dashboard_screen.dart';
import 'edit_field_screen.dart';
import 'fertilizer_screen.dart';
import 'field_info_screen.dart';
import 'irrigation_screen.dart';
import 'pair_device_screen.dart';
import 'shell.dart';
import 'soil_health_screen.dart';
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: field == null ? 124 : 196,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FarmScene(rain: rain, cloudy: cloudy),
            // Weather now and the season, as glass pills over the farm.
            if (field != null)
              PositionedDirectional(
                start: 12,
                end: 12,
                bottom: 12,
                child: Row(
                  children: [
                    Expanded(
                      child: _ScenePill(
                        onTap: onWeather,
                        child: _WeatherBit(weather: weather),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ScenePill(
                        onTap: onSeason,
                        child: _SeasonBit(field: field!),
                      ),
                    ),
                  ],
                ),
              ),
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
                          style: displayStyle(context.isAr, size: 28, color: Colors.white).copyWith(shadows: shadow),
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
    );
  }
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
    _week = widget.history != null ? null : Db.readingsSince(f.id, DateTime.now().subtract(const Duration(days: 7)));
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
        moreCharts: () => _push(const DashboardScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.history != null
      ? _board(widget.history!)
      : StreamBuilder<List<Reading>>(stream: _week, builder: (context, snap) => _board(snap.data ?? const []));
}

/// A frosted pill over the farm scene.
class _ScenePill extends StatelessWidget {
  const _ScenePill({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.88),
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.fromLTRB(10, 8, 10, 8), child: child),
    ),
  );
}

class _WeatherBit extends StatelessWidget {
  const _WeatherBit({this.weather});
  final Weather? weather;
  @override
  Widget build(BuildContext context) {
    final w = weather;
    if (w == null) {
      return Row(
        children: [
          const Icon(Icons.cloud_queue_rounded, color: C.irrFg, size: 22),
          const SizedBox(width: 6),
          Expanded(
            child: Text(context.tr('weather_word'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      );
    }
    final (icon, label) = weatherLook(w.days.isEmpty ? 0 : w.days.first.code);
    return Row(
      children: [
        Icon(icon, color: C.irrFg, size: 26),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${f0(w.tMax)}° / ${f0(w.tMin)}°',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: C.text),
              ),
              Text(
                w.rain48h >= 1 ? context.tr('rain_mm', {'r': f1(w.rain48h)}) : context.tr(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: C.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeasonBit extends StatelessWidget {
  const _SeasonBit({required this.field});
  final Field field;
  @override
  Widget build(BuildContext context) {
    final f = field;
    final t = (f.seasonDay / f.seasonDays).clamp(0.0, 1.0);
    return Row(
      children: [
        CropAvatar(f.crop, size: 30, ring: Colors.transparent),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('mg_day_x', {'d': f.seasonDay, 'n': f.seasonDays}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: C.text),
              ),
              const SizedBox(height: 4),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: t),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 5,
                    color: C.lime,
                    backgroundColor: const Color(0x22475835),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
