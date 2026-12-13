import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../screens/detail_common.dart' show Bullets;
import '../theme.dart';
import 'common.dart';

/// The four model answers as cards, for the Quick check and the admin Test lab
/// (the real screens for a field show more: weather, charts and History).
class ResultCards extends StatelessWidget {
  const ResultCards({
    super.key,
    this.analysis,
    this.soil,
    this.crop,
    this.liveWeather = false,
    this.showIrrigation = true,
    this.showFertilizer = true,
  });
  final Analysis? analysis;
  final SoilHealthResult? soil;
  final CropResult? crop;
  final bool liveWeather, showIrrigation, showFertilizer;

  @override
  Widget build(BuildContext context) {
    final comma = context.isAr ? '، ' : ', ';
    final a = analysis;
    final cards = <Widget>[
      if (a != null && showIrrigation)
        SectionCard(
          title: context.tr('irrigation'),
          trailing: StatusChip(context.tr(a.irr.level.key), a.irr.level.tone),
          child: Text(
            '${context.tr('conf_pct', {'p': (a.irr.confidence * 100).round()})}\n'
            '${context.tr(liveWeather ? 'qc_weather_live' : 'qc_weather_default')}',
            style: const TextStyle(color: C.muted),
          ),
        ),
      if (a != null && showFertilizer)
        SectionCard(
          title: context.tr('fertilizer'),
          trailing: a.fert.locked
              ? StatusChip(context.tr('water_first'), Tone.warn)
              : StatusChip(context.tr(a.fert.bestKey!), Tone.good),
          child: a.fert.locked
              ? Text(context.tr('water_first'), style: const TextStyle(color: C.muted))
              : Bullets([for (final (k, p) in a.fert.ranked.take(3)) '${context.tr(k)}$comma${(p * 100).round()}%']),
        ),
      if (soil case final s?)
        SectionCard(
          title: context.tr('soil_health'),
          trailing: StatusChip(context.tr(s.cls.key), s.cls.tone),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(s.cls.whenKey), style: const TextStyle(fontWeight: FontWeight.w700)),
              if (s.score != null) ...[
                gap8,
                Text(
                  '${context.tr('soil_score')}: ${s.score!.round()} / 100',
                  style: headStyle(context.isAr, size: 24, color: s.cls.tone.fg),
                ),
              ],
              gap8,
              Text(context.tr(s.cls.whyKey)),
              if (s.omAssumed) ...[gap8, Text(context.tr('sh_om_assumed'), style: const TextStyle(color: C.muted))],
              gap12,
              Bullets([for (final (c, p) in s.ranked) '${context.tr(c.key)}$comma${(p * 100).round()}%']),
            ],
          ),
        ),
      if (crop case final cr?)
        SectionCard(
          title: context.tr('crop_rec'),
          trailing: StatusChip(context.tr(cr.bestKey), Tone.good),
          child: Bullets([
            for (final (k, p) in cr.ranked.take(3)) '${context.tr(k)}$comma${(p * 100).round()}%',
            '${context.tr('r_rain_year')}: ${f0(cr.rainfall)} mm (${context.tr(cr.liveRain ? 'src_rain_year' : 'src_rain_default')})',
          ]),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[if (i > 0) gap8, cards[i]],
      ],
    );
  }
}
