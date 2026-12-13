import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_common.dart';

/// Soil Health: Healthy / Stressed / Nutrient deficient / Critical, from the Soil Health model.
class SoilHealthScreen extends StatelessWidget {
  const SoilHealthScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) {
    final words = context.tr('soil_health').split(' ');
    return DetailScaffold(
      fieldId: fieldId,
      title1: words.first,
      title2: words.skip(1).join(' '),
      builder: (context, f, r, w) {
        final res = analyzeSoilHealth(r);
        if (res == null) {
          return [InfoBanner(context.tr('model_unavailable'), tone: Tone.warn, icon: Icons.info_outline)];
        }
        final conf = confKey(res.confidence);
        final acc = extraAccuracy(Models.soilHealth)!;
        final comma = context.isAr ? '، ' : ', ';
        return [
          SourceLine(r),
          if (res.clipped.isNotEmpty) ClippedBanner(res.clipped),
          if (res.omAssumed) InfoBanner(context.tr('sh_om_assumed'), tone: Tone.warn, icon: Icons.science_outlined),

          // ---------- The answer ----------
          SectionCard(
            title: context.tr('sh_result'),
            trailing: StatusChip(context.tr(res.cls.key), res.cls.tone),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(res.cls.whenKey), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (res.score != null) ...[
                  gap8,
                  Text(
                    '${context.tr('soil_score')}: ${res.score!.round()} / 100',
                    style: headStyle(context.isAr, size: 24, color: res.cls.tone.fg),
                  ),
                ],
                gap8,
                Row(
                  children: [
                    Text(
                      context.tr('conf_pct', {'p': (res.confidence * 100).round()}),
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
            title: context.tr('sh_why_title'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(res.cls.whyKey)),
                if (res.factors.isNotEmpty) ...[
                  gap12,
                  Text(context.tr('model_looked'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Bullets([for (final x in res.factors) _factorLine(context, x)]),
                ],
              ],
            ),
          ),

          // ---------- Readings used ----------
          SectionCard(
            title: context.tr('your_readings'),
            child: ReadingsGrid([
              (context.tr('r_ph'), f1(res.values[0])),
              (context.tr('r_ec'), '${f1(res.values[1])} dS/m'),
              (context.tr('r_om'), '${f1(res.values[2])}${res.omAssumed ? ' *' : ''}'),
              (context.tr('r_moisture'), f0(res.values[3])),
              (context.tr('r_p'), '${f0(res.values[4])} mg/kg'),
              (context.tr('r_k'), '${f0(res.values[5])} mg/kg'),
            ]),
          ),

          // ---------- All classes ----------
          SectionCard(
            title: context.tr('sh_probs'),
            child: Bullets([
              for (final (c, p) in res.ranked) '${context.tr(c.key)}$comma${(p * 100).round()}%',
            ]),
          ),

          // ---------- What was used ----------
          SectionCard(
            title: context.tr('how_worked'),
            child: Text(
              context.tr('sh_model_line', {'a': acc.accuracy.toStringAsFixed(1)}),
              style: const TextStyle(color: C.muted),
            ),
          ),
        ];
      },
    );
  }

  static String _factorLine(BuildContext context, Factor x) {
    final label = context.tr(featureLabelKey[x.feature] ?? x.feature);
    return '$label: ${x.value.toStringAsFixed(x.feature == 'ph' || x.feature == 'ec' || x.feature == 'om' ? 1 : 0)}';
  }
}
