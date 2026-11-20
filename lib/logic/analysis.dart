import 'dart:math' as math;

import '../models/models.dart';
import '../theme.dart';
import 'ml.dart';

/// Versions stamped on History entries.
const fertModelVersion = 'xgboost-1';
const irrModelVersion = 'lightgbm-1';

/// A translatable message: string key + arguments.
class Msg {
  const Msg(this.key, [this.args = const {}]);
  final String key;
  final Map<String, Object?> args;
}

String f1(double v) => v.toStringAsFixed(1);
String f0(double v) => v.round().toString();

// ---------------------------------------------------------------------------
// Crops & soils offered in "Add field": only the ones BOTH models were trained on
// ---------------------------------------------------------------------------

class CropInfo {
  const CropInfo(this.id, {this.fertName, this.irrName});
  final String id;

  /// Crop label in the fertilizer / irrigation training data (null = not in the data → model fallback).
  final String? fertName, irrName;
  String get key => 'crop_$id';
}

/// Crops in both training sets (fertilizer: 25 crop labels, irrigation: 13; these 12 are shared,
/// with Rice/Paddy counted once).
const crops = <CropInfo>[
  CropInfo('wheat', fertName: 'Wheat', irrName: 'Wheat'),
  CropInfo('barley', fertName: 'Barley', irrName: 'Barley'),
  CropInfo('maize', fertName: 'Maize', irrName: 'Maize'),
  CropInfo('rice', fertName: 'Rice', irrName: 'Rice'),
  CropInfo('millets', fertName: 'Millets', irrName: 'Millets'),
  CropInfo('sugarcane', fertName: 'Sugarcane', irrName: 'Sugarcane'),
  CropInfo('cotton', fertName: 'Cotton', irrName: 'Cotton'),
  CropInfo('soybean', fertName: 'Soybean', irrName: 'Soybean'),
  CropInfo('groundnut', fertName: 'Ground Nuts', irrName: 'Ground Nuts'),
  CropInfo('pulses', fertName: 'Pulses', irrName: 'Pulses'),
  CropInfo('oil_seeds', fertName: 'Oil Seeds', irrName: 'Oil Seeds'),
  CropInfo('tobacco', fertName: 'Tobacco', irrName: 'Tobacco'),
];

/// Crops from earlier versions of the app. Not offered any more, but fields saved with them
/// still open (a crop missing from a model uses that model's fallback crop).
const _legacyCrops = <CropInfo>[
  CropInfo('tomato', fertName: 'Tomato'),
  CropInfo('potato', fertName: 'Potato'),
  CropInfo('lentil', fertName: 'Masoor', irrName: 'Pulses'),
  CropInfo('chickpea', fertName: 'Gram', irrName: 'Pulses'),
  CropInfo('olive'),
  CropInfo('date_palm'),
  CropInfo('cucumber'),
  CropInfo('onion'),
  CropInfo('watermelon'),
];

bool isOfferedCrop(String id) => crops.any((c) => c.id == id);

CropInfo cropById(String id) => crops.firstWhere(
  (c) => c.id == id,
  orElse: () => _legacyCrops.firstWhere((c) => c.id == id, orElse: () => crops.first),
);

class SoilInfo {
  const SoilInfo(this.id, {required this.fertName, required this.irrName});
  final String id;
  final String fertName, irrName;
  String get key => 'soil_$id';
}

/// Soil types in both training sets.
const soils = <SoilInfo>[
  SoilInfo('sandy', fertName: 'Sandy', irrName: 'Sandy'),
  SoilInfo('loamy', fertName: 'Loamy', irrName: 'Loamy'),
  SoilInfo('clayey', fertName: 'Clayey', irrName: 'Clayey'),
  SoilInfo('black', fertName: 'Black', irrName: 'Black'),
  SoilInfo('red', fertName: 'Red', irrName: 'Red'),
];

/// Soil ids from earlier versions, mapped to the closest training label.
const _legacySoils = <SoilInfo>[
  SoilInfo('sand', fertName: 'Sandy', irrName: 'Sandy'),
  SoilInfo('sandy_loam', fertName: 'Loamy', irrName: 'Loamy'),
  SoilInfo('loam', fertName: 'Loamy', irrName: 'Loamy'),
  SoilInfo('silt_loam', fertName: 'Silt', irrName: 'Loamy'),
  SoilInfo('clay_loam', fertName: 'Clayey', irrName: 'Clayey'),
  SoilInfo('clay', fertName: 'Clay', irrName: 'Clayey'),
];

bool isOfferedSoil(String id) => soils.any((s) => s.id == id);

SoilInfo soilById(String id) => soils.firstWhere(
  (s) => s.id == id,
  orElse: () => _legacySoils.firstWhere((s) => s.id == id, orElse: () => soils[1]),
);

/// Test accuracy reported for the deployed models (documentation §6.2, held-out 20 % split).
const fertAccuracy = (accuracy: 95.13, f1: 0.9507, cv: 93.69);
const irrAccuracy = (accuracy: 98.17, f1: 0.9817, cv: 98.36);

// ---------------------------------------------------------------------------
// Reference ranges (from the models' documentation, FAO / IPNI)
// ---------------------------------------------------------------------------

enum Band { low, medium, high }

extension BandX on Band {
  String get key => 'band_$name';
}

class Range {
  const Range(this.lo, this.hi);
  final double lo, hi;
  Band of(double v) => v < lo ? Band.low : (v > hi ? Band.high : Band.medium);
}

/// Fertilizer model: Low / Medium / High.
const nRange = Range(40, 80), pRange = Range(25, 50), kRange = Range(100, 200);
const fertTempRange = Range(15, 30), fertHumRange = Range(30, 70), fertMoistRange = Range(20, 50);

/// Input ranges the models accept; values outside are clipped and reported.
const fertClip = {
  'n': (0.0, 140.0),
  'p': (0.0, 145.0),
  'k': (0.0, 205.0),
  'temp': (0.0, 50.0),
  'hum': (0.0, 100.0),
  'moist': (0.0, 100.0),
};
const irrClip = {'moist': (0.0, 100.0), 'temp': (0.0, 55.0), 'hum': (0.0, 100.0)};

double _clip(String f, double v, Map<String, (double, double)> ranges, List<String> clipped) {
  final r = ranges[f]!;
  if (v < r.$1 || v > r.$2) clipped.add(f);
  return v.clamp(r.$1, r.$2).toDouble();
}

/// Soil moisture bands, the same ones the irrigation model was trained on (FAO-56 MAD).
/// Used for the Home moisture tile.
(String, Tone, double) moistureLevel(Reading r) {
  final m = r.moisture;
  final fill = (m / 70).clamp(0.05, 1.0).toDouble();
  if (m < 20) return ('level_low', Tone.bad, fill);
  if (m < 40) return ('level_falling', Tone.warn, fill);
  if (m <= 60) return ('level_good', Tone.good, fill);
  return ('level_high', Tone.ok, fill);
}

String confKey(double p) => p >= 0.8 ? 'conf_high' : (p >= 0.5 ? 'conf_medium' : 'conf_low');
Tone confTone(String key) => key == 'conf_high' ? Tone.good : (key == 'conf_medium' ? Tone.ok : Tone.warn);

/// One input that pushed the model toward its answer.
/// [feature]: 'n' 'p' 'k' 'temp' 'hum' 'moist' 'soil' 'crop'.
class Factor {
  const Factor(this.feature, this.value, this.weight);
  final String feature;
  final double value;
  final double weight;
}

/// Inputs that pushed the chosen class up the most, strongest first (fixed defaults left out).
List<Factor> _topFactors(List<double> contrib, List<String?> names, List<double> values, {int n = 3}) {
  final out = <Factor>[
    for (var i = 0; i < contrib.length; i++)
      if (names[i] != null && contrib[i] > 0) Factor(names[i]!, values[i], contrib[i]),
  ]..sort((a, b) => b.weight.compareTo(a.weight));
  return out.take(n).toList();
}

int _argmax(List<double> p) {
  var best = 0;
  for (var i = 1; i < p.length; i++) {
    if (p[i] > p[best]) best = i;
  }
  return best;
}

// ---------------------------------------------------------------------------
// Irrigation — LightGBM model (irrigation_winner_bundle)
// ---------------------------------------------------------------------------

/// Model classes (documentation §2.5.2): 0 No irrigation (>60 %), 1 Low (40–60 %),
/// 2 Medium (20–40 %), 3 Urgent (<20 %).
enum IrrLevel { none, low, medium, urgent }

extension IrrLevelX on IrrLevel {
  String get key => 'irr_$name';
  String get whenKey => 'irr_when_$name';
  String get whyKey => 'irr_why_$name';
  Tone get tone => switch (this) {
    IrrLevel.none => Tone.good,
    IrrLevel.low => Tone.ok,
    IrrLevel.medium => Tone.warn,
    IrrLevel.urgent => Tone.bad,
  };
}

class IrrInputs {
  IrrInputs(this.values, {required this.cropKnown, required this.clipped, required this.liveWeather});
  final List<double> values; // in the model's feature order
  final bool cropKnown;
  final List<String> clipped;

  /// True when rainfall and sunshine came from today's weather (Open-Meteo), false = training fallbacks.
  final bool liveWeather;
  double get rainfall => values[3];
  double get sunHours => values[4];
}

/// Weather is "today's", so it is only used for readings taken in the last 6 hours.
bool _weatherFits(Reading r, Weather? w) =>
    w != null && DateTime.now().difference(r.ts).abs() < const Duration(hours: 6);

class IrrResult {
  IrrResult(this.level, this.probs, this.inputs, this.factors, this.notes);
  final IrrLevel level;
  final List<double> probs;
  final IrrInputs inputs;
  final List<Factor> factors;

  /// Weather notes from the documentation's reference table (string keys).
  final List<String> notes;
  double get confidence => probs[level.index];
}

IrrInputs irrigationInputs(Field f, Reading r, TreeModel m, [Weather? w]) {
  final crop = cropById(f.crop);
  final soil = soilById(f.soil);
  final clipped = <String>[];
  final live = _weatherFits(r, w);
  // ['Soil_Moisture','Temperature','Humidity','Rainfall','Sunlight_Hours','ET0','Crop_Type','Soil_Type']
  return IrrInputs(
    [
      _clip('moist', r.moisture, irrClip, clipped),
      _clip('temp', r.temp, irrClip, clipped),
      _clip('hum', r.humidity, irrClip, clipped),
      live ? w!.rainToday.clamp(0, 500).toDouble() : (m.json['fallbackRainfall'] as num).toDouble(),
      live && w!.sunHours != null
          ? w.sunHours!.clamp(0, 16).toDouble()
          : (m.json['fallbackSunlight'] as num).toDouble(),
      (m.json['defaultEt0'] as num).toDouble(),
      m.cropCode(crop.irrName).toDouble(),
      m.soilCode(soil.irrName).toDouble(),
    ],
    cropKnown: crop.irrName != null,
    clipped: clipped,
    liveWeather: live,
  );
}

IrrResult analyzeIrrigation(Field f, Reading r, [Weather? w]) {
  final m = Models.irrigation!;
  final inputs = irrigationInputs(f, r, m, w);
  final p = m.predictProba(inputs.values);
  final cls = math.min(_argmax(p), 3);
  final factors = _topFactors(m.contributions(inputs.values, cls), [
    'moist',
    'temp',
    'hum',
    inputs.liveWeather ? 'rain' : null, // rainfall: a reason only when it is real weather
    inputs.liveWeather ? 'sun' : null,
    null, // ET0: fixed default
    'crop',
    'soil',
  ], inputs.values);
  final t = inputs.values[1], h = inputs.values[2];
  return IrrResult(IrrLevel.values[cls], p, inputs, factors, [
    if (t > 35) 'note_irr_hot',
    if (t < 15) 'note_irr_cold',
    if (h < 30) 'note_irr_dry_air',
    if (h > 80) 'note_irr_humid',
  ]);
}

// ---------------------------------------------------------------------------
// Fertilizer — XGBoost model (fertilizer_winner_bundle)
// ---------------------------------------------------------------------------

/// String key for a fertilizer label from the model, e.g. 'Urea' → 'fm_urea'.
String fertKey(String label) => 'fm_${label.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '_')}';

/// Labels in the training data that are the same product.
const _sameAs = {'fm_10_26_26_npk': 'fm_10_26_26', 'fm_18_46_00_npk': 'fm_dap', 'fm_white_potash': 'fm_mop'};

class FertResult {
  FertResult.locked()
    : locked = true,
      ranked = const [],
      cropKnown = true,
      factors = const [],
      notes = const [],
      clipped = const [];
  FertResult(this.ranked, {required this.cropKnown, required this.factors, required this.notes, required this.clipped})
    : locked = false;

  final bool locked;

  /// (string key, probability), best first, duplicates merged.
  final List<(String, double)> ranked;
  final bool cropKnown;

  /// Inputs that pushed the model toward the chosen fertilizer.
  final List<Factor> factors;

  /// Condition notes from the documentation's reference table (string keys).
  final List<String> notes;
  final List<String> clipped;

  String? get bestKey => ranked.isEmpty ? null : ranked.first.$1;
  double get confidence => ranked.isEmpty ? 0 : ranked.first.$2;

  /// Plain-language "what this fertilizer gives the soil" key, e.g. 'fmw_urea'.
  String? get whatKey => bestKey == null ? null : 'fmw_${bestKey!.substring(3)}';
}

/// The design rule (documentation §2.3.1, §2.5.2): no fertilizer on dry soil or when watering is urgent.
bool fertilizerLocked(Reading r, IrrResult irr) => r.moisture < 20 || irr.level == IrrLevel.urgent;

FertResult analyzeFertilizer(Field f, Reading r, IrrResult irr) {
  if (fertilizerLocked(r, irr)) return FertResult.locked();
  final m = Models.fertilizer!;
  final crop = cropById(f.crop);
  final soil = soilById(f.soil);
  final clipped = <String>[];
  // ['N','P','K','Temperature','Humidity','Moisture','Soil_Type','Crop_Type']
  final x = [
    _clip('n', r.n, fertClip, clipped),
    _clip('p', r.p, fertClip, clipped),
    _clip('k', r.k, fertClip, clipped),
    _clip('temp', r.temp, fertClip, clipped),
    _clip('hum', r.humidity, fertClip, clipped),
    _clip('moist', r.moisture, fertClip, clipped),
    m.soilCode(soil.fertName).toDouble(),
    m.cropCode(crop.fertName).toDouble(),
  ];
  final p = m.predictProba(x);
  final merged = <String, double>{};
  for (var i = 0; i < p.length; i++) {
    final k = fertKey(m.labels[i]);
    final key = _sameAs[k] ?? k;
    merged[key] = (merged[key] ?? 0) + p[i];
  }
  final ranked = [for (final e in merged.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
  final factors = _topFactors(m.contributions(x, _argmax(p)), const [
    'n',
    'p',
    'k',
    'temp',
    'hum',
    'moist',
    'soil',
    'crop',
  ], x);
  final t = x[3], h = x[4], mo = x[5];
  return FertResult(
    ranked,
    cropKnown: crop.fertName != null,
    factors: factors,
    clipped: clipped,
    notes: [
      if (h < 30) 'note_fert_dry_air',
      if (h > 70) 'note_fert_humid',
      if (t < 15) 'note_fert_cold',
      if (t > 30) 'note_fert_hot',
      if (mo > 50) 'note_fert_wet',
    ],
  );
}

/// Status of a nutrient or condition for the fertilizer model.
Band bandFor(String feature, double v) => switch (feature) {
  'n' => nRange.of(v),
  'p' => pRange.of(v),
  'k' => kRange.of(v),
  'temp' => fertTempRange.of(v),
  'hum' => fertHumRange.of(v),
  _ => fertMoistRange.of(v),
};

// ---------------------------------------------------------------------------
// Everything at once
// ---------------------------------------------------------------------------

class Analysis {
  Analysis(this.irr, this.fert);
  final IrrResult irr;
  final FertResult fert;

  int get urgentCount => irr.level == IrrLevel.urgent ? 1 : 0;
}

/// Needs [Models.load] to have finished.
Analysis analyze(Field f, Reading r, [Weather? w]) {
  final irr = analyzeIrrigation(f, r, w);
  return Analysis(irr, analyzeFertilizer(f, r, irr));
}
