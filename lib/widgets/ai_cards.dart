import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../screens/crop_screen.dart';
import '../screens/fertilizer_screen.dart';
import '../screens/irrigation_screen.dart';
import '../screens/soil_health_screen.dart';
import '../services/weather.dart';
import '../theme.dart';
import 'common.dart';

/// The four AI models as coloured cards: soil health (score out of 100), crop (a drawing of the best crop),
/// fertilizer and irrigation. Shown on the Dashboard under "AI readings".
class AiReadings extends StatelessWidget {
  const AiReadings({super.key, required this.field, required this.reading, required this.weather});
  final Field field;
  final Reading? reading;
  final Weather? weather;

  void _push(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final r = reading;
    if (r == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final k in ['soil_health', 'crop_rec', 'fertilizer', 'irrigation'])
            if (Models.extraLoaded || (k != 'soil_health' && k != 'crop_rec')) ...[_NoDataCard(context.tr(k)), gap12],
        ],
      );
    }
    final stale = !r.fresh && !r.manual; // the device went quiet
    final a = analyze(field, r, weather);
    final soil = Models.soilHealth != null ? analyzeSoilHealth(r) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (soil != null) ...[
          _ModuleCard(
            bg: C.soilBg,
            accent: C.soilFg,
            icon: Icons.layers_outlined,
            title: context.tr('soil_health'),
            chip: stale ? context.tr('outdated') : context.tr(soil.cls.key),
            tone: stale ? Tone.ok : soil.cls.tone,
            trailing: soil.score == null
                ? null
                : _ScoreRing(score: soil.score!, color: stale ? const Color(0xFF9E9E9E) : soil.cls.tone.fg),
            dimmed: stale,
            onTap: () => _push(context, SoilHealthScreen(fieldId: field.id)),
          ),
          gap12,
        ],
        if (Models.crop != null) ...[
          _CropModule(
            field: field,
            reading: r,
            stale: stale,
            onTap: () => _push(context, CropScreen(fieldId: field.id)),
          ),
          gap12,
        ],
        _ModuleCard(
          bg: C.fertBg,
          accent: C.fertFg,
          icon: Icons.spa_outlined,
          title: context.tr('fertilizer'),
          chip: stale ? context.tr('outdated') : (a.fert.locked ? context.tr('locked') : context.tr(a.fert.bestKey!)),
          tone: stale ? Tone.ok : (a.fert.locked ? Tone.bad : Tone.good),
          trailing: Icon(a.fert.locked ? Icons.lock_outline : Icons.check_circle_outline, size: 34, color: C.fertFg),
          dimmed: stale,
          onTap: () => _push(context, FertilizerScreen(fieldId: field.id)),
        ),
        gap12,
        _ModuleCard(
          bg: C.irrBg,
          accent: C.irrFg,
          icon: Icons.water_drop_outlined,
          title: context.tr('irrigation'),
          chip: stale ? context.tr('outdated') : context.tr(a.irr.level.key),
          tone: stale ? Tone.ok : a.irr.level.tone,
          trailing: _LevelSegments(level: a.irr.level, dimmed: stale),
          dimmed: stale,
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr(a.irr.level.whenKey), style: const TextStyle(color: C.muted, fontSize: 15)),
              gap12,
              OutlinedButton(
                onPressed: () => _push(context, IrrigationScreen(fieldId: field.id)),
                child: Text(context.tr('view_details')),
              ),
            ],
          ),
          onTap: () => _push(context, IrrigationScreen(fieldId: field.id)),
        ),
      ],
    );
  }
}

/// Soil health score out of 100 inside a ring.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.score, required this.color});
  final double score;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 66,
    height: 66,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Ring(score / 100, color, size: 66),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${score.round()}', style: headStyle(context.isAr, size: 22, color: C.text)),
            Text('/100', style: const TextStyle(fontSize: 11, color: C.muted, height: 0.9)),
          ],
        ),
      ],
    ),
  );
}

/// A coloured module card (soil, crop, fertilizer, irrigation) with its status chip.
class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.bg,
    required this.accent,
    required this.icon,
    required this.title,
    required this.chip,
    required this.tone,
    this.trailing,
    this.footer,
    this.onTap,
    this.dimmed = false,
  });
  final Color bg, accent;
  final IconData icon;
  final String title, chip;
  final Tone tone;
  final Widget? trailing, footer;
  final VoidCallback? onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Opacity(
      opacity: dimmed ? 0.8 : 1,
      child: Material(
        color: bg,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: dimmed ? const Color(0xFF8B5A2B) : accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: headStyle(context.isAr, size: 24)),
                          const SizedBox(height: 4),
                          StatusChip(chip, tone),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                  ],
                ),
                if (footer != null) ...[const SizedBox(height: 12), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoDataCard extends StatelessWidget {
  const _NoDataCard(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => AppCard(
    child: Row(
      children: [
        Expanded(child: Text(title, style: headStyle(context.isAr, size: 22))),
        StatusChip(context.tr('no_data'), Tone.ok),
      ],
    ),
  );
}

/// Four-step watering scale. The current level is taller and outlined, and named below, so it does not
/// depend on telling colours apart.

/// Four-step watering scale. The current level is taller and outlined, and named below, so it does not
/// depend on telling colours apart.
class _LevelSegments extends StatelessWidget {
  const _LevelSegments({required this.level, this.dimmed = false});
  final IrrLevel level;
  final bool dimmed;

  static const _active = [Color(0xFF4F9A37), Color(0xFFC9B52A), Color(0xFFE08A2B), Color(0xFFCC4125)];

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              margin: const EdgeInsetsDirectional.only(start: 5),
              width: 26,
              height: i == level.index ? 26 : 14,
              decoration: BoxDecoration(
                color: i == level.index && !dimmed ? _active[i] : const Color(0xFFD5D5D0),
                borderRadius: BorderRadius.circular(4),
                border: i == level.index && !dimmed ? Border.all(color: C.text, width: 2) : null,
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Text(context.tr(level.key), style: headStyle(context.isAr, size: 16, color: C.text)),
    ],
  );
}

/// Crop card: needs the year's rainfall, which is looked up (and cached) per place.

/// Crop card: needs the year's rainfall, which is looked up (and cached) per place.
class _CropModule extends StatefulWidget {
  const _CropModule({required this.field, required this.reading, required this.stale, required this.onTap});
  final Field field;
  final Reading reading;
  final bool stale;
  final VoidCallback onTap;
  @override
  State<_CropModule> createState() => _CropModuleState();
}

class _CropModuleState extends State<_CropModule> {
  late Future<double?> _rain = WeatherService.annualRain(widget.field.lat, widget.field.lng);

  @override
  void didUpdateWidget(_CropModule old) {
    super.didUpdateWidget(old);
    if (old.field.lat != widget.field.lat || old.field.lng != widget.field.lng) {
      _rain = WeatherService.annualRain(widget.field.lat, widget.field.lng);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<double?>(
    future: _rain,
    builder: (context, snap) {
      final done = snap.connectionState == ConnectionState.done;
      final res = done ? analyzeCrop(widget.field, widget.reading, snap.data) : null;
      final stale = widget.stale;
      return _ModuleCard(
        bg: C.cropBg,
        accent: C.cropFg,
        icon: Icons.eco_outlined,
        title: context.tr('crop_rec'),
        chip: stale ? context.tr('outdated') : (res == null ? '…' : context.tr(res.bestKey)),
        tone: stale ? Tone.ok : Tone.good,
        trailing: res == null ? null : CropPicture(res.bestKey, size: 68),
        dimmed: stale,
        onTap: widget.onTap,
      );
    },
  );
}

/// "Hi !" and the time of day, shown before the first field is added.
