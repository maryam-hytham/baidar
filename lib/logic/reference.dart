import '../models/models.dart';
import 'analysis.dart';

/// Normal ranges shown to the farmer, from the models' documentation (FAO / IPNI tables).
/// Below [lo] is "Low", above [hi] is "High", in between "Normal".
class RefSpec {
  const RefSpec(this.feature, this.labelKey, this.unit, this.lo, this.hi, this.context);
  final String feature; // n p k temp hum moist
  final String labelKey;
  final String unit;
  final double lo, hi;

  /// 'f' = fertilizer advice, 'i' = irrigation advice (meanings differ).
  final String context;

  Band of(double v) => v < lo ? Band.low : (v > hi ? Band.high : Band.medium);

  String get normalText => '\u2066${_n(lo)}–${_n(hi)}$unit\u2069';

  /// Range without the unit (the table shows the unit under the reading's name).
  /// Wrapped in left-to-right isolates so "40–80" is not reversed in Arabic.
  String get rangeText => '\u2066${_n(lo)}–${_n(hi)}\u2069';

  /// Unit shown under the label, for readings whose label does not already say it (N, P, K).
  String? get subUnit => unit.contains('mg') ? unit.trim() : null;

  /// Plain-language meaning of a low / high value, e.g. 'mean_f_n_low'.
  String meaningKey(Band b) => 'mean_${context}_${feature}_${b == Band.low ? 'low' : 'high'}';

  static String _n(double v) => v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

/// Soil & weather readings for fertilizer advice (documentation §2.1, §2.3.1).
const fertSpecs = <RefSpec>[
  RefSpec('n', 'r_n', ' mg/kg', 40, 80, 'f'),
  RefSpec('p', 'r_p', ' mg/kg', 25, 50, 'f'),
  RefSpec('k', 'r_k', ' mg/kg', 100, 200, 'f'),
  RefSpec('moist', 'r_moisture', '%', 20, 50, 'f'),
  RefSpec('temp', 'r_temp', ' °C', 15, 30, 'f'),
  RefSpec('hum', 'r_humidity', '%', 30, 70, 'f'),
];

/// Readings for irrigation advice (documentation §2.3.2, §2.5.2: 40–60 % moisture = adequate).
const irrSpecs = <RefSpec>[
  RefSpec('moist', 'r_moisture', '%', 40, 60, 'i'),
  RefSpec('temp', 'r_temp', ' °C', 15, 30, 'i'),
  RefSpec('hum', 'r_humidity', '%', 30, 70, 'i'),
];

double readingValue(Reading r, String feature) => switch (feature) {
  'n' => r.n,
  'p' => r.p,
  'k' => r.k,
  'temp' => r.temp,
  'hum' => r.humidity,
  _ => r.moisture,
};

/// One table row: spec + this reading's value and status.
class RefRow {
  RefRow(this.spec, this.value) : band = spec.of(value);
  final RefSpec spec;
  final double value;
  final Band band;
  bool get normal => band == Band.medium;
}

List<RefRow> refRows(List<RefSpec> specs, Reading r) => [for (final s in specs) RefRow(s, readingValue(r, s.feature))];
