import '../models/models.dart';
import '../theme.dart';
import 'analysis.dart';
import 'reference.dart';

/// Where tapping an alert takes the user.
enum AlertTarget { irrigation, fertilizer, pair, editField, none }

/// One alert for one field. [warning] alerts need action; the rest are today's advice.
class AppAlert {
  const AppAlert(this.tone, this.titleKey, this.bodyKey, {this.args = const {}, this.target = AlertTarget.none});
  final Tone tone;
  final String titleKey, bodyKey;
  final Map<String, Object?> args;
  final AlertTarget target;

  bool get warning => tone == Tone.bad || tone == Tone.warn;
  int get rank => switch (tone) {
    Tone.bad => 0,
    Tone.warn => 1,
    _ => 2,
  };
}

/// Alerts for a field from its latest reading and device. Needs the models loaded.
/// Args with a DateTime value ('ts') are formatted by the UI.
List<AppAlert> alertsFor(Field f, Reading? r, Device? d, [Weather? w]) {
  final out = <AppAlert>[];

  if (!isOfferedCrop(f.crop) || !isOfferedSoil(f.soil)) {
    out.add(const AppAlert(Tone.warn, 'al_old_crop_t', 'al_old_crop_b', target: AlertTarget.editField));
  }
  if (f.deviceId == null) {
    out.add(const AppAlert(Tone.warn, 'al_no_device_t', 'al_no_device_b', target: AlertTarget.pair));
  } else if (d != null && !d.online && (r == null || !r.manual)) {
    out.add(AppAlert(Tone.warn, 'al_offline_t', 'al_offline_b', args: {'ts': d.lastSeen}));
  }
  if (r == null) {
    if (f.deviceId != null) out.add(const AppAlert(Tone.warn, 'al_no_reading_t', 'al_no_reading_b'));
    return out;
  }

  final a = analyze(f, r, w);

  // Watering
  final irr = a.irr;
  switch (irr.level) {
    case IrrLevel.urgent:
      out.add(
        AppAlert(
          Tone.bad,
          'al_irr_urgent_t',
          'irr_when_urgent',
          args: {'m': f0(r.moisture)},
          target: AlertTarget.irrigation,
        ),
      );
    case IrrLevel.medium:
      out.add(
        AppAlert(
          Tone.warn,
          'al_irr_medium_t',
          'irr_when_medium',
          args: {'m': f0(r.moisture)},
          target: AlertTarget.irrigation,
        ),
      );
    case IrrLevel.low:
      out.add(
        AppAlert(Tone.ok, 'al_irr_low_t', 'irr_when_low', args: {'m': f0(r.moisture)}, target: AlertTarget.irrigation),
      );
    case IrrLevel.none:
      out.add(
        AppAlert(
          Tone.good,
          'al_irr_none_t',
          'irr_when_none',
          args: {'m': f0(r.moisture)},
          target: AlertTarget.irrigation,
        ),
      );
  }

  // Fertilizer
  final fert = a.fert;
  if (fert.locked) {
    out.add(
      AppAlert(
        Tone.warn,
        'al_fert_locked_t',
        'al_fert_locked_b',
        args: {'m': f0(r.moisture)},
        target: AlertTarget.fertilizer,
      ),
    );
  } else {
    out.add(
      AppAlert(
        Tone.good,
        'al_fert_ready_t',
        'al_fert_ready_b',
        args: {'f': fert.bestKey},
        target: AlertTarget.fertilizer,
      ),
    );
    if (fert.clipped.isNotEmpty) {
      out.add(const AppAlert(Tone.warn, 'al_sensor_t', 'al_sensor_b', target: AlertTarget.fertilizer));
    }
  }

  // Low nutrients (documentation §2.1)
  for (final s in fertSpecs.take(3)) {
    final v = readingValue(r, s.feature);
    if (s.of(v) == Band.low) {
      out.add(
        AppAlert(
          Tone.warn,
          'al_low_${s.feature}_t',
          s.meaningKey(Band.low),
          args: {'v': f0(v), 'n': s.rangeText},
          target: AlertTarget.fertilizer,
        ),
      );
    }
  }

  // Rain forecast (documentation §2.3.2: > 25 mm → skip irrigation for 24–48 h)
  if (w != null && w.rain48h > 25) {
    out.add(AppAlert(Tone.ok, 'al_rain_t', 'al_rain_b', args: {'v': f0(w.rain48h)}, target: AlertTarget.irrigation));
  }

  // Weather (documentation §2.3)
  if (r.temp > 35) out.add(AppAlert(Tone.warn, 'al_heat_t', 'note_irr_hot', args: {'v': f0(r.temp)}));
  if (r.temp < 10) out.add(AppAlert(Tone.warn, 'al_cold_t', 'note_fert_cold', args: {'v': f0(r.temp)}));
  if (r.humidity > 80) out.add(AppAlert(Tone.warn, 'al_humid_t', 'note_irr_humid', args: {'v': f0(r.humidity)}));
  if (r.humidity < 30) out.add(AppAlert(Tone.ok, 'al_dry_t', 'note_fert_dry_air', args: {'v': f0(r.humidity)}));

  out.sort((x, y) => x.rank.compareTo(y.rank));
  return out;
}
