import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/farm_dashboard.dart';

/// A sample farmer for the demo: a field, a station and a week of made-up readings.
/// Nothing is read from or written to Firebase; the real models run on the sample readings.
class DemoFarmer {
  const DemoFarmer({
    required this.key,
    required this.crop,
    required this.soil,
    required this.place,
    required this.lat,
    required this.lng,
    required this.area,
    required this.day,
    required this.season,
    required this.now,
    required this.trend,
    required this.weather,
  });

  /// 'a' … 'd': picks the strings `demo_KEY_name` and `demo_KEY_case`.
  final String key;
  final String crop, soil, place;
  final double lat, lng, area;
  final int day, season;

  /// The latest reading's values.
  final ({double ph, double ec, double n, double p, double k, double moist, double temp, double hum}) now;

  /// How much soil water changed per day over the week (negative = drying).
  final double trend;
  final Weather weather;

  Field get field => Field(
    id: 'demo_$key',
    name: key,
    lat: lat,
    lng: lng,
    area: area,
    crop: crop,
    soil: soil,
    seasonStart: DateTime.now().subtract(Duration(days: day)),
    seasonDays: season,
    deviceId: 'BDR-DEMO-$key',
  );

  Device get device => Device(
    id: 'BDR-DEMO-$key',
    name: 'Baidar station',
    fieldId: 'demo_$key',
    lastSeen: DateTime.now().subtract(const Duration(minutes: 4)),
  );

  /// One reading every 3 hours for 7 days, ending 4 minutes ago. Fixed seed: same picture every time.
  List<Reading> readings() {
    final rnd = math.Random(key.codeUnitAt(0));
    final end = DateTime.now().subtract(const Duration(minutes: 4));
    final out = <Reading>[];
    const n = 7 * 8;
    for (var i = n - 1; i >= 0; i--) {
      final ts = end.subtract(Duration(hours: 3 * i));
      final daysAgo = i * 3 / 24;
      final hour = ts.hour + ts.minute / 60;
      final dayWave = math.sin((hour - 9) / 24 * 2 * math.pi); // warmest mid-afternoon
      double jitter(double s) => (rnd.nextDouble() - 0.5) * s;
      out.add(
        Reading(
          id: 'demo_${key}_$i',
          ts: ts,
          ph: now.ph + jitter(0.12),
          ec: math.max(0.1, now.ec + jitter(0.15)),
          n: math.max(1, now.n + daysAgo * 0.9 + jitter(3)),
          p: math.max(1, now.p + daysAgo * 0.4 + jitter(2)),
          k: math.max(1, now.k + daysAgo * 1.2 + jitter(6)),
          moisture: (now.moist - trend * daysAgo + jitter(2.5)).clamp(3, 85).toDouble(),
          om: 1.5,
          temp: now.temp + dayWave * 4 + jitter(1.2) - (i == 0 ? dayWave * 4 : 0),
          humidity: (now.hum - dayWave * 8 + jitter(4) + (i == 0 ? dayWave * 8 : 0)).clamp(8, 98).toDouble(),
          source: 'device',
        ),
      );
    }
    // The last one carries the exact "now" values so the cards match the situation.
    out[out.length - 1] = Reading(
      id: 'demo_${key}_now',
      ts: end,
      ph: now.ph,
      ec: now.ec,
      n: now.n,
      p: now.p,
      k: now.k,
      moisture: now.moist,
      om: 1.5,
      temp: now.temp,
      humidity: now.hum,
      source: 'device',
    );
    return out;
  }
}

final demoFarmers = [
  DemoFarmer(
    key: 'a',
    crop: 'wheat',
    soil: 'loamy',
    place: 'demo_place_sohar',
    lat: 24.35,
    lng: 56.71,
    area: 8,
    day: 46,
    season: 120,
    now: (ph: 6.8, ec: 0.9, n: 62, p: 34, k: 150, moist: 47, temp: 26, hum: 58),
    trend: 0.4,
    weather: const Weather(tMin: 19, tMax: 28, humidity: 58, rainToday: 0, rain3d: 0, sunHours: 9),
  ),
  DemoFarmer(
    key: 'b',
    crop: 'tomato',
    soil: 'sandy',
    place: 'demo_place_barka',
    lat: 23.68,
    lng: 57.88,
    area: 3,
    day: 30,
    season: 110,
    now: (ph: 7.2, ec: 1.4, n: 48, p: 28, k: 130, moist: 13, temp: 37, hum: 27),
    trend: -4.5,
    weather: const Weather(tMin: 27, tMax: 39, humidity: 27, rainToday: 0, rain3d: 0, sunHours: 11),
  ),
  DemoFarmer(
    key: 'c',
    crop: 'date_palm',
    soil: 'sandy',
    place: 'demo_place_nizwa',
    lat: 22.93,
    lng: 57.53,
    area: 12,
    day: 200,
    season: 365,
    now: (ph: 8.6, ec: 6.8, n: 40, p: 22, k: 120, moist: 34, temp: 31, hum: 35),
    trend: -1,
    weather: const Weather(tMin: 22, tMax: 33, humidity: 35, rainToday: 0, rain3d: 0, sunHours: 10),
  ),
  DemoFarmer(
    key: 'd',
    crop: 'maize',
    soil: 'loamy',
    place: 'demo_place_ibri',
    lat: 23.23,
    lng: 56.51,
    area: 6,
    day: 25,
    season: 100,
    now: (ph: 6.4, ec: 0.7, n: 16, p: 9, k: 62, moist: 42, temp: 29, hum: 45),
    trend: 0,
    weather: const Weather(tMin: 20, tMax: 31, humidity: 45, rainToday: 0.4, rain3d: 1.2, sunHours: 8),
  ),
];

/// The demo page: one card per sample farmer; tap to see their dashboard.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});
  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  @override
  void initState() {
    super.initState();
    Models.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(context.tr('demo_title')),
        const SizedBox(height: 6),
        Text(context.tr('demo_sub'), style: const TextStyle(color: C.muted, fontSize: 15)),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) {
            final cols = box.maxWidth >= 620 ? 2 : 1;
            final w = (box.maxWidth - 14 * (cols - 1)) / cols;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [for (final f in demoFarmers) SizedBox(width: w, child: _FarmerCard(farmer: f))],
            );
          },
        ),
        const SizedBox(height: 24),
      ],
    ),
  );
}

String _cropImage(String crop) => 'assets/crops/$crop.png';

class _FarmerCard extends StatelessWidget {
  const _FarmerCard({required this.farmer});
  final DemoFarmer farmer;

  @override
  Widget build(BuildContext context) {
    final f = farmer.field, r = farmer.readings().last;
    final ready = Models.loaded;
    final alerts = ready
        ? alertsFor(f, r, farmer.device, farmer.weather).where((a) => a.warning).length
        : 0;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DemoFarmScreen(farmer: farmer)),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(color: DashC.tealSoft, shape: BoxShape.circle),
                child: Image.asset(
                  _cropImage(farmer.crop),
                  errorBuilder: (context, e, s) => const Icon(Icons.grass, color: DashC.teal, size: 34),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('demo_${farmer.key}_name'),
                      style: headStyle(context.isAr, size: 22, color: C.text),
                    ),
                    Text(
                      '${context.tr('crop_${farmer.crop}')} · ${context.tr(farmer.place)}',
                      style: const TextStyle(color: C.muted, fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: DashC.amberSoft, borderRadius: BorderRadius.circular(20)),
                      child: Text(
                        context.tr('demo_${farmer.key}_case'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF6B4A00)),
                      ),
                    ),
                  ],
                ),
              ),
              Badge(
                isLabelVisible: alerts > 0,
                label: Text('$alerts'),
                backgroundColor: Tone.bad.fg,
                child: const Icon(Icons.notifications_none_rounded, color: C.olive),
              ),
              const SizedBox(width: 4),
              Icon(
                Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                color: C.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One sample farmer's Home: the same dashboard as the real app, on sample readings.
class DemoFarmScreen extends StatefulWidget {
  const DemoFarmScreen({super.key, required this.farmer});
  final DemoFarmer farmer;
  @override
  State<DemoFarmScreen> createState() => _DemoFarmScreenState();
}

class _DemoFarmScreenState extends State<DemoFarmScreen> {
  late final _readings = widget.farmer.readings();

  @override
  void initState() {
    super.initState();
    if (!Models.loaded) {
      Models.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fm = widget.farmer;
    final f = fm.field, r = _readings.last;
    final alerts = Models.loaded ? alertsFor(f, r, fm.device, fm.weather) : const <AppAlert>[];
    final warnings = alerts.where((a) => a.warning).toList()..sort((a, b) => a.rank.compareTo(b.rank));
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: DisplayTitle(context.tr('hi'), context.tr('demo_${fm.key}_name'))),
              _DemoBell(alerts: warnings),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusChip(context.tr('demo_badge'), Tone.ok),
              StatusChip(context.tr('device_online'), Tone.good),
              Text(
                '${context.tr('crop_${fm.crop}')} · ${context.tr('soil_${fm.soil}')} · ${context.tr(fm.place)}',
                style: const TextStyle(color: C.muted, fontSize: 14.5),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!Models.loaded)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else
            FarmDashboard(field: f, reading: r, history: _readings, weather: fm.weather),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// The bell for a demo farmer: the count of warnings; tap to list them.
class _DemoBell extends StatelessWidget {
  const _DemoBell({required this.alerts});
  final List<AppAlert> alerts;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: context.tr('demo_alerts'),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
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
                  decoration: BoxDecoration(color: a.tone.bg, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(a.titleKey, _args(context, a)),
                        style: TextStyle(fontWeight: FontWeight.w800, color: a.tone.fg),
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
      backgroundColor: Tone.bad.fg,
      child: Icon(
        alerts.isEmpty ? Icons.notifications_none_rounded : Icons.notifications_active_outlined,
        color: C.olive,
      ),
    ),
  );

  static Map<String, Object?> _args(BuildContext context, AppAlert a) => {
    for (final e in a.args.entries) e.key: e.value is DateTime ? timeAgo(context, e.value as DateTime) : e.value,
  };
}
