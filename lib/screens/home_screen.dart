import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/reference.dart';
import '../models/models.dart';
import '../services/db.dart';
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

  @override
  Widget build(BuildContext context) {
    final selectedId = context.select<AppState, String?>((a) => a.selectedFieldId);
    return Scaffold(
      body: PageBody(
        onMenu: () => openMenu(context),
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
                      DisplayTitle(context.tr('hi_short'), context.tr('welcome_word')),
                      gap16,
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
                return FieldScope(
                  fieldId: field.id,
                  builder: (context, f, r, w) =>
                      HomeContent(field: f, reading: r, weather: w, fields: fields, devices: dSnap.data ?? const []),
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

  void _switchField(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final f in fields)
              ListTile(
                leading: Icon(f.id == field.id ? Icons.radio_button_checked : Icons.radio_button_off, color: C.olive),
                title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(context.tr(cropById(f.crop).key)),
                onTap: () {
                  context.read<AppState>().selectField(f.id);
                  Navigator.pop(sheet);
                },
              ),
            ListTile(
              leading: const Icon(Icons.add, color: C.olive),
              title: Text(context.tr('add_field')),
              onTap: () {
                Navigator.pop(sheet);
                _push(context, const AddFieldScreen());
              },
            ),
          ],
        ),
      ),
    );
  }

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
    final alerts = alertsFor(field, r, device, weather).where((x) => !_shownElsewhere.contains(x.titleKey)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldHeader(field: field, device: device, reading: r, onSwitch: () => _switchField(context)),
        gap16,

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
          const SizedBox(height: 22),
        ],

        // ---------- Needs attention ----------
        if (r != null || hasDevice) FieldAlerts(field: field, alerts: alerts),

        // ---------- Latest readings ----------
        if (r != null) ReadingsOverview(rows: refRows(fertSpecs, r), time: r.ts),
      ],
    );
  }
}

/// Field name (tap to switch), crop and season day, and the device status.
class _FieldHeader extends StatelessWidget {
  const _FieldHeader({required this.field, required this.device, required this.reading, required this.onSwitch});
  final Field field;
  final Device? device;
  final Reading? reading;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final d = device;
    final (key, tone) = field.deviceId == null
        ? ('no_device', Tone.neutral)
        : ((d?.online ?? false) ? ('device_online', Tone.good) : ('device_offline', Tone.warn));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('hi_short'), style: displayStyle(context.isAr, size: 22, color: C.brown)),
        InkWell(
          onTap: onSwitch,
          borderRadius: BorderRadius.circular(8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(field.name, style: displayStyle(context.isAr, size: 36), overflow: TextOverflow.ellipsis),
              ),
              const Icon(Icons.expand_more, color: C.olive, size: 28),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${context.tr(cropById(field.crop).key)} · ${context.tr('day_x_of_y', {'x': field.seasonDay, 'y': field.seasonDays})}',
          style: const TextStyle(color: C.muted),
        ),
        gap8,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 9, color: tone.fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  [
                    context.tr(key),
                    if (reading != null) context.tr('last_reading_ago', {'t': timeAgo(context, reading!.ts)}),
                  ].join(' · '),
                  style: TextStyle(color: tone.fg, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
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
    return Opacity(
      opacity: dimmed ? 0.65 : 1,
      child: Material(
        color: tone.bg,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.water_drop, color: tone.fg, size: 20),
                    const SizedBox(width: 6),
                    Text(
                      context.tr('today_watering'),
                      style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                gap12,
                Row(
                  children: [
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: (m / 100).clamp(0, 1).toDouble(),
                              strokeWidth: 9,
                              strokeCap: StrokeCap.round,
                              color: tone.fg,
                              backgroundColor: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${m.round()}%',
                                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: tone.fg),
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
                          Text(context.tr(irr.level.key), style: displayStyle(context.isAr, size: 30, color: tone.fg)),
                          const SizedBox(height: 4),
                          Text(context.tr(irr.level.whenKey), style: const TextStyle(height: 1.3)),
                        ],
                      ),
                    ),
                  ],
                ),
                gap8,
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.tr('see_why'),
                        style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700),
                      ),
                      Icon(
                        Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                        color: tone.fg,
                      ),
                    ],
                  ),
                ),
              ],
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
              CircleAvatar(
                radius: 15,
                backgroundColor: t.bg,
                child: Icon(icon, size: 17, color: t.fg),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: const TextStyle(color: C.muted, fontSize: 13)),
              ),
              if (onTap != null)
                Icon(
                  Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                  size: 18,
                  color: C.muted,
                ),
            ],
          ),
          gap8,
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
    return _Tile(
      icon: Icons.wb_sunny_outlined,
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
