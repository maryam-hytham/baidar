import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../theme.dart';
import '../logic/reference.dart';
import '../widgets/common.dart';
import '../widgets/reference_table.dart';
import 'detail_common.dart';
import 'irrigation_screen.dart';

class FertilizerScreen extends StatelessWidget {
  const FertilizerScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) => DetailScaffold(
    fieldId: fieldId,
    photo: 'assets/photos/sprout.jpg',
    title1: context.tr('fertilizer'),
    builder: (context, f, r, w) {
      final a = analyze(f, r, w);
      final fert = a.fert;

      if (fert.locked) {
        final (mKey, mTone, mFill) = moistureLevel(r);
        return [
          InfoBanner(context.tr('fert_locked_banner'), tone: Tone.bad, icon: Icons.lock_outline),
          SectionCard(title: context.tr('why'), child: Text(context.tr('fert_why_locked', {'x': f0(r.moisture)}))),
          SectionCard(
            title: context.tr('what_first'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.tr('irrigate_then_wait')),
                gap12,
                OutlinedButton.icon(
                  onPressed: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => IrrigationScreen(fieldId: fieldId))),
                  icon: const Icon(Icons.water_drop_outlined),
                  label: Text(context.tr('open_irrigation')),
                ),
              ],
            ),
          ),
          SectionCard(
            title: context.tr('moisture'),
            trailing: StatusChip(context.tr(mKey), mTone),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Bar(mFill, C.irrFg),
                gap8,
                Text(context.tr('checks_again'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
              ],
            ),
          ),
        ];
      }

      final conf = confKey(fert.confidence);
      final crop = context.tr(cropById(f.crop).key);
      return [
        InfoBanner(context.tr('fert_ready_banner'), icon: Icons.check_circle_outline),
        SourceLine(r),
        if (fert.clipped.isNotEmpty) ClippedBanner(fert.clipped),

        // ---------- The answer ----------
        SectionCard(
          title: context.tr('best_fert'),
          trailing: StatusChip(context.tr(conf), confTone(conf)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(fert.bestKey!), style: displayStyle(context.isAr, size: 24, color: C.text)),
              const SizedBox(height: 4),
              Text(
                context.tr('conf_pct', {'p': (fert.confidence * 100).round()}),
                style: const TextStyle(color: C.muted),
              ),
              gap12,
              Text(context.tr('what_gives'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(context.tr(fert.whatKey!)),
              gap12,
              Text(context.tr('other_options'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (key, p) in fert.ranked.skip(1).take(2))
                    Chip(
                      label: Text('${context.tr(key)} · ${(p * 100).round()}%'),
                      backgroundColor: C.fertBg,
                      side: BorderSide.none,
                      labelStyle: const TextStyle(color: C.fertFg, fontWeight: FontWeight.w600, fontSize: 13.5),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ),
        ),

        // ---------- Why ----------
        SectionCard(title: context.tr('why_fert_title'), child: FactorList(fert.factors, f)),
        SectionCard(title: context.tr('your_readings'), child: ReferenceTable(refRows(fertSpecs, r))),

        // ---------- What was used ----------
        AppCard(
          dashed: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('fert_used', {'s': context.tr(soilById(f.soil).key), 'c': crop}),
                style: const TextStyle(color: C.muted, fontSize: 14.5),
              ),
              if (!fert.cropKnown) ...[
                const SizedBox(height: 4),
                Text(
                  context.tr('crop_not_in_model', {'c': crop}),
                  style: const TextStyle(color: C.muted, fontSize: 14.5),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                context.tr('fert_model_line', {'a': fertAccuracy.accuracy.toStringAsFixed(1)}),
                style: const TextStyle(color: C.muted, fontSize: 14.5),
              ),
            ],
          ),
        ),
      ];
    },
  );
}
