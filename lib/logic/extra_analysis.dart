import '../models/models.dart';
import '../theme.dart';
import 'analysis.dart';
import 'ml.dart';

/// Soil Health and Crop Recommendation (the two models added after Fertilizer and Irrigation).
/// Both are LightGBM classifiers exported by tool/train_extra_models.py and run on the phone.

/// Versions stamped on History entries.
const soilModelVersion = 'lightgbm-1';
const cropModelVersion = 'lightgbm-1';

/// Input ranges the models were trained on; values outside are clipped and reported.
const soilClip = {
  'ph': (3.0, 11.0),
  'ec': (0.0, 26.0),
  'om': (0.0, 60.0),
  'moist': (0.0, 100.0),
  'p': (0.0, 255.0),
  'k': (0.0, 2800.0),
};
const cropClip = {
  'n': (0.0, 150.0),
  'p': (0.0, 100.0),
  'k': (0.0, 100.0),
  'temp': (0.0, 50.0),
  'hum': (0.0, 100.0),
  'ph': (3.5, 10.0),
  'rain': (0.0, 2200.0),
};

double _clipTo(String f, double v, Map<String, (double, double)> ranges, List<String> clipped) {
  final r = ranges[f]!;
  if (v < r.$1 || v > r.$2) clipped.add(f);
  return v.clamp(r.$1, r.$2).toDouble();
}

int _best(List<double> p) {
  var best = 0;
  for (var i = 1; i < p.length; i++) {
    if (p[i] > p[best]) best = i;
  }
  return best;
}

/// Inputs that pushed the chosen class up the most, strongest first.
/// A null name means a fixed default that is not a real reason (left out).
List<Factor> _top(List<double> contrib, List<String?> names, List<double> values, {int n = 3}) {
  final out = <Factor>[
    for (var i = 0; i < contrib.length; i++)
      if (names[i] != null && contrib[i] > 0) Factor(names[i]!, values[i], contrib[i]),
  ]..sort((a, b) => b.weight.compareTo(a.weight));
  return out.take(n).toList();
}

/// Test accuracy of an extra model as stored in its JSON (held-out 30 % split).
({double accuracy, double f1})? extraAccuracy(TreeModel? m) =>
    m == null ? null : (accuracy: (m.extra['accuracy'] ?? 0).toDouble(), f1: (m.extra['f1'] ?? 0).toDouble());

// ---------------------------------------------------------------------------
// Soil health
// ---------------------------------------------------------------------------

/// Classes as the model orders them (alphabetical, from the label encoder).
enum SoilClass { critical, healthy, nutrientDeficient, stressed }

extension SoilClassX on SoilClass {
  /// String keys: 'sh_critical', 'sh_healthy', 'sh_nutrient_deficient', 'sh_stressed'.
  String get key => switch (this) {
    SoilClass.critical => 'sh_critical',
    SoilClass.healthy => 'sh_healthy',
    SoilClass.nutrientDeficient => 'sh_nutrient_deficient',
    SoilClass.stressed => 'sh_stressed',
  };
  String get whenKey => '${key}_when';
  String get whyKey => '${key}_why';
  Tone get tone => switch (this) {
    SoilClass.healthy => Tone.good,
    SoilClass.stressed => Tone.ok,
    SoilClass.nutrientDeficient => Tone.warn,
    SoilClass.critical => Tone.bad,
  };
}

SoilClass _soilClassOf(String label) => switch (label) {
  'Healthy' => SoilClass.healthy,
  'Stressed' => SoilClass.stressed,
  'Nutrient_Deficient' => SoilClass.nutrientDeficient,
  _ => SoilClass.critical,
};

class SoilHealthResult {
  SoilHealthResult(
    this.cls,
    this.ranked,
    this.values,
    this.factors,
    this.clipped, {
    required this.omAssumed,
    this.score,
  });
  final SoilClass cls;

  /// (class, probability), best first.
  final List<(SoilClass, double)> ranked;

  /// Model input order: pH, EC, organic matter, moisture, P, K (after clipping).
  final List<double> values;
  final List<Factor> factors;
  final List<String> clipped;

  /// The station does not measure organic matter: a station reading carries a default (1.5 %).
  final bool omAssumed;
  double get confidence => ranked.first.$2;

  /// Soil health score from 0 to 100 (the ring on the Home card); null if the score model is not loaded.
  final double? score;
}

/// Null until the Soil Health model is loaded.
SoilHealthResult? analyzeSoilHealth(Reading r) {
  final m = Models.soilHealth;
  if (m == null) return null;
  final clipped = <String>[];
  // ['pH','ECe_dSm','OM_pct','Moisture_pct','P_mgkg','K_mgkg']
  final x = [
    _clipTo('ph', r.ph, soilClip, clipped),
    _clipTo('ec', r.ec, soilClip, clipped),
    _clipTo('om', r.om, soilClip, clipped),
    _clipTo('moist', r.moisture, soilClip, clipped),
    _clipTo('p', r.p, soilClip, clipped),
    _clipTo('k', r.k, soilClip, clipped),
  ];
  final p = m.predictProba(x);
  final top = _best(p);
  final ranked = [for (var i = 0; i < p.length; i++) (_soilClassOf(m.labels[i]), p[i])]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  return SoilHealthResult(
    _soilClassOf(m.labels[top]),
    ranked,
    x,
    _top(m.contributions(x, top), ['ph', 'ec', r.manual ? 'om' : null, 'moist', 'p', 'k'], x),
    clipped,
    omAssumed: !r.manual,
    score: Models.soilScore?.predictScore(x).clamp(0, 100).toDouble(),
  );
}

// ---------------------------------------------------------------------------
// Crop recommendation
// ---------------------------------------------------------------------------

/// String key for a crop label from the model, e.g. 'Date Palm' → 'rc_date_palm'.
String cropRecKey(String label) => 'rc_${label.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '_')}';

class CropResult {
  CropResult(this.ranked, this.values, this.factors, this.clipped, {required this.liveRain, this.ownProb});

  /// (string key, probability), best first (all 13 crops).
  final List<(String, double)> ranked;

  /// Model input order: N, P, K, temperature, humidity, pH, annual rainfall (after clipping).
  final List<double> values;
  final List<Factor> factors;
  final List<String> clipped;

  /// True when annual rainfall came from the last 12 months at the field (Open-Meteo),
  /// false when the training median was used.
  final bool liveRain;

  /// Probability the model gives to the crop the farmer entered for the field (null = not one of its 13 crops).
  final double? ownProb;

  String get bestKey => ranked.first.$1;
  double get confidence => ranked.first.$2;
  double get rainfall => values[6];
}

/// Null until the Crop model is loaded. [annualRain] is the last 12 months of rain at the field in mm
/// (null → the training median is used).
CropResult? analyzeCrop(Field f, Reading r, double? annualRain) {
  final m = Models.crop;
  if (m == null) return null;
  final clipped = <String>[];
  final live = annualRain != null;
  // ['N','P','K','temperature','humidity','ph','rainfall']
  final x = [
    _clipTo('n', r.n, cropClip, clipped),
    _clipTo('p', r.p, cropClip, clipped),
    _clipTo('k', r.k, cropClip, clipped),
    _clipTo('temp', r.temp, cropClip, clipped),
    _clipTo('hum', r.humidity, cropClip, clipped),
    _clipTo('ph', r.ph, cropClip, clipped),
    // Rainfall is not clipped-and-reported when it comes from the fallback.
    live ? _clipTo('rain', annualRain, cropClip, clipped) : (m.extra['fallbackRainfall'] ?? 115).toDouble(),
  ];
  final p = m.predictProba(x);
  final top = _best(p);
  final ranked = [for (var i = 0; i < p.length; i++) (cropRecKey(m.labels[i]), p[i])]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  final own = 'rc_${f.crop}';
  final ownMatch = ranked.where((e) => e.$1 == own);
  return CropResult(
    ranked,
    x,
    _top(m.contributions(x, top), ['n', 'p', 'k', 'temp', 'hum', 'ph', live ? 'rain' : null], x),
    clipped,
    liveRain: live,
    ownProb: ownMatch.isEmpty ? null : ownMatch.first.$2,
  );
}
