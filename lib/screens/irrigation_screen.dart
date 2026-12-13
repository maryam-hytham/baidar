import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../theme.dart';
import '../logic/reference.dart';
import '../widgets/common.dart';
import '../widgets/reference_table.dart';
import 'detail_common.dart';

class IrrigationScreen extends StatelessWidget {
  const IrrigationScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) => DetailScaffold(
    fieldId: fieldId,
    photo: 'assets/photos/irrigation.jpg',
    title1: context.tr('irrigation'),
    builder: (context, f, r, w) {
      final irr = analyzeIrrigation(f, r, w);
      final crop = context.tr(cropById(f.crop).key);
      final conf = confKey(irr.confidence);
      return [
        SourceLine(r),
        if (irr.inputs.clipped.isNotEmpty) ClippedBanner(irr.inputs.clipped),

        // ---------- The answer ----------
        SectionCard(
          title: context.tr('watering'),
          trailing: StatusChip(context.tr(irr.level.key), irr.level.tone),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScaleBar(tones: const [Tone.good, Tone.ok, Tone.warn, Tone.bad], active: irr.level.index, width: 52),
              gap8,
              ScaleLabels(const ['irr_none', 'irr_low', 'irr_medium', 'irr_urgent'], irr.level.index),
              gap12,
              Text(context.tr(irr.level.whenKey), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              gap8,
              Row(
                children: [
                  Text(
                    context.tr('conf_pct', {'p': (irr.confidence * 100).round()}),
                    style: const TextStyle(color: C.muted),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(context.tr(conf), confTone(conf)),
                ],
              ),
            ],
          ),
        ),

        // ---------- Why ----------
        SectionCard(
          title: context.tr('why_irr_title'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(irr.level.whyKey, {'m': f0(r.moisture)})),
              if (irr.factors.isNotEmpty) ...[gap12, FactorList(irr.factors, f)],
            ],
          ),
        ),
        SectionCard(
          title: context.tr('your_readings'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ReferenceTable(refRows(irrSpecs, r)),
              gap12,
              Text(
                context.tr('fert_used', {'s': context.tr(soilById(f.soil).key), 'c': crop}),
                style: const TextStyle(color: C.muted, fontSize: 14.5),
              ),
            ],
          ),
        ),

        // ---------- Weather (Open-Meteo) ----------
        if (w != null) WeatherCard(w),

        // ---------- What was used ----------
        SectionCard(
          title: context.tr('how_worked'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('irr_model_line', {
                  'a': irrAccuracy.accuracy.toStringAsFixed(1),
                  'r': f1(irr.inputs.rainfall),
                  's': f1(irr.inputs.sunHours),
                  'src': context.tr(irr.inputs.liveWeather ? 'src_weather' : 'src_default'),
                }),
                style: const TextStyle(color: C.muted),
              ),
              if (!irr.inputs.cropKnown) ...[
                const SizedBox(height: 4),
                Text(context.tr('crop_not_in_model', {'c': crop}), style: const TextStyle(color: C.muted)),
              ],
            ],
          ),
        ),
      ];
    },
  );
}
