import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';

typedef DetailBuilder = List<Widget> Function(BuildContext context, Field field, Reading reading, Weather? weather);

/// Frame for Soil / Crop / Fertilizer / Irrigation pages.
class DetailScaffold extends StatelessWidget {
  const DetailScaffold({
    super.key,
    required this.fieldId,
    required this.title1,
    this.title2,
    required this.builder,
    this.photo,
  });
  final String fieldId, title1;
  final String? title2;

  /// Optional photo strip under the title.
  final String? photo;
  final DetailBuilder builder;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(title1, title2),
        gap12,
        if (photo != null) ...[PhotoBanner(photo!, height: 110), gap12],
        FieldScope(
          fieldId: fieldId,
          builder: (context, f, r, w) => r == null
              ? EmptyState(
                  icon: Icons.sensors_off_outlined,
                  title: context.tr('no_data'),
                  body: context.tr('no_reading_detail'),
                  action: OutlinedButton.icon(
                    onPressed: () => showManualEntry(context, f, null),
                    icon: const Icon(Icons.edit_note),
                    label: Text(context.tr('enter_by_hand')),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final w in builder(context, f, r, w)) ...[w, gap8],
                  ],
                ),
        ),
      ],
    ),
  );
}

/// Placeholder page for a result whose model has not been added yet.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title1, this.title2, required this.icon});
  final String title1;
  final String? title2;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(title1, title2),
        gap12,
        EmptyState(icon: icon, title: context.tr('model_soon_title'), body: context.tr('model_soon_body')),
      ],
    ),
  );
}

/// "Healthy · Stressed · Needs nutrients · Critical" with the active one bold.
class ScaleLabels extends StatelessWidget {
  const ScaleLabels(this.keys, this.active, {super.key});
  final List<String> keys;
  final int active;
  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const TextSpan(text: ' · '),
          TextSpan(
            text: context.tr(keys[i]),
            style: TextStyle(
              fontWeight: i == active ? FontWeight.w800 : FontWeight.w400,
              color: i == active ? C.text : C.muted,
            ),
          ),
        ],
      ],
    ),
  );
}

class Bullets extends StatelessWidget {
  const Bullets(this.items, {super.key});
  final List<String> items;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final s in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Icon(Icons.circle, size: 6, color: C.oliveSoft),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(s)),
            ],
          ),
        ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Manual entry ("Enter values by hand")
// ---------------------------------------------------------------------------

Future<void> showManualEntry(BuildContext context, Field field, Reading? last) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (_) => _ManualEntrySheet(field: field, last: last),
);

class _ManualEntrySheet extends StatefulWidget {
  const _ManualEntrySheet({required this.field, this.last});
  final Field field;
  final Reading? last;
  @override
  State<_ManualEntrySheet> createState() => _ManualEntrySheetState();
}

class _ManualEntrySheetState extends State<_ManualEntrySheet> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  bool _busy = false;

  static const _keys = ['ph', 'ec', 'n', 'p', 'k', 'moisture', 'om', 'temp', 'humidity'];
  static const _labels = ['r_ph', 'r_ec', 'r_n', 'r_p', 'r_k', 'r_moisture', 'r_om', 'r_temp', 'r_humidity'];

  @override
  void initState() {
    super.initState();
    final l = widget.last;
    final v = l == null
        ? const <double?>[null, null, null, null, null, null, null, null, null]
        : [l.ph, l.ec, l.n, l.p, l.k, l.moisture, l.om, l.temp, l.humidity];
    _c = {
      for (var i = 0; i < _keys.length; i++) _keys[i]: TextEditingController(text: v[i] == null ? '' : _fmt(v[i]!)),
    };
  }

  String _fmt(double d) => d % 1 == 0 ? d.toStringAsFixed(0) : d.toStringAsFixed(1);

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    double v(String k) => double.parse(_c[k]!.text.trim().replaceAll(',', '.'));
    setState(() => _busy = true);
    try {
      await Db.addReading(
        widget.field,
        Reading(
          ts: DateTime.now(),
          ph: v('ph'),
          ec: v('ec'),
          n: v('n'),
          p: v('p'),
          k: v('k'),
          moisture: v('moisture'),
          om: v('om'),
          temp: v('temp'),
          humidity: v('humidity'),
          source: 'manual',
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        toast(context, context.tr('err_generic'));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('manual_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
            Text(context.tr('manual_sub'), style: const TextStyle(color: C.muted)),
            gap8,
            LayoutBuilder(
              builder: (context, c) {
                final w = (c.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  children: [
                    for (var i = 0; i < _keys.length; i++)
                      SizedBox(
                        width: w,
                        child: TextFormField(
                          controller: _c[_keys[i]],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(labelText: context.tr(_labels[i])),
                          validator: (s) => double.tryParse((s ?? '').trim().replaceAll(',', '.')) == null
                              ? context.tr('err_number')
                              : null,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('save'))),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Explanations
// ---------------------------------------------------------------------------

/// "Nitrogen: 30 mg/kg (Low)", "Crop: Wheat" … for one model factor.
String factorText(BuildContext context, Factor f, Field field) {
  final v = f0(f.value);
  return switch (f.feature) {
    'soil' => context.tr('fx_soil', {'v': context.tr(soilById(field.soil).key)}),
    'crop' => context.tr('fx_crop', {'v': context.tr(cropById(field.crop).key)}),
    'n' || 'p' || 'k' => context.tr('fx_${f.feature}', {'v': v, 'b': context.tr(bandFor(f.feature, f.value).key)}),
    _ => context.tr('fx_${f.feature}', {'v': v}),
  };
}

/// Reading label keys per model feature.
const featureLabelKey = {
  'n': 'r_n',
  'p': 'r_p',
  'k': 'r_k',
  'temp': 'r_temp',
  'hum': 'r_humidity',
  'moist': 'r_moisture',
  'ph': 'r_ph',
  'ec': 'r_ec',
  'om': 'r_om',
  'rain': 'r_rain_year',
};

/// "What the model looked at most:" + bullet list.
class FactorList extends StatelessWidget {
  const FactorList(this.factors, this.field, {super.key});
  final List<Factor> factors;
  final Field field;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(context.tr('model_looked'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Bullets([for (final f in factors) factorText(context, f, field)]),
    ],
  );
}

/// Warning when sensor values had to be limited to the model's range.
class ClippedBanner extends StatelessWidget {
  const ClippedBanner(this.clipped, {super.key});
  final List<String> clipped;
  @override
  Widget build(BuildContext context) => InfoBanner(
    context.tr('clipped_note', {
      'list': clipped.map((f) => context.tr(featureLabelKey[f] ?? f)).join(context.isAr ? '، ' : ', '),
    }),
    tone: Tone.warn,
    icon: Icons.sensors_outlined,
  );
}

/// Today's weather for the field (Open-Meteo), as used by the irrigation model.
class WeatherCard extends StatelessWidget {
  const WeatherCard(this.w, {super.key});
  final Weather w;
  @override
  Widget build(BuildContext context) => SectionCard(
    title: context.tr('weather_today'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReadingsGrid([
          (context.tr('w_temp'), '${f0(w.tMin)}–${f0(w.tMax)} °C'),
          (context.tr('w_rain'), '${f1(w.rainToday)} mm'),
          (context.tr('w_sun'), w.sunHours == null ? '—' : '${f1(w.sunHours!)} h'),
          (context.tr('w_rain48'), '${f1(w.rain48h)} mm'),
        ]),
        gap8,
        Text(context.tr('w_source'), style: const TextStyle(color: C.muted, fontSize: 13.5)),
      ],
    ),
  );
}
