import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/thingspeak.dart';
import '../services/weather.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/farm_dashboard.dart';
import 'add_field_screen.dart';
import 'crop_screen.dart';
import 'dashboard_screen.dart';
import 'fertilizer_screen.dart';
import 'irrigation_screen.dart';
import 'pair_device_screen.dart';
import 'shell.dart';
import 'soil_health_screen.dart';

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
                        onPressed: () => context.read<AppState>().setTab(1),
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

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final device = devices.where((d) => d.id == field.deviceId).firstOrNull;
    final hasDevice = field.deviceId != null;
    final stale = r != null && !r.fresh && !r.manual; // the device went quiet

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

        // ---------- The dashboard: live models first, on-request models after ----------
        if (r != null) _LiveDashboard(field: field, reading: r, weather: weather),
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

/// Streams the last 7 days of readings for the charts and gives them to the dashboard.
class _LiveDashboard extends StatefulWidget {
  const _LiveDashboard({required this.field, required this.reading, required this.weather});
  final Field field;
  final Reading reading;
  final Weather? weather;
  @override
  State<_LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<_LiveDashboard> {
  late Stream<List<Reading>> _week;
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
    _week = Db.readingsSince(f.id, DateTime.now().subtract(const Duration(days: 7)));
    _rain = null;
    WeatherService.annualRain(f.lat, f.lng).then((v) {
      if (mounted && f.id == widget.field.id) setState(() => _rain = v);
    });
  }

  void _push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final id = widget.field.id;
    return StreamBuilder<List<Reading>>(
      stream: _week,
      builder: (context, snap) => FarmDashboard(
        field: widget.field,
        reading: widget.reading,
        history: snap.data ?? const [],
        weather: widget.weather,
        annualRain: _rain,
        links: DashLinks(
          soil: () => _push(SoilHealthScreen(fieldId: id)),
          water: () => _push(IrrigationScreen(fieldId: id)),
          fertilizer: () => _push(FertilizerScreen(fieldId: id)),
          crop: () => _push(CropScreen(fieldId: id)),
          moreCharts: () => _push(const DashboardScreen()),
        ),
      ),
    );
  }
}
