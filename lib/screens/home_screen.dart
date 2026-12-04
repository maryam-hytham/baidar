import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import 'edit_field_screen.dart';
import 'fertilizer_screen.dart';
import 'field_info_screen.dart';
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

  /// Today's jobs, most urgent first: watering, fertilizer, then every other warning.
  List<_Task> _tasks(BuildContext context, Analysis? a, List<AppAlert> warnings) {
    final out = <_Task>[];
    if (a != null) {
      final lvl = a.irr.level;
      out.add(
        _Task(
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
            ? _Task(
                'fert',
                Icons.hourglass_bottom_rounded,
                Tone.warn,
                context.tr('al_fert_locked_t'),
                context.tr('water_first'),
                onTap: () => _push(context, FertilizerScreen(fieldId: field.id)),
              )
            : _Task(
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
        _Task(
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
    int rank(_Task t) => t.info ? 9 : (t.tone == Tone.bad ? 0 : (t.tone == Tone.warn ? 1 : 2));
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
    final stale = r != null && !r.fresh && !r.manual; // the device went quiet
    final a = r == null ? null : analyze(field, r, weather);
    final warnings = alertsFor(
      field,
      r,
      device,
      weather,
    ).where((x) => x.warning && !_shownElsewhere.contains(x.titleKey)).toList();
    final tasks = r == null ? const <_Task>[] : _tasks(context, a, warnings);

    // Read-aloud: the field, then today's tasks in order.
    final spoken = a == null ? null : [field.name, context.tr('today_tasks'), for (final t in tasks) t.title].join('. ');

    // Order: what to do today first, then which field, then today's numbers. One phone screen.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Greeting(speech: spoken),
        gap12,
        if (fields.length > 1) ...[
          _FieldChips(fields: fields, selectedId: field.id, onAdd: () => _push(context, const AddFieldScreen())),
          gap12,
        ],

        if (stale) ...[
          InfoBanner(
            context.tr('offline_banner', {'d': fmtDate(context, r.ts), 't': timeAgo(context, r.ts)}),
            tone: Tone.warn,
            icon: Icons.cloud_off_outlined,
          ),
          gap12,
        ],

        // ---------- 1. Today's tasks ----------
        if (tasks.isNotEmpty) ...[
          _TodayTasks(key: ValueKey(field.id), fieldId: field.id, tasks: tasks),
          gap12,
        ],

        // ---------- 2. The field ----------
        _FieldStrip(
          field: field,
          device: device,
          reading: r,
          onTap: () => _push(context, FieldInfoScreen(fieldId: field.id)),
        ),
        gap12,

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

        // ---------- 3. Today's numbers ----------
        if (r != null)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 5,
                  child: _MoistureTile(
                    fieldId: field.id,
                    reading: r,
                    history: history,
                    onTap: () => context.read<AppState>().setTab(1),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: _WeatherTile(
                    weather: weather,
                    reading: r,
                    onTap: () => _push(context, WeatherScreen(fieldId: field.id)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: _ReadingsTile(
                    reading: r,
                    onTap: () => _push(context, ReadingsScreen(fieldId: field.id)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Task {
  const _Task(this.id, this.icon, this.tone, this.title, this.sub, {this.onTap, this.info = false});
  final String id;
  final IconData icon;
  final Tone tone;
  final String title;
  final String? sub;
  final VoidCallback? onTap;

  /// "Nothing needed" rows: shown with a green tick, nothing to tick off.
  final bool info;
}

/// "Today's tasks": one row per job, most urgent first. Tick a job off when it is done
/// (saved on the phone for today only).
class _TodayTasks extends StatefulWidget {
  const _TodayTasks({super.key, required this.fieldId, required this.tasks});
  final String fieldId;
  final List<_Task> tasks;
  @override
  State<_TodayTasks> createState() => _TodayTasksState();
}

class _TodayTasksState extends State<_TodayTasks> {
  static const _max = 4;
  SharedPreferences? _prefs;

  String _key(_Task t) {
    final d = DateTime.now();
    return 'done|${widget.fieldId}|${t.id}|${d.year}-${d.month}-${d.day}';
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _prefs = p);
    });
  }

  bool _done(_Task t) => _prefs?.getBool(_key(t)) ?? false;

  void _toggle(_Task t) {
    final p = _prefs;
    if (p == null) return;
    final k = _key(t);
    setState(() {
      if (_done(t)) {
        p.remove(k);
      } else {
        p.setBool(k, true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tasks = widget.tasks;
    final shown = tasks.take(_max).toList();
    final extra = tasks.length - shown.length;
    final todo = tasks.where((t) => !t.info && !_done(t)).length;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6, bottom: 4),
            child: Row(
              children: [
                const Icon(Icons.checklist_rounded, size: 20, color: C.olive),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr('today_tasks'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
                StatusChip(
                  todo == 0 ? context.tr('tasks_all_done') : context.tr('tasks_left', {'x': todo}),
                  todo == 0 ? Tone.good : Tone.warn,
                ),
              ],
            ),
          ),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: C.line, indent: 44),
            _TaskRow(task: shown[i], done: _done(shown[i]), rtl: rtl, onToggle: () => _toggle(shown[i])),
          ],
          if (extra > 0)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => openNotifications(context),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: Text(context.tr('more_x', {'n': extra})),
              ),
            ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.done, required this.rtl, required this.onToggle});
  final _Task task;
  final bool done, rtl;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final faded = done || t.info;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: t.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: done ? Tone.good.bg : t.tone.bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(t.icon, size: 19, color: done ? Tone.good.fg : t.tone.fg),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: faded ? C.muted : C.text,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (t.sub != null)
                    Text(
                      t.sub!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: C.muted, fontSize: 12),
                    ),
                ],
              ),
            ),
            if (t.info)
              Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(Icons.check_circle_rounded, color: Tone.good.fg, size: 24),
              )
            else
              IconButton(
                tooltip: context.tr('mark_done'),
                onPressed: onToggle,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  color: done ? Tone.good.fg : const Color(0xFFB9B39A),
                  size: 26,
                ),
              ),
          ],
        ),
      ),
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

/// The selected field in one row: crop picture, name, town, crop and area, season progress.
/// Tap for everything entered about the field.
class _FieldStrip extends StatelessWidget {
  const _FieldStrip({required this.field, required this.device, required this.reading, required this.onTap});
  final Field field;
  final Device? device;
  final Reading? reading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = field;
    final d = device;
    final (statusKey, dot) = f.deviceId == null
        ? ('no_device', const Color(0xFFB9B39A))
        : ((d?.online ?? false) ? ('device_online', Tone.good.fg) : ('device_offline', Tone.warn.fg));
    final area = context.tr('dunum_x', {'x': f.area.toStringAsFixed(f.area % 1 == 0 ? 0 : 1)});
    final left = f.seasonDays - f.seasonDay;
    final progress = (f.seasonDay / f.seasonDays).clamp(0, 1).toDouble();
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(
        children: [
          CropAvatar(f.crop, size: 56, ring: C.cropBg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: context.tr(statusKey),
                      child: Icon(Icons.circle, size: 9, color: dot),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    const Icon(Icons.location_on_rounded, size: 15, color: C.brown),
                    const SizedBox(width: 3),
                    Expanded(
                      child: PlaceText(f, style: const TextStyle(color: C.brown, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${context.tr(cropById(f.crop).key)} · ${context.tr(soilById(f.soil).key)} · $area',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 62,
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Ring(progress, C.olive, size: 44),
                    Text(
                      '${(progress * 100).round()}%',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.olive),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  left <= 0 ? context.tr('harvest_time') : context.tr('days_to_harvest', {'x': left}),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(color: C.muted, fontSize: 10.5, height: 1.2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Soil moisture now, with a small 7-day line under it. Tap for all charts.
class _MoistureTile extends StatefulWidget {
  const _MoistureTile({required this.fieldId, required this.reading, required this.onTap, this.history});
  final String fieldId;
  final Reading reading;
  final List<Reading>? history;
  final VoidCallback onTap;
  @override
  State<_MoistureTile> createState() => _MoistureTileState();
}

class _MoistureTileState extends State<_MoistureTile> {
  late final Stream<List<Reading>>? _week = widget.history != null
      ? null
      : Db.readingsSince(widget.fieldId, DateTime.now().subtract(const Duration(days: 7)));

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    final (levelKey, tone, _) = moistureLevel(r);
    Widget body(List<Reading> week) => AppCard(
      onTap: widget.onTap,
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: C.irrBg, borderRadius: BorderRadius.circular(9)),
                child: const Icon(Icons.water_drop_rounded, size: 17, color: C.irrFg),
              ),
              const Spacer(),
              Text('${r.moisture.round()}%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: tone.fg)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('moisture_7d'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: C.muted, fontSize: 11.5),
          ),
          Text(
            context.tr(levelKey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: tone.fg, fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          SizedBox(
            height: 30,
            width: double.infinity,
            child: CustomPaint(painter: _Sparkline([for (final x in week) x.moisture])),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const Icon(Icons.show_chart_rounded, size: 13, color: C.irrFg),
              const SizedBox(width: 3),
              Text(
                context.tr('charts_word'),
                style: const TextStyle(color: C.irrFg, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
    if (widget.history != null) return body(widget.history!);
    return StreamBuilder<List<Reading>>(
      stream: _week,
      builder: (context, snap) => body(snap.data ?? [r]),
    );
  }
}

/// A tiny line of soil moisture (0–100%) with the healthy 40–60% band behind it.
class _Sparkline extends CustomPainter {
  _Sparkline(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double v) => size.height - (v.clamp(0, 100) / 100) * size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(0, y(60), size.width, y(40)), const Radius.circular(3)),
      Paint()..color = Tone.good.bg,
    );
    if (values.length < 2) {
      if (values.isNotEmpty) canvas.drawCircle(Offset(size.width, y(values.first)), 3, Paint()..color = C.irrFg);
      return;
    }
    final step = size.width / (values.length - 1);
    final line = Path()..moveTo(0, y(values.first));
    for (var i = 1; i < values.length; i++) {
      line.lineTo(i * step, y(values[i]));
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x553C7A8C), Color(0x003C7A8C)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = C.irrFg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(size.width, y(values.last)), 3, Paint()..color = C.irrFg);
  }

  @override
  bool shouldRepaint(_Sparkline old) => old.values != values;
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
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: t.bg, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, size: 17, color: t.fg),
          ),
          const SizedBox(height: 6),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: 11.5)),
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
