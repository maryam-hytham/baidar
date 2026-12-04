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

    // Read-aloud summary of today's advice.
    final spoken = a == null
        ? null
        : [
            field.name,
            '${context.tr('today_watering')}: ${context.tr(a.irr.level.key)}. ${context.tr(a.irr.level.whenKey)}',
            '${context.tr('fertilizer')}: ${a.fert.locked ? context.tr('fert_paused_short') : context.tr(a.fert.bestKey!)}',
            if (warnings.isNotEmpty)
              warnings.length == 1 ? context.tr('attention_1') : context.tr('attention_n', {'n': warnings.length}),
          ].join('. ');

    // Everything fits one phone screen: greeting, field, alerts line, watering, three tiles.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Greeting(speech: spoken),
        gap12,
        if (fields.length > 1) ...[
          _FieldChips(fields: fields, selectedId: field.id, onAdd: () => _push(context, const AddFieldScreen())),
          gap12,
        ],
        _FieldHero(field: field, device: device, reading: r),
        gap12,

        // ---------- Alerts summary (full list on the notifications page) ----------
        if (r != null || hasDevice) ...[_AttentionBanner(warnings: warnings), gap12],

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
                const SizedBox(width: 10),
                Expanded(
                  child: _WeatherTile(
                    weather: weather,
                    reading: r,
                    onTap: () => _push(context, WeatherScreen(fieldId: field.id)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ReadingsTile(
                    reading: r,
                    onTap: () => _push(context, ReadingsScreen(fieldId: field.id)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Today's date, then "Good morning".
class _Greeting extends StatelessWidget {
  const _Greeting({this.speech});

  /// Today's advice as one paragraph to read aloud; null hides the button.
  final String? speech;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final key = now.hour < 12
        ? 'good_morning'
        : now.hour < 18
        ? 'good_afternoon'
        : 'good_evening';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat(context.isAr ? 'EEEE، d MMMM' : 'EEEE, d MMMM', context.isAr ? 'ar' : 'en').format(now),
                style: const TextStyle(color: C.muted, fontWeight: FontWeight.w600, fontSize: 13),
              ),
              Text(context.tr(key), style: displayStyle(context.isAr, size: 28, color: C.brown)),
            ],
          ),
        ),
        if (speech != null) _ListenButton(text: speech!),
      ],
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

/// The selected field over a small drawn landscape: name, crop, season progress, station status.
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
    final radius = BorderRadius.circular(22);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [C.olive, Color(0xFF6B7F45)],
        ),
        boxShadow: const [BoxShadow(color: Color(0x33475835), blurRadius: 14, offset: Offset(0, 5))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          // The crop's photo, under an olive wash so the white text stays readable.
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(cropPhoto(f.crop)),
              fit: BoxFit.cover,
              alignment: const Alignment(0, 0.4),
            ),
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [Color(0xF2475835), Color(0xCC475835), Color(0x66475835)],
                stops: [0, 0.55, 1],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    f.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(context.isAr, size: 26, color: Colors.white),
                  ),
                  Text(
                    '${context.tr(cropById(f.crop).key)} · ${context.tr(soilById(f.soil).key)} · $area',
                    style: const TextStyle(color: soft, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FractionallySizedBox(
                    widthFactor: 0.72,
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              context.tr('day_x_of_y', {'x': f.seasonDay, 'y': f.seasonDays}),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                            const Spacer(),
                            Text(
                              left <= 0 ? context.tr('harvest_time') : context.tr('days_to_harvest', {'x': left}),
                              style: const TextStyle(color: soft, fontSize: 11.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: (f.seasonDay / f.seasonDays).clamp(0, 1).toDouble(),
                            minHeight: 6,
                            color: C.sand,
                            backgroundColor: Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.circle, size: 8, color: dot),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          [
                            context.tr(statusKey),
                            if (reading != null) context.tr('last_reading_ago', {'t': timeAgo(context, reading!.ts)}),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                        ),
                      ),
                    ],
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
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openNotifications(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), shape: BoxShape.circle),
                child: n == 0
                    ? Icon(Icons.check_rounded, color: tone.fg, size: 20)
                    : Center(
                        child: Text(
                          '$n',
                          style: TextStyle(color: tone.fg, fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontWeight: FontWeight.w800, color: tone.fg, fontSize: 13.5),
                    ),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                  ],
                ),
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
    final radius = BorderRadius.circular(22);
    final rtl = Directionality.of(context) == TextDirection.rtl;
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
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.water_drop_rounded, color: tone.fg, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          context.tr('today_watering'),
                          style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        context.tr('see_why'),
                        style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      Icon(rtl ? Icons.chevron_left : Icons.chevron_right, color: tone.fg, size: 20),
                    ],
                  ),
                  gap8,
                  Row(
                    children: [
                      SizedBox(
                        width: 88,
                        height: 88,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: (m / 100).clamp(0, 1).toDouble(),
                                strokeWidth: 9,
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
                                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: tone.fg),
                                ),
                                Text(
                                  context.tr('moisture_word'),
                                  style: const TextStyle(fontSize: 10.5, color: C.muted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr(irr.level.key),
                              style: displayStyle(context.isAr, size: 27, color: tone.fg),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.tr(irr.level.whenKey),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(height: 1.3, fontSize: 13.5),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.tr('model_sure', {'x': (irr.confidence * 100).round()}),
                              style: const TextStyle(color: C.muted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ],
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

/// Small square card: icon, title, value, one line under it.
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
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: t.bg, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, size: 15, color: t.fg),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.muted, fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, height: 1.2),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(
              sub!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: C.muted, fontSize: 11),
            ),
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
  const _WeatherTile({required this.weather, required this.reading, this.onTap});
  final Weather? weather;
  final Reading reading;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final w = weather;
    final rainy = w != null && w.rainToday >= 1;
    return _Tile(
      icon: rainy ? Icons.water_drop_outlined : Icons.wb_sunny_outlined,
      title: context.tr('weather_word'),
      value: w == null
          ? '${reading.temp.round()}° · ${reading.humidity.round()}%'
          : '${w.tMax.round()}° / ${w.tMin.round()}°',
      sub: w == null ? context.tr('from_station') : context.tr('rain_mm', {'r': f1(w.rainToday)}),
      tone: Tone.ok,
      onTap: onTap,
    );
  }
}

/// How many readings are in the normal range; opens all readings with explanations.
class _ReadingsTile extends StatelessWidget {
  const _ReadingsTile({required this.reading, required this.onTap});
  final Reading reading;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final rows = refRows(fertSpecs, reading);
    final off = rows.where((r) => !r.normal).toList();
    return _Tile(
      icon: Icons.sensors_rounded,
      title: context.tr('readings_word'),
      value: context.tr('x_of_y_normal', {'x': rows.length - off.length, 'y': rows.length}),
      sub: off.isEmpty ? context.tr('all_in_range') : context.tr(off.first.spec.labelKey),
      tone: off.isEmpty ? Tone.good : Tone.warn,
      onTap: onTap,
    );
  }
}

/// All latest readings with what out-of-range values mean and the normal-range table.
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
