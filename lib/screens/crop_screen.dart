import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/weather.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_common.dart';

/// Crop Recommendation: which of the 13 crops in the model suits the field's soil and climate.
class CropScreen extends StatelessWidget {
  const CropScreen({super.key, required this.fieldId});
  final String fieldId;

  @override
  Widget build(BuildContext context) => DetailScaffold(
    fieldId: fieldId,
    title1: context.tr('crop_title1'),
    title2: context.tr('crop_title2'),
    builder: (context, f, r, w) {
      if (Models.crop == null) {
        return [InfoBanner(context.tr('model_unavailable'), tone: Tone.warn, icon: Icons.info_outline)];
      }
      // Annual rainfall is looked up once a day per place and cached.
      return [_CropBody(field: f, reading: r)];
    },
  );
}

class _CropBody extends StatefulWidget {
  const _CropBody({required this.field, required this.reading});
  final Field field;
  final Reading reading;
  @override
  State<_CropBody> createState() => _CropBodyState();
}

class _CropBodyState extends State<_CropBody> {
  late Future<double?> _rain = WeatherService.annualRain(widget.field.lat, widget.field.lng);

  @override
  void didUpdateWidget(_CropBody old) {
    super.didUpdateWidget(old);
    if (old.field.lat != widget.field.lat || old.field.lng != widget.field.lng) {
      _rain = WeatherService.annualRain(widget.field.lat, widget.field.lng);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<double?>(
    future: _rain,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final f = widget.field, r = widget.reading;
      final res = analyzeCrop(f, r, snap.data);
      if (res == null) {
        return InfoBanner(context.tr('model_unavailable'), tone: Tone.warn, icon: Icons.info_outline);
      }
      final conf = confKey(res.confidence);
      final acc = extraAccuracy(Models.crop)!;
      final comma = context.isAr ? '، ' : ', ';
      final others = res.ranked.skip(1).take(2).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SourceLine(r),
          if (res.clipped.isNotEmpty) ...[gap8, ClippedBanner(res.clipped)],
          gap8,

          // ---------- The answer ----------
          SectionCard(
            title: context.tr('cr_best'),
            trailing: StatusChip(context.tr(conf), confTone(conf)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(res.bestKey),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
                      ),
                    ),
                    CropPicture(res.bestKey, size: 84),
                  ],
                ),
                gap8,
                Text(
                  context.tr('conf_pct', {'p': (res.confidence * 100).round()}),
                  style: const TextStyle(color: C.muted),
                ),
                if (others.isNotEmpty) ...[
                  gap12,
                  Text(context.tr('cr_others'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Bullets([for (final (k, p) in others) '${context.tr(k)}$comma${(p * 100).round()}%']),
                ],
              ],
            ),
          ),
          gap8,

          // ---------- Your crop ----------
          SectionCard(
            title: context.tr('cr_yours_title'),
            child: Text(
              res.ownProb == null
                  ? context.tr('cr_yours_none', {'c': context.tr(cropById(f.crop).key)})
                  : context.tr('cr_yours', {'c': context.tr(cropById(f.crop).key), 'p': (res.ownProb! * 100).round()}),
            ),
          ),
          gap8,

          // ---------- Why ----------
          if (res.factors.isNotEmpty) ...[
            SectionCard(
              title: context.tr('cr_why_title'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('model_looked'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Bullets([for (final x in res.factors) _factorLine(context, x)]),
                ],
              ),
            ),
            gap8,
          ],

          // ---------- Readings used ----------
          SectionCard(
            title: context.tr('your_readings'),
            child: ReadingsGrid([
              (context.tr('r_n'), '${f0(res.values[0])} mg/kg'),
              (context.tr('r_p'), '${f0(res.values[1])} mg/kg'),
              (context.tr('r_k'), '${f0(res.values[2])} mg/kg'),
              (context.tr('r_temp'), '${f1(res.values[3])} °C'),
              (context.tr('r_humidity'), '${f0(res.values[4])} %'),
              (context.tr('r_ph'), f1(res.values[5])),
              (context.tr('r_rain_year'), '${f0(res.rainfall)} mm'),
            ]),
          ),
          gap8,

          // ---------- What was used ----------
          SectionCard(
            title: context.tr('how_worked'),
            child: Text(
              context.tr('cr_model_line', {
                'a': acc.accuracy.toStringAsFixed(1),
                'r': f0(res.rainfall),
                'src': context.tr(res.liveRain ? 'src_rain_year' : 'src_rain_default'),
              }),
              style: const TextStyle(color: C.muted),
            ),
          ),
        ],
      );
    },
  );

  static String _factorLine(BuildContext context, Factor x) {
    final label = context.tr(featureLabelKey[x.feature] ?? x.feature);
    final dec = x.feature == 'ph' ? 1 : 0;
    return '$label: ${x.value.toStringAsFixed(dec)}';
  }
}
