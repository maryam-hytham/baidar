import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/reference.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/thingspeak.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/reference_table.dart';
import 'add_field_screen.dart';
import 'alerts_screen.dart';
import 'fertilizer_screen.dart';
import 'irrigation_screen.dart';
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
  });

  final Field field;
  final Reading? reading;
  final Weather? weather;
  final List<Field> fields;
  final List<Device> devices;

  void _push(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Alerts already shown by the watering card and the fertilizer tile are not repeated.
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
    final a = r == null ? null : analyze(field, r, weather);
    final warnings = alertsFor(
      field,
      r,
      device,
      weather,
    ).where((x) => x.warning && !_shownElsewhere.contains(x.titleKey)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Greeting(),
        const SizedBox(height: 14),
        if (fields.length > 1) ...[
          _FieldChips(fields: fields, selectedId: field.id, onAdd: () => _push(context, const AddFieldScreen())),
          gap12,
        ],
        _FieldHero(field: field, device: device, reading: r),
        gap12,

        // ---------- Alerts summary (full list on the notifications page) ----------
        if (r != null || hasDevice) ...[_AttentionBanner(warnings: warnings), const SizedBox(height: 20)],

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

        if (stale) ...[
          InfoBanner(
            context.tr('offline_banner', {'d': fmtDate(context, r.ts), 't': timeAgo(context, r.ts)}),
            tone: Tone.warn,
            icon: Icons.cloud_off_outlined,
          ),
          gap12,
        ],

        // ---------- Today ----------
        if (a != null) ...[
          _SectionTitle(context.tr('today_section')),
          _WateringCard(
            irr: a.irr,
            reading: r!,
            dimmed: stale,
            onTap: () => _push(context, IrrigationScreen(fieldId: field.id)),
          ),
          gap12,
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _FertilizerTile(
                    fert: a.fert,
                    onTap: () => _push(context, FertilizerScreen(fieldId: field.id)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _WeatherTile(weather: weather, reading: r),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],

        // ---------- Latest readings ----------
        if (r != null) ReadingsOverview(rows: refRows(fertSpecs, r), time: r.ts),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
  );
}

/// "Good morning" and today's date.
class _Greeting extends StatelessWidget {
  const _Greeting();
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final key = now.hour < 12
        ? 'good_morning'
        : now.hour < 18
        ? 'good_afternoon'
        : 'good_evening';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat('EEEE, d MMMM', context.isAr ? 'ar' : 'en').format(now),
          style: const TextStyle(color: C.muted, fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const SizedBox(height: 2),
        Text(context.tr(key), style: displayStyle(context.isAr, size: 32, color: C.brown)),
      ],
    );
  }
}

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
class _FieldHero extends StatelessWidget {
  const _FieldHero({required this.field, required this.device, required this.reading});
  final Field field;
  final Device? device;
  final Reading? reading;

  @override
  Widget build(BuildContext context) {
    final f = field;
    final d = device;
    final (statusKey, dot) = f.deviceId == null
        ? ('no_device', const Color(0xFFD8D3BC))
        : ((d?.online ?? false) ? ('device_online', const Color(0xFFB9E07A)) : ('device_offline', C.sand));
    final area = context.tr('dunum_x', {'x': f.area.toStringAsFixed(f.area % 1 == 0 ? 0 : 1)});
    final left = f.seasonDays - f.seasonDay;
    const soft = Color(0xD9FFFFFF);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [C.olive, Color(0xFF6B7F45)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x33475835), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.grass_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: displayStyle(context.isAr, size: 28, color: Colors.white),
                    ),
                    Text(
                      '${context.tr(cropById(f.crop).key)} · ${context.tr(soilById(f.soil).key)} · $area',
                      style: const TextStyle(color: soft, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                context.tr('day_x_of_y', {'x': f.seasonDay, 'y': f.seasonDays}),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const Spacer(),
              Text(
                left <= 0 ? context.tr('harvest_time') : context.tr('days_to_harvest', {'x': left}),
                style: const TextStyle(color: soft, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (f.seasonDay / f.seasonDays).clamp(0, 1).toDouble(),
              minHeight: 7,
              color: C.sand,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 9, color: dot),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    [
                      context.tr(statusKey),
                      if (reading != null) context.tr('last_reading_ago', {'t': timeAgo(context, reading!.ts)}),
                    ].join(' · '),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5),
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
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              Text(
                context.tr('view_all'),
                style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700, fontSize: 13),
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
class _WateringCard extends StatelessWidget {
  const _WateringCard({required this.irr, required this.reading, required this.onTap, this.dimmed = false});
  final IrrResult irr;
  final Reading reading;
  final VoidCallback onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final tone = irr.level.tone;
    final m = reading.moisture;
    final radius = BorderRadius.circular(24);
    return Opacity(
      opacity: dimmed ? 0.65 : 1,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tone.bg, Color.lerp(tone.bg, Colors.white, 0.55)!],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.water_drop_rounded, color: tone.fg, size: 20),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          context.tr('today_watering'),
                          style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700),
                        ),
                      ),
                      StatusChip('${context.tr('model_word')} · ${(irr.confidence * 100).round()}%', tone),
                    ],
                  ),
                  gap12,
                  Row(
                    children: [
                      SizedBox(
                        width: 104,
                        height: 104,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: (m / 100).clamp(0, 1).toDouble(),
                                strokeWidth: 10,
                                strokeCap: StrokeCap.round,
                                color: tone.fg,
                                backgroundColor: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${m.round()}%',
                                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: tone.fg),
                                ),
                                Text(context.tr('moisture_word'), style: const TextStyle(fontSize: 11, color: C.muted)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr(irr.level.key),
                              style: displayStyle(context.isAr, size: 30, color: tone.fg),
                            ),
                            const SizedBox(height: 4),
                            Text(context.tr(irr.level.whenKey), style: const TextStyle(height: 1.35)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonal(
                      onPressed: onTap,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: Colors.white.withValues(alpha: 0.8),
                        foregroundColor: tone.fg,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(context.tr('see_why_long')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.value, this.sub, this.tone, this.onTap});
  final IconData icon;
  final String title, value;
  final String? sub;
  final Tone? tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = tone ?? Tone.neutral;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: t.bg, borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, size: 19, color: t.fg),
              ),
              const Spacer(),
              if (onTap != null)
                Icon(
                  Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                  size: 20,
                  color: C.muted,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(color: C.muted, fontSize: 12.5)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 1.25)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: const TextStyle(color: C.muted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _FertilizerTile extends StatelessWidget {
  const _FertilizerTile({required this.fert, required this.onTap});
  final FertResult fert;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => _Tile(
    icon: fert.locked ? Icons.lock_outline : Icons.spa_outlined,
    title: context.tr('fertilizer'),
    value: fert.locked ? context.tr('fert_paused_short') : context.tr(fert.bestKey!),
    sub: fert.locked ? context.tr('water_first') : context.tr(confKey(fert.confidence)),
    tone: fert.locked ? Tone.warn : Tone.good,
    onTap: onTap,
  );
}

class _WeatherTile extends StatelessWidget {
  const _WeatherTile({required this.weather, required this.reading});
  final Weather? weather;
  final Reading reading;
  @override
  Widget build(BuildContext context) {
    final w = weather;
    final rainy = w != null && w.rainToday >= 1;
    return _Tile(
      icon: rainy ? Icons.water_drop_outlined : Icons.wb_sunny_outlined,
      title: context.tr('weather_today'),
      value: w == null
          ? '${reading.temp.round()}° · ${reading.humidity.round()}%'
          : '${w.tMax.round()}° / ${w.tMin.round()}°',
      sub: w == null
          ? context.tr('from_station')
          : context.tr('w_kpi_sub', {'r': f1(w.rainToday), 's': w.sunHours == null ? '—' : f1(w.sunHours!)}),
      tone: Tone.ok,
    );
  }
}
