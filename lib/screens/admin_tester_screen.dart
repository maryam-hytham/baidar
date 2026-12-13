import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/weather.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/result_cards.dart';
import 'dashboard_screen.dart';
import 'history_screen.dart';

/// Admin Test lab. Who can open it is decided by the `admins` collection (see firestore.rules).
/// Tab 1 runs the REAL app on a test field of the admin's own account with simulated readings.
/// Tab 2 is a free-form model tester that saves nothing.
class AdminTesterScreen extends StatefulWidget {
  const AdminTesterScreen({super.key});
  @override
  State<AdminTesterScreen> createState() => _AdminTesterScreenState();
}

class _AdminTesterScreenState extends State<AdminTesterScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(context.tr('admin_title')),
        gap12,
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 0, label: Text(context.tr('adm_tab_scenarios'))),
            ButtonSegment(value: 1, label: Text(context.tr('adm_tab_free'))),
          ],
          selected: {_tab},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        gap12,
        _tab == 0 ? const _Scenarios() : const _FreeTest(),
        const SizedBox(height: 24),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Tab 1: scenarios on a real test field
// ---------------------------------------------------------------------------

const _testName = 'Test field (admin)';

class _Scenario {
  const _Scenario(this.key, this.icon, this.from, this.to);
  final String key;
  final IconData icon;

  /// Readings 24 hours ago and now; the series in between is interpolated.
  final Map<String, double> from, to;
}

const _scenarios = [
  _Scenario(
    'adm_sc_balanced',
    Icons.spa_outlined,
    {
      'ph': 6.8,
      'ec': 1.0,
      'n': 60.0,
      'p': 40.0,
      'k': 120.0,
      'moisture': 36.0,
      'om': 4.0,
      'temp': 26.0,
      'humidity': 55.0,
    },
    {
      'ph': 6.8,
      'ec': 1.0,
      'n': 58.0,
      'p': 40.0,
      'k': 118.0,
      'moisture': 33.0,
      'om': 4.0,
      'temp': 29.0,
      'humidity': 50.0,
    },
  ),
  _Scenario(
    'adm_sc_dry',
    Icons.wb_sunny_outlined,
    {
      'ph': 7.6,
      'ec': 3.0,
      'n': 45.0,
      'p': 30.0,
      'k': 90.0,
      'moisture': 38.0,
      'om': 1.5,
      'temp': 30.0,
      'humidity': 40.0,
    },
    {
      'ph': 7.8,
      'ec': 3.5,
      'n': 40.0,
      'p': 28.0,
      'k': 85.0,
      'moisture': 12.0,
      'om': 1.5,
      'temp': 41.0,
      'humidity': 18.0,
    },
  ),
  _Scenario(
    'adm_sc_poor',
    Icons.eco_outlined,
    {'ph': 4.8, 'ec': 1.2, 'n': 12.0, 'p': 6.0, 'k': 30.0, 'moisture': 28.0, 'om': 0.8, 'temp': 28.0, 'humidity': 45.0},
    {'ph': 4.6, 'ec': 1.3, 'n': 10.0, 'p': 5.0, 'k': 28.0, 'moisture': 26.0, 'om': 0.8, 'temp': 30.0, 'humidity': 42.0},
  ),
  _Scenario(
    'adm_sc_salty',
    Icons.grain,
    {
      'ph': 8.0,
      'ec': 3.0,
      'n': 50.0,
      'p': 35.0,
      'k': 100.0,
      'moisture': 30.0,
      'om': 2.0,
      'temp': 32.0,
      'humidity': 40.0,
    },
    {
      'ph': 8.4,
      'ec': 9.0,
      'n': 48.0,
      'p': 34.0,
      'k': 98.0,
      'moisture': 28.0,
      'om': 2.0,
      'temp': 34.0,
      'humidity': 38.0,
    },
  ),
];

class _Scenarios extends StatefulWidget {
  const _Scenarios();
  @override
  State<_Scenarios> createState() => _ScenariosState();
}

class _ScenariosState extends State<_Scenarios> {
  String? _fieldId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _find();
  }

  Future<List<Field>> _testFields() async => (await Db.fields().first).where((f) => f.name == _testName).toList();

  Future<void> _find() async {
    try {
      final f = await _testFields();
      if (mounted) setState(() => _fieldId = f.isEmpty ? null : f.first.id);
    } catch (_) {}
  }

  Future<void> _remove() async {
    for (final f in await _testFields()) {
      await Db.deleteHistoryOf(f.id);
      await Db.deleteField(f);
    }
  }

  /// 13 readings, two hours apart, ending now.
  List<Reading> _series(_Scenario s) {
    final now = DateTime.now();
    return [
      for (var i = 0; i <= 12; i++)
        () {
          final t = i / 12;
          double v(String k, int salt) {
            final a = s.from[k]!, b = s.to[k]!;
            final noise = math.sin(i * 1.7 + salt) * ((a + b) / 2).abs() * 0.015;
            return ((a + (b - a) * t + noise) * 10).round() / 10;
          }

          return Reading(
            ts: now.subtract(Duration(hours: (12 - i) * 2)),
            ph: v('ph', 1),
            ec: v('ec', 2),
            n: v('n', 3),
            p: v('p', 4),
            k: v('k', 5),
            moisture: v('moisture', 6),
            om: s.to['om']!,
            temp: v('temp', 7),
            humidity: v('humidity', 8),
            source: 'manual',
          );
        }(),
    ];
  }

  Future<void> _run(_Scenario s) async {
    setState(() => _busy = true);
    try {
      await Models.load();
      await _remove();
      final id = await Db.addField(
        name: _testName,
        lat: 24.36,
        lng: 56.75,
        area: 1,
        crop: crops.first.id,
        soil: soils[1].id,
        seasonStart: DateTime.now().subtract(const Duration(days: 30)),
        seasonDays: 120,
      );
      final f = await Db.getField(id);
      if (f != null) await Db.addReadings(f, _series(s));
      if (mounted) {
        setState(() => _fieldId = id);
        toast(context, context.tr('adm_ready'));
      }
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clean() async {
    setState(() => _busy = true);
    try {
      await _remove();
      if (mounted) {
        setState(() => _fieldId = null);
        toast(context, context.tr('adm_cleanup_done'));
      }
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Leaves the lab and shows the real app on the test field.
  void _openApp(int tab) {
    context.read<AppState>()
      ..selectField(_fieldId)
      ..setTab(tab);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  /// The detailed charts page (no longer a tab: Home is the dashboard now).
  void _openDashboard() {
    context.read<AppState>().selectField(_fieldId);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DashboardScreen()));
  }

  Widget _step(String key) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(context.tr(key), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
  );

  @override
  Widget build(BuildContext context) {
    final has = _fieldId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('adm_sc_intro'), style: const TextStyle(color: C.muted)),
        _step('adm_step_pick'),
        for (final s in _scenarios) ...[
          AppCard(
            onTap: _busy ? null : () => _run(s),
            child: Row(
              children: [
                Icon(s.icon, color: C.soilFg),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr(s.key), style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(context.tr('${s.key}_d'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
                    ],
                  ),
                ),
                if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
          ),
          gap8,
        ],
        _step('adm_step_open'),
        InfoBanner(
          context.tr(has ? 'adm_status_ready' : 'adm_status_none'),
          tone: has ? Tone.good : Tone.ok,
          icon: has ? Icons.check_circle_outline : Icons.info_outline,
        ),
        gap8,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonal(onPressed: has ? () => _openApp(0) : null, child: Text(context.tr('adm_open_home'))),
            FilledButton.tonal(
              onPressed: has ? () => _openDashboard() : null,
              child: Text(context.tr('adm_open_dash')),
            ),
            FilledButton.tonal(
              onPressed: has
                  ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen()))
                  : null,
              child: Text(context.tr('adm_open_history')),
            ),
          ],
        ),
        _step('adm_step_clean'),
        Text(context.tr('adm_clean_note'), style: const TextStyle(color: C.muted)),
        gap8,
        OutlinedButton.icon(
          onPressed: has && !_busy ? _clean : null,
          icon: const Icon(Icons.delete_outline),
          label: Text(context.tr('adm_cleanup')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: free-form model tester (saves nothing)
// ---------------------------------------------------------------------------

const _presets = <String, Map<String, String>>{
  'admin_preset_balanced': {
    'ph': '6.8',
    'ec': '1.0',
    'n': '60',
    'p': '40',
    'k': '120',
    'moisture': '35',
    'om': '4',
    'temp': '27',
    'humidity': '55',
  },
  'admin_preset_poor': {
    'ph': '4.5',
    'ec': '8',
    'n': '15',
    'p': '8',
    'k': '30',
    'moisture': '12',
    'om': '0.8',
    'temp': '38',
    'humidity': '25',
  },
  'admin_preset_desert': {
    'ph': '7.8',
    'ec': '4',
    'n': '60',
    'p': '40',
    'k': '40',
    'moisture': '25',
    'om': '1',
    'temp': '35',
    'humidity': '30',
  },
};

const _labelKey = {
  'ph': 'r_ph',
  'ec': 'r_ec',
  'n': 'r_n',
  'p': 'r_p',
  'k': 'r_k',
  'moisture': 'r_moisture',
  'om': 'r_om',
  'temp': 'r_temp',
  'humidity': 'r_humidity',
};

class _Out {
  _Out(this.a, this.soil, this.crop, this.liveWeather);
  final Analysis a;
  final SoilHealthResult? soil;
  final CropResult? crop;
  final bool liveWeather;
}

class _FreeTest extends StatefulWidget {
  const _FreeTest();
  @override
  State<_FreeTest> createState() => _FreeTestState();
}

class _FreeTestState extends State<_FreeTest> {
  final _c = {for (final k in _labelKey.keys) k: TextEditingController(text: _presets['admin_preset_balanced']![k])};
  final _lat = TextEditingController(text: '24.36'), _lng = TextEditingController(text: '56.75');
  String _crop = crops.first.id, _soil = soils[1].id;
  bool _live = true, _busy = false;
  _Out? _out;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _lat.dispose();
    _lng.dispose();
    super.dispose();
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  void _preset(String key) => setState(() {
    _presets[key]!.forEach((k, v) => _c[k]!.text = v);
    _out = null;
  });

  Future<void> _run() async {
    final v = {for (final e in _c.entries) e.key: _num(e.value)};
    final lat = _num(_lat), lng = _num(_lng);
    if (v.values.any((x) => x == null) || lat == null || lng == null) {
      toast(context, context.tr('err_number'));
      return;
    }
    setState(() => _busy = true);
    try {
      await Models.load();
      final f = Field(
        id: 'admin-test',
        name: 'Admin test',
        lat: lat,
        lng: lng,
        area: 1,
        crop: _crop,
        soil: _soil,
        seasonStart: DateTime.now(),
        seasonDays: 120,
      );
      final r = Reading(
        ts: DateTime.now(),
        ph: v['ph']!,
        ec: v['ec']!,
        n: v['n']!,
        p: v['p']!,
        k: v['k']!,
        moisture: v['moisture']!,
        om: v['om']!,
        temp: v['temp']!,
        humidity: v['humidity']!,
        source: 'manual',
      );
      final w = _live ? await WeatherService.get(lat, lng) : null;
      final rain = _live ? await WeatherService.annualRain(lat, lng) : null;
      final out = _Out(analyze(f, r, w), analyzeSoilHealth(r), analyzeCrop(f, r, rain), w != null);
      if (mounted) setState(() => _out = out);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String k) => TextField(
    controller: _c[k],
    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
    decoration: InputDecoration(labelText: context.tr(_labelKey[k]!)),
  );

  Widget _pair(Widget a, Widget b) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final o = _out;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('admin_intro'), style: const TextStyle(color: C.muted)),
        gap12,
        Wrap(
          spacing: 8,
          children: [
            for (final k in _presets.keys) ActionChip(label: Text(context.tr(k)), onPressed: () => _preset(k)),
          ],
        ),
        gap12,
        _pair(_field('ph'), _field('ec')),
        _pair(_field('n'), _field('p')),
        _pair(_field('k'), _field('moisture')),
        _pair(_field('om'), _field('temp')),
        _pair(_field('humidity'), const SizedBox.shrink()),
        _pair(
          DropdownButtonFormField<String>(
            initialValue: _crop,
            decoration: InputDecoration(labelText: context.tr('admin_crop')),
            items: [for (final c in crops) DropdownMenuItem(value: c.id, child: Text(context.tr(c.key)))],
            onChanged: (x) => setState(() => _crop = x ?? _crop),
          ),
          DropdownButtonFormField<String>(
            initialValue: _soil,
            decoration: InputDecoration(labelText: context.tr('admin_soil')),
            items: [for (final s in soils) DropdownMenuItem(value: s.id, child: Text(context.tr(s.key)))],
            onChanged: (x) => setState(() => _soil = x ?? _soil),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('admin_live')),
          subtitle: Text(context.tr('admin_live_sub')),
          value: _live,
          onChanged: (x) => setState(() => _live = x),
        ),
        if (_live)
          _pair(
            TextField(
              controller: _lat,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(labelText: context.tr('admin_lat')),
            ),
            TextField(
              controller: _lng,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(labelText: context.tr('admin_lng')),
            ),
          ),
        FilledButton.icon(
          onPressed: _busy ? null : _run,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.play_arrow),
          label: Text(context.tr('admin_run')),
        ),
        if (o != null) ...[
          gap12,
          InfoBanner(context.tr('admin_nothing_saved'), tone: Tone.ok, icon: Icons.info_outline),
          gap8,
          ResultCards(analysis: o.a, soil: o.soil, crop: o.crop, liveWeather: o.liveWeather),
        ],
      ],
    );
  }
}
