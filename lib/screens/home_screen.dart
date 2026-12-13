import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/thingspeak.dart';
import '../services/weather.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/growing_plant.dart';
import 'add_field_screen.dart';
import 'alerts_screen.dart';
import 'pair_device_screen.dart';
import 'shell.dart';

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
          const _HomeBanner(),
          const SizedBox(height: 14),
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
                        image: 'assets/home/seedling.jpg',
                        icon: Icons.add_location_alt_outlined,
                        title: context.tr('no_fields_title'),
                        body: context.tr('no_fields_sub'),
                        action: FilledButton(
                          onPressed: () =>
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const AddFieldScreen())),
                          child: Text(context.tr('add_field')),
                        ),
                      ),
                      gap12,
                      const _Steps(),
                      gap12,
                      OutlinedButton.icon(
                        onPressed: () => context.read<AppState>().setTab(2),
                        icon: const Icon(Icons.edit_note_outlined),
                        label: Text(context.tr('try_manual')),
                      ),
                      const SizedBox(height: 24),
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

/// Three plain steps for a new user.
class _Steps extends StatelessWidget {
  const _Steps();
  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 1; i <= 3; i++) ...[
          if (i > 1) gap12,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: C.olive,
                child: Text('$i', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('step_${i}_t'), style: headStyle(context.isAr, size: 20)),
                    Text(context.tr('step_${i}_b'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

/// The landscape picture at the top of Home (sun, clouds and a field with rows of crops).
class _HomeBanner extends StatelessWidget {
  const _HomeBanner();
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: SizedBox(
      height: 120,
      width: double.infinity,
      child: Image.asset(
        'assets/home/banner.png',
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => const SizedBox.shrink(),
      ),
    ),
  );
}

class HomeContent extends StatelessWidget {
  const HomeContent({
    super.key,
    required this.field,
    required this.reading,
    required this.weather,
    required this.fields,
    required this.devices,
  });

  final Field field;
  final Reading? reading;
  final Weather? weather;
  final List<Field> fields;
  final List<Device> devices;

  void _push(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Alerts already shown elsewhere (the AI readings on the Dashboard) are not repeated in the attention banner.
  static const _shownElsewhere = {
    'al_irr_urgent_t',
    'al_irr_medium_t',
    'al_irr_low_t',
    'al_irr_none_t',
    'al_fert_ready_t',
    'al_fert_locked_t',
  };

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final device = devices.where((d) => d.id == field.deviceId).firstOrNull;
    final hasDevice = field.deviceId != null;
    final stale = r != null && !r.fresh && !r.manual; // the device went quiet
    final warnings = alertsFor(
      field,
      r,
      device,
      weather,
    ).where((x) => x.warning && !_shownElsewhere.contains(x.titleKey)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DisplayTitle(context.tr('hi'), field.name),
        const SizedBox(height: 10),
        _StatusLine(field: field, device: device, reading: r),
        gap12,
        if (fields.length > 1) ...[
          _FieldChips(fields: fields, selectedId: field.id, onAdd: () => _push(context, const AddFieldScreen())),
          gap12,
        ],

        // ---------- Alerts summary (full list on the notifications page) ----------
        if (r != null || hasDevice) ...[_AttentionBanner(warnings: warnings), gap12],

        // ---------- No data yet ----------
        if (r == null && !hasDevice)
          EmptyState(
            icon: Icons.sensors_off_outlined,
            title: context.tr('no_device_title'),
            body: context.tr('no_device_sub'),
            action: FilledButton(
              onPressed: () => _push(context, PairDeviceScreen(fieldId: field.id)),
              child: Text(context.tr('pair_a_device')),
            ),
          )
        else if (r == null)
          EmptyState(
            icon: Icons.hourglass_top_rounded,
            title: context.tr('waiting_title'),
            body: context.tr('waiting_sub'),
            action: device != null && !device.isThingSpeak
                ? OutlinedButton(
                    onPressed: () => Db.sendTestReading(field.id),
                    child: Text(context.tr('send_test_reading')),
                  )
                : null,
          ),
        if (r == null) gap12,

        if (stale) ...[
          InfoBanner(
            context.tr('offline_banner', {'d': fmtDate(context, r.ts), 't': timeAgo(context, r.ts)}),
            tone: Tone.ok,
          ),
          gap12,
        ],

        // ---------- The plant: grows with the season, reacts to the field ----------
        _PlantCard(field: field, reading: r, weather: weather),
        gap12,

        // ---------- Weather ----------
        if (weather != null) ...[_WeatherCard(weather: weather!), gap12],

        // ---------- Your field right now ----------
        if (r != null) ...[
          Text(context.tr('home_now'), style: headStyle(context.isAr, size: 26)),
          gap12,
          _ReadingTiles(reading: r),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Device state as a coloured pill, then the last reading time.
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.field, required this.device, required this.reading});
  final Field field;
  final Device? device;
  final Reading? reading;

  @override
  Widget build(BuildContext context) {
    final (key, tone) = field.deviceId == null
        ? ('no_device', Tone.neutral)
        : ((device?.online ?? false) ? ('device_online', Tone.good) : ('device_offline', Tone.warn));
    return Row(
      children: [
        StatusChip(context.tr(key), tone),
        const SizedBox(width: 10),
        if (reading != null)
          Expanded(
            child: Text(
              context.tr('last_reading_ago', {'t': timeAgo(context, reading!.ts)}),
              style: const TextStyle(color: C.muted, fontSize: 15),
            ),
          ),
      ],
    );
  }
}

/// Sky-coloured card: the growing plant, the day of the season, and one plain sentence about the field.
class _PlantCard extends StatelessWidget {
  const _PlantCard({required this.field, required this.reading, required this.weather});
  final Field field;
  final Reading? reading;
  final Weather? weather;

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final a = r == null ? null : analyze(field, r, weather);
    final soil = (r != null && Models.soilHealth != null) ? analyzeSoilHealth(r) : null;
    final score = soil?.score;
    final health = score != null ? score / 100 : (soil == null ? 0.85 : (soil.cls == SoilClass.healthy ? 0.9 : 0.55));
    final thirsty = a != null && (a.irr.level == IrrLevel.urgent || a.irr.level == IrrLevel.medium);
    final progress = (field.seasonDay / field.seasonDays).clamp(0.0, 1.0).toDouble();
    final (msgKey, tone) = r == null
        ? ('plant_nodata', Tone.neutral)
        : thirsty
        ? ('plant_thirsty', Tone.warn)
        : (health < 0.55 ? ('plant_care', Tone.ok) : ('plant_ok', Tone.good));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 18, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFCFE8F7), Color(0xFFE6F3D6)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Row(
        children: [
          GrowingPlant(progress: progress, health: health, thirsty: thirsty, size: 140),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('season_progress'), style: const TextStyle(color: C.muted, fontSize: 14)),
                Text(
                  context.tr('day_x_of_y', {'x': field.seasonDay, 'y': field.seasonDays}),
                  style: headStyle(context.isAr, size: 26),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 12,
                    color: C.lime,
                    backgroundColor: Colors.white70,
                  ),
                ),
                const SizedBox(height: 12),
                StatusChip(context.tr(msgKey), tone),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's weather on a sky-coloured card: sunny, rainy or cloudy.
class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.weather});
  final Weather weather;

  @override
  Widget build(BuildContext context) {
    final rainy = weather.rain48h > 5;
    final sunny = !rainy && (weather.sunHours ?? 0) >= 6;
    final colors = rainy
        ? const [Color(0xFFCFE6F5), Color(0xFFA9CDE8)]
        : (sunny ? const [Color(0xFFFFE9A8), Color(0xFFFFC96E)] : const [Color(0xFFE6EEF3), Color(0xFFCBD9E3)]);
    final icon = rainy ? Icons.umbrella_outlined : (sunny ? Icons.wb_sunny_outlined : Icons.cloud_outlined);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Row(
        children: [
          Icon(icon, size: 52, color: C.text),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('weather_today'), style: const TextStyle(color: C.text, fontSize: 14)),
                Text('${f0(weather.tMax)}° / ${f0(weather.tMin)}°', style: headStyle(context.isAr, size: 30)),
                Text(
                  context.tr('w_kpi_sub', {
                    'r': f1(weather.rainToday),
                    's': weather.sunHours == null ? '—' : f1(weather.sunHours!),
                  }),
                  style: const TextStyle(color: C.text, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The main readings as coloured tiles with big numbers.
class _ReadingTiles extends StatelessWidget {
  const _ReadingTiles({required this.reading});
  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final m = moistureLevel(r);
    final tiles = <Widget>[
      _tile(context, Icons.water_drop_outlined, const Color(0xFFD9E8F1), const Color(0xFF2A7BA9), context.tr('r_moisture'),
          '${f0(r.moisture)}%', chip: StatusChip(context.tr(m.$1), m.$2)),
      _tile(context, Icons.thermostat, const Color(0xFFFDE9D2), const Color(0xFFE08A2B), context.tr('r_temp'), '${f0(r.temp)}°C'),
      _tile(context, Icons.cloud_outlined, const Color(0xFFDDF0EE), const Color(0xFF2A9D8F), context.tr('r_humidity'),
          '${f0(r.humidity)}%'),
      _tile(context, Icons.science_outlined, const Color(0xFFEDE3F4), const Color(0xFF8A5AB0), 'pH', f1(r.ph)),
      _tile(context, Icons.grain, C.soilBg, C.soilFg, context.tr('r_ec'), '${f1(r.ec)} dS/m'),
      _tile(context, Icons.spa_outlined, C.cropBg, C.cropFg, context.tr('home_nutrients'),
          'N ${f0(r.n)} · P ${f0(r.p)} · K ${f0(r.k)}', small: true),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - 12) / 2;
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
      },
    );
  }

  Widget _tile(BuildContext context, IconData icon, Color bg, Color accent, String label, String value,
      {Widget? chip, bool small = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white, size: 21),
              ),
              const Spacer(),
              ?chip,
            ],
          ),
          const SizedBox(height: 10),
          Text(value, style: headStyle(context.isAr, size: small ? 20 : 30)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: C.text, fontSize: 14)),
        ],
      ),
    );
  }
}

/// "Hi !" and the time of day, shown before the first field is added.
class _Greeting extends StatelessWidget {
  const _Greeting();
  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    final key = h < 12 ? 'good_morning' : (h < 18 ? 'good_afternoon' : 'good_evening');
    return DisplayTitle(context.tr('hi'), context.tr(key));
  }
}

/// One chip per field to switch quickly, plus "add".

/// One chip per field to switch quickly, plus "add".

/// One chip per field to switch quickly, plus "add".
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

/// The selected field: name, crop, season progress and the station's status.

/// One line on Home: how many warnings this field has, tap for the notifications page.

/// One line on Home: how many warnings this field has, tap for the notifications page.

/// One line on Home: how many warnings this field has, tap for the notifications page.
class _AttentionBanner extends StatelessWidget {
  const _AttentionBanner({required this.warnings});
  final List<AppAlert> warnings;

  @override
  Widget build(BuildContext context) {
    final n = warnings.length;
    final tone = n == 0 ? Tone.good : (warnings.any((w) => w.tone == Tone.bad) ? Tone.bad : Tone.warn);
    final title = n == 0
        ? context.tr('all_good_today')
        : (n == 1 ? context.tr('attention_1') : context.tr('attention_n', {'n': n}));
    final sub = n == 0
        ? context.tr('all_good_sub')
        : context.tr(warnings.first.titleKey, _plainArgs(context, warnings.first));
    return Material(
      color: tone.bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openNotifications(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), shape: BoxShape.circle),
                child: n == 0
                    ? Icon(Icons.check_rounded, color: tone.fg)
                    : Center(
                        child: Text(
                          '$n',
                          style: TextStyle(color: tone.fg, fontWeight: FontWeight.w800, fontSize: 17),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontWeight: FontWeight.w800, color: tone.fg),
                    ),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                  ],
                ),
              ),
              Text(
                context.tr('view_all'),
                style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              Icon(
                Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                color: tone.fg,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Map<String, Object?> _plainArgs(BuildContext context, AppAlert a) => {
    for (final e in a.args.entries) e.key: e.value is DateTime ? timeAgo(context, e.value as DateTime) : e.value,
  };
}

/// The main card: today's watering need with a soil-moisture gauge.
