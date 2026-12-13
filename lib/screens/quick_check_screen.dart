import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/result_cards.dart';

/// The four things a farmer can ask without a field or a device.
enum QuickTool { soil, crop, irrigation, fertilizer }

extension QuickToolX on QuickTool {
  String get titleKey => switch (this) {
    QuickTool.soil => 'soil_health',
    QuickTool.crop => 'crop_rec',
    QuickTool.irrigation => 'irrigation',
    QuickTool.fertilizer => 'fertilizer',
  };
  IconData get icon => switch (this) {
    QuickTool.soil => Icons.layers_outlined,
    QuickTool.crop => Icons.eco_outlined,
    QuickTool.irrigation => Icons.water_drop_outlined,
    QuickTool.fertilizer => Icons.spa_outlined, // same icons as the AI readings cards
  };
  Color get accent => switch (this) {
    QuickTool.soil => C.soilFg,
    QuickTool.crop => C.cropFg,
    QuickTool.irrigation => C.irrFg,
    QuickTool.fertilizer => C.fertFg,
  };
  Color get bg => switch (this) {
    QuickTool.soil => C.soilBg,
    QuickTool.crop => C.cropBg,
    QuickTool.irrigation => C.irrBg,
    QuickTool.fertilizer => C.fertBg,
  };

  /// What the person is asked for, in order. Anything not asked is not used by that model.
  List<String> get inputs => switch (this) {
    QuickTool.soil => ['ph', 'ec', 'om', 'moisture', 'p', 'k'],
    QuickTool.crop => ['n', 'p', 'k', 'temp', 'humidity', 'ph', 'rain'],
    QuickTool.irrigation => ['moisture', 'temp', 'humidity'],
    QuickTool.fertilizer => ['n', 'p', 'k', 'moisture', 'temp', 'humidity'],
  };
  bool get needsCropAndSoil => this == QuickTool.irrigation || this == QuickTool.fertilizer;
}

const _labelKey = {
  'ph': 'r_ph',
  'ec': 'r_ec',
  'om': 'r_om',
  'n': 'r_n',
  'p': 'r_p',
  'k': 'r_k',
  'moisture': 'r_moisture',
  'temp': 'r_temp',
  'humidity': 'r_humidity',
  'rain': 'r_rain_year',
};
const _unit = {
  'ph': '',
  'ec': 'dS/m',
  'om': '%',
  'n': 'mg/kg',
  'p': 'mg/kg',
  'k': 'mg/kg',
  'moisture': '%',
  'temp': '°C',
  'humidity': '%',
  'rain': 'mm',
};
const _range = {
  'ph': (0.0, 14.0),
  'ec': (0.0, 30.0),
  'om': (0.0, 100.0),
  'n': (0.0, 3000.0),
  'p': (0.0, 3000.0),
  'k': (0.0, 5000.0),
  'moisture': (0.0, 100.0),
  'temp': (-20.0, 60.0),
  'humidity': (0.0, 100.0),
  'rain': (0.0, 5000.0),
};
const _optional = {'om', 'rain'};

/// Type what you measured, get an answer. No field, no device, nothing saved.
class QuickCheckScreen extends StatefulWidget {
  const QuickCheckScreen({super.key, required this.tool});
  final QuickTool tool;
  @override
  State<QuickCheckScreen> createState() => _QuickCheckScreenState();
}

class _QuickCheckScreenState extends State<QuickCheckScreen> {
  late final _c = {for (final k in widget.tool.inputs) k: TextEditingController()};
  String _crop = crops.first.id, _soil = soils[1].id;
  bool _busy = false;
  Widget? _result;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run() async {
    final v = <String, double?>{};
    for (final e in _c.entries) {
      final text = e.value.text.trim().replaceAll(',', '.');
      if (text.isEmpty && _optional.contains(e.key)) {
        v[e.key] = null;
        continue;
      }
      final x = double.tryParse(text);
      if (x == null) {
        toast(context, context.tr('err_number'));
        return;
      }
      final r = _range[e.key]!;
      if (x < r.$1 || x > r.$2) {
        toast(
          context,
          '${context.tr(_labelKey[e.key]!)}: ${context.tr('err_range')} ${r.$1.toStringAsFixed(0)}–${r.$2.toStringAsFixed(0)}',
        );
        return;
      }
      v[e.key] = x;
    }
    setState(() => _busy = true);
    try {
      await Models.load();
      // Values that are not asked for are not used by this tool's model.
      final f = Field(
        id: 'quick-check',
        name: 'Quick check',
        lat: 24.36,
        lng: 56.75,
        area: 1,
        crop: widget.tool.needsCropAndSoil ? _crop : crops.first.id,
        soil: widget.tool.needsCropAndSoil ? _soil : soils[1].id,
        seasonStart: DateTime.now(),
        seasonDays: 120,
      );
      final r = Reading(
        ts: DateTime.now(),
        ph: v['ph'] ?? 7,
        ec: v['ec'] ?? 1,
        n: v['n'] ?? 60,
        p: v['p'] ?? 40,
        k: v['k'] ?? 120,
        moisture: v['moisture'] ?? 30,
        om: v['om'] ?? 1.5,
        temp: v['temp'] ?? 28,
        humidity: v['humidity'] ?? 55,
        // 'manual' = organic matter was typed in; anything else makes the soil health result say it is assumed.
        source: widget.tool == QuickTool.soil && v['om'] == null ? 'quick' : 'manual',
      );
      final Widget result = switch (widget.tool) {
        QuickTool.soil => ResultCards(soil: analyzeSoilHealth(r)),
        QuickTool.crop => ResultCards(crop: analyzeCrop(f, r, v['rain'])),
        QuickTool.irrigation => ResultCards(analysis: analyze(f, r), showFertilizer: false),
        QuickTool.fertilizer => ResultCards(analysis: analyze(f, r), showIrrigation: false),
      };
      if (mounted) setState(() => _result = result);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String k) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: _c[k],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: context.tr(_labelKey[k]!) + (_optional.contains(k) ? ' (${context.tr('qc_optional')})' : ''),
        suffixText: _unit[k],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = widget.tool;
    final words = context.tr(t.titleKey).split(' ');
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(words.first, words.length > 1 ? words.skip(1).join(' ') : null),
          gap8,
          Text(context.tr('qc_intro'), style: const TextStyle(color: C.muted)),
          gap12,
          for (final k in t.inputs) _field(k),
          if (t == QuickTool.soil)
            Text(context.tr('qc_om_blank'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
          if (t == QuickTool.crop)
            Text(context.tr('qc_rain_blank'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
          if (t.needsCropAndSoil) ...[
            DropdownButtonFormField<String>(
              initialValue: _crop,
              decoration: InputDecoration(labelText: context.tr('admin_crop')),
              items: [for (final c in crops) DropdownMenuItem(value: c.id, child: Text(context.tr(c.key)))],
              onChanged: (x) => setState(() => _crop = x ?? _crop),
            ),
            gap12,
            DropdownButtonFormField<String>(
              initialValue: _soil,
              decoration: InputDecoration(labelText: context.tr('admin_soil')),
              items: [for (final s in soils) DropdownMenuItem(value: s.id, child: Text(context.tr(s.key)))],
              onChanged: (x) => setState(() => _soil = x ?? _soil),
            ),
          ],
          gap12,
          FilledButton.icon(
            onPressed: _busy ? null : _run,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check),
            label: Text(context.tr('qc_run')),
          ),
          if (_result != null) ...[
            gap12,
            InfoBanner(context.tr('qc_not_saved'), tone: Tone.ok, icon: Icons.info_outline),
            gap8,
            _result!,
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
