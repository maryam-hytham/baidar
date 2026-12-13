import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/thingspeak.dart';
import '../services/weather.dart';
import '../theme.dart';
import '../widgets/anim.dart';
import '../widgets/common.dart';
import '../widgets/farm_dashboard.dart';
import '../widgets/farm_scene.dart';

/// The demo station: a real Baidar station sending to a public ThingSpeak channel.
/// No account is needed; nothing is saved.
class DemoStation {
  static const deviceId = 'BDR-0003';
  static const channelId = '3610856';
  static const lat = 24.3099, lng = 56.6002; // Sohar
  static const crop = 'wheat', soil = 'loamy';
  static const area = 8.0;

  static Field field() => Field(
    id: 'demo',
    name: 'Sohar demo farm',
    lat: lat,
    lng: lng,
    area: area,
    crop: crop,
    soil: soil,
    seasonStart: DateTime.now().subtract(const Duration(days: 46)),
    seasonDays: 120,
    deviceId: deviceId,
  );
}

/// Live data of the demo station: last 7 days from ThingSpeak, weather at the farm, refreshed every minute.
class _DemoData {
  _DemoData(this.readings, this.weather, this.rain, this.fetchedAt);
  final List<Reading> readings; // oldest first
  final Weather? weather;
  final double? rain;
  final DateTime fetchedAt;
  Reading? get latest => readings.isEmpty ? null : readings.last;

  Device get device => Device(
    id: DemoStation.deviceId,
    name: DemoStation.deviceId,
    fieldId: 'demo',
    lastSeen: latest?.ts,
    channelId: DemoStation.channelId,
  );

  static Future<_DemoData> load() async {
    final since = DateTime.now().subtract(const Duration(days: 7));
    final feeds = ThingSpeak.feeds(DemoStation.channelId, null, results: 1000);
    final weather = WeatherService.get(DemoStation.lat, DemoStation.lng).catchError((_) => null);
    final rain = WeatherService.annualRain(DemoStation.lat, DemoStation.lng).catchError((_) => null);
    await Models.load();
    final list = [for (final f in await feeds) ?Reading.fromThingSpeak(f)]..sort((a, b) => a.ts.compareTo(b.ts));
    final week = list.where((r) => r.ts.isAfter(since)).toList();
    // A quiet station still shows its last readings, so the demo is never empty.
    final shown = week.length >= 2 ? week : list.skip(list.length > 60 ? list.length - 60 : 0).toList();
    return _DemoData(shown, await weather, await rain, DateTime.now());
  }
}

/// Keeps the demo data fresh while a demo page is open.
mixin _LiveDemo<T extends StatefulWidget> on State<T> {
  _DemoData? data;
  Object? error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    refresh();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final d = await _DemoData.load();
      if (mounted) setState(() => (data = d, error = null));
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Widget loadingOr(Widget Function(_DemoData d) child) {
    final d = data;
    if (d == null && error == null) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (d == null || d.latest == null) {
      return EmptyState(
        icon: Icons.cloud_off_outlined,
        title: context.tr('demo_no_data'),
        body: context.tr('demo_no_data_sub'),
        action: OutlinedButton.icon(
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
          label: Text(context.tr('try_again')),
        ),
      );
    }
    return child(d);
  }
}

// ---------------------------------------------------------------------------
// Role picker
// ---------------------------------------------------------------------------

class DemoScreen extends StatelessWidget {
  const DemoScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        FadeSlideIn(child: DisplayTitle(context.tr('demo_title'))),
        const SizedBox(height: 6),
        Text(context.tr('demo_sub'), style: const TextStyle(color: C.muted, fontSize: 15)),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 90),
          child: _RoleCard(
            icon: Icons.agriculture,
            title: context.tr('demo_farmer'),
            body: context.tr('demo_farmer_sub'),
            color: C.olive,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DemoFarmerScreen())),
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 180),
          child: _RoleCard(
            icon: Icons.admin_panel_settings_outlined,
            title: context.tr('demo_admin'),
            body: context.tr('demo_admin_sub'),
            color: C.brown,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DemoAdminScreen())),
          ),
        ),
        const SizedBox(height: 18),
        InfoBanner(
          context.tr('demo_source', {'d': DemoStation.deviceId, 'c': DemoStation.channelId}),
          tone: Tone.neutral,
          icon: Icons.sensors,
        ),
        const SizedBox(height: 24),
      ],
    ),
  );
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String title, body;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      elevation: 2,
      shadowColor: const Color(0x33475835),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: headStyle(context.isAr, size: 24, color: color)),
                    const SizedBox(height: 4),
                    Text(body, style: const TextStyle(color: C.muted, fontSize: 14.5)),
                  ],
                ),
              ),
              Icon(
                Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                color: C.muted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Farmer: the real Home dashboard on the station's live readings
// ---------------------------------------------------------------------------

class DemoFarmerScreen extends StatefulWidget {
  const DemoFarmerScreen({super.key});
  @override
  State<DemoFarmerScreen> createState() => _DemoFarmerScreenState();
}

class _DemoFarmerScreenState extends State<DemoFarmerScreen> with _LiveDemo {
  final _field = DemoStation.field();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      onRefresh: refresh,
      children: [
        loadingOr((d) {
          final r = d.latest!;
          final alerts = alertsFor(_field, r, d.device, d.weather).where((a) => a.warning).toList()
            ..sort((a, b) => a.rank.compareTo(b.rank));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeSlideIn(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: SizedBox(
                    height: 124,
                    child: Stack(
                      children: [
                        FarmScene(rain: (d.weather?.rainToday ?? 0) >= 1),
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: AlignmentDirectional.centerStart,
                                end: AlignmentDirectional.centerEnd,
                                colors: [Color(0x8C2A2E22), Color(0x002A2E22)],
                                stops: [0, 0.75],
                              ),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          start: 18,
                          top: 16,
                          end: 70,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('demo_farmer'),
                                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                context.tr('demo_farm_name'),
                                style: headStyle(context.isAr, size: 26, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                        PositionedDirectional(end: 10, top: 10, child: _DemoBell(alerts: alerts)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusChip(context.tr('demo_badge'), Tone.ok),
                  StatusChip(
                    context.tr(d.device.online ? 'device_online' : 'device_offline'),
                    d.device.online ? Tone.good : Tone.warn,
                  ),
                  Text(
                    '${context.tr('crop_${DemoStation.crop}')} · ${context.tr('soil_${DemoStation.soil}')} · ${context.tr('demo_place')}',
                    style: const TextStyle(color: C.muted, fontSize: 14.5),
                  ),
                ],
              ),
              if (!d.device.online) ...[
                const SizedBox(height: 10),
                InfoBanner(
                  context.tr('offline_banner', {'d': fmtDate(context, r.ts), 't': timeAgo(context, r.ts)}),
                  tone: Tone.warn,
                  icon: Icons.cloud_off_outlined,
                ),
              ],
              const SizedBox(height: 16),
              FarmDashboard(field: _field, reading: r, history: d.readings, weather: d.weather, annualRain: d.rain),
              const SizedBox(height: 24),
            ],
          );
        }),
      ],
    ),
  );
}

/// The farmer's bell: the count of problems; tap to list them.
class _DemoBell extends StatelessWidget {
  const _DemoBell({required this.alerts});
  final List<AppAlert> alerts;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    style: IconButton.styleFrom(backgroundColor: Colors.white),
    tooltip: context.tr('demo_alerts'),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('demo_alerts'), style: headStyle(context.isAr, size: 24)),
              const SizedBox(height: 12),
              if (alerts.isEmpty) Text(context.tr('demo_no_alerts')),
              for (final a in alerts)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: a.tone == Tone.bad ? DashC.badSoft : DashC.warnSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: BorderDirectional(
                      start: BorderSide(color: a.tone == Tone.bad ? DashC.bad : DashC.warn, width: 5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(a.titleKey, _args(context, a)),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: a.tone == Tone.bad ? DashC.bad : DashC.warn,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(context.tr(a.bodyKey, _args(context, a)), style: const TextStyle(fontSize: 14)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    icon: Badge(
      isLabelVisible: alerts.isNotEmpty,
      label: Text('${alerts.length}'),
      backgroundColor: DashC.bad,
      child: Icon(
        alerts.isEmpty ? Icons.notifications_none_rounded : Icons.notifications_active,
        color: alerts.isEmpty ? C.olive : DashC.bad,
      ),
    ),
  );

  static Map<String, Object?> _args(BuildContext context, AppAlert a) => {
    for (final e in a.args.entries)
      e.key: switch (e.value) {
        final DateTime t => timeAgo(context, t),
        final String s when e.key == 'f' => context.tr(s),
        final v => v,
      },
  };
}

// ---------------------------------------------------------------------------
// Admin: the station, the raw readings and every model's output
// ---------------------------------------------------------------------------

class DemoAdminScreen extends StatefulWidget {
  const DemoAdminScreen({super.key});
  @override
  State<DemoAdminScreen> createState() => _DemoAdminScreenState();
}

class _DemoAdminScreenState extends State<DemoAdminScreen> with _LiveDemo {
  final _field = DemoStation.field();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      onRefresh: refresh,
      children: [
        FadeSlideIn(child: DisplayTitle(context.tr('demo_admin'), context.tr('demo_admin_t2'))),
        const SizedBox(height: 14),
        loadingOr((d) {
          final r = d.latest!;
          final irr = analyzeIrrigation(_field, r, d.weather);
          final fert = analyzeFertilizer(_field, r, irr);
          final soil = analyzeSoilHealth(r);
          final crop = analyzeCrop(_field, r, d.rain);
          var step = 0;
          Widget enter(Widget w) => FadeSlideIn(
            delay: Duration(milliseconds: 80 * step++),
            child: w,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              enter(_StationCard(data: d)),
              const SizedBox(height: 14),
              enter(_RawCard(reading: r)),
              const SizedBox(height: 14),
              enter(
                DashCard(
                  title: context.tr('demo_models'),
                  icon: Icons.memory,
                  child: Column(
                    children: [
                      _ModelRow(
                        name: context.tr('demo_m_irr'),
                        live: true,
                        result: context.tr(irr.level.key),
                        conf: irr.probs.reduce((a, b) => a > b ? a : b),
                        version: irrModelVersion,
                        sev: irr.level == IrrLevel.urgent ? 2 : (irr.level == IrrLevel.medium ? 1 : 0),
                      ),
                      _ModelRow(
                        name: context.tr('demo_m_soil'),
                        live: true,
                        result: soil == null
                            ? '—'
                            : '${context.tr(soil.cls.key)}${soil.score == null ? '' : ' · ${soil.score!.round()}/100'}',
                        conf: soil?.confidence,
                        version: soilModelVersion,
                        sev: switch (soil?.cls) {
                          SoilClass.critical => 2,
                          SoilClass.stressed || SoilClass.nutrientDeficient => 1,
                          _ => 0,
                        },
                      ),
                      _ModelRow(
                        name: context.tr('demo_m_fert'),
                        live: false,
                        result: fert.locked ? context.tr('water_first') : context.tr(fert.bestKey!),
                        conf: fert.locked ? null : fert.confidence,
                        version: fertModelVersion,
                      ),
                      _ModelRow(
                        name: context.tr('demo_m_crop'),
                        live: false,
                        result: crop == null ? '—' : context.tr(crop.bestKey),
                        conf: crop?.confidence,
                        version: cropModelVersion,
                        last: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              enter(_RecentTable(readings: d.readings)),
              const SizedBox(height: 14),
              Text(context.tr('demo_admin_farmer_view'), style: headStyle(context.isAr, size: 22)),
              const SizedBox(height: 10),
              FarmDashboard(field: _field, reading: r, history: d.readings, weather: d.weather, annualRain: d.rain),
              const SizedBox(height: 24),
            ],
          );
        }),
      ],
    ),
  );
}

class _StationCard extends StatelessWidget {
  const _StationCard({required this.data});
  final _DemoData data;
  @override
  Widget build(BuildContext context) {
    final dev = data.device;
    final last = data.latest!.ts;
    Widget kv(String k, String v, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: const TextStyle(color: C.muted, fontSize: 14)),
          ),
          Text(
            v,
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: color ?? C.text),
          ),
        ],
      ),
    );
    return DashCard(
      title: context.tr('demo_station'),
      icon: Icons.router_outlined,
      sev: dev.online ? 0 : 1,
      problem: context.tr('demo_station_quiet', {'t': timeAgo(context, last)}),
      child: Column(
        children: [
          kv(context.tr('demo_device'), dev.id),
          kv(context.tr('demo_channel'), 'ThingSpeak ${DemoStation.channelId}'),
          kv(
            context.tr('demo_status'),
            context.tr(dev.online ? 'device_online' : 'device_offline'),
            color: dev.online ? Tone.good.fg : DashC.warn,
          ),
          kv(context.tr('demo_last'), '${fmtDate(context, last)} · ${timeAgo(context, last)}'),
          kv(context.tr('demo_count'), '${data.readings.length}'),
          kv(context.tr('demo_fetched'), timeAgo(context, data.fetchedAt)),
        ],
      ),
    );
  }
}

/// The eight raw values of the latest reading, as the station sent them.
class _RawCard extends StatelessWidget {
  const _RawCard({required this.reading});
  final Reading reading;
  @override
  Widget build(BuildContext context) {
    final r = reading;
    final items = [
      ('pH', f1(r.ph), r.ph < 5.5 || r.ph > 8),
      ('EC dS/m', f1(r.ec), r.ec >= 2),
      ('N mg/kg', f0(r.n), nRange.of(r.n) == Band.low),
      ('P mg/kg', f0(r.p), pRange.of(r.p) == Band.low),
      ('K mg/kg', f0(r.k), kRange.of(r.k) == Band.low),
      ('${context.tr('dash_soil_water')} %', f0(r.moisture), r.moisture < 20),
      ('°C', f1(r.temp), r.temp >= 35),
      ('${context.tr('dash_hum')} %', f0(r.humidity), r.humidity < 20),
    ];
    return DashCard(
      title: context.tr('demo_raw'),
      icon: Icons.table_chart_outlined,
      child: LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth >= 520 ? 4 : 2;
          final w = (box.maxWidth - 10 * (cols - 1)) / cols;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (k, v, bad) in items)
                Container(
                  width: w,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: bad ? DashC.warnSoft : DashC.greenSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: bad ? Border.all(color: DashC.warn, width: 1.5) : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: bad ? DashC.warn : C.text),
                      ),
                      Text(k, style: const TextStyle(color: C.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.name,
    required this.live,
    required this.result,
    required this.conf,
    required this.version,
    this.sev = 0,
    this.last = false,
  });
  final String name, result, version;
  final bool live, last;
  final double? conf;
  final int sev;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      border: last ? null : const Border(bottom: BorderSide(color: DashC.grid)),
    ),
    child: Row(
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: live ? DashC.greenSoft : DashC.sandSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      context.tr(live ? 'dash_live' : 'dash_on_request_chip'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: live ? DashC.green : C.brown,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(version, style: const TextStyle(color: C.muted, fontSize: 11.5)),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                result,
                textAlign: TextAlign.end,
                style: TextStyle(fontWeight: FontWeight.w800, color: sevColor(sev) ?? C.olive),
              ),
              if (conf != null)
                Text(
                  context.tr('dash_sure', {'p': (conf! * 100).round()}),
                  style: const TextStyle(color: C.muted, fontSize: 12),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The newest readings as a table (newest first).
class _RecentTable extends StatelessWidget {
  const _RecentTable({required this.readings});
  final List<Reading> readings;
  @override
  Widget build(BuildContext context) {
    final rows = readings.reversed.take(12).toList();
    final time = DateFormat('d/M HH:mm', context.isAr ? 'ar' : 'en');
    TextStyle h = const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: C.muted);
    return DashCard(
      title: context.tr('demo_recent'),
      icon: Icons.list_alt,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 34,
          dataRowMinHeight: 32,
          dataRowMaxHeight: 36,
          columnSpacing: 16,
          horizontalMargin: 4,
          columns: [
            DataColumn(label: Text(context.tr('demo_time'), style: h)),
            for (final c in ['pH', 'EC', 'N', 'P', 'K', '💧%', '°C', 'RH%'])
              DataColumn(label: Text(c, style: h), numeric: true),
          ],
          rows: [
            for (final r in rows)
              DataRow(
                cells: [
                  DataCell(Text(time.format(r.ts), style: const TextStyle(fontSize: 12.5))),
                  for (final v in [
                    f1(r.ph),
                    f1(r.ec),
                    f0(r.n),
                    f0(r.p),
                    f0(r.k),
                    f0(r.moisture),
                    f1(r.temp),
                    f0(r.humidity),
                  ])
                    DataCell(Text(v, style: const TextStyle(fontSize: 12.5))),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
