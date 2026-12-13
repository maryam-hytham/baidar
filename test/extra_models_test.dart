// Soil Health and Crop Recommendation: the Dart models must match the Python ones, and the
// analysis wrappers must behave. Run: flutter test test/extra_models_test.dart
// Fixtures come from tool/train_extra_models.py (test/fixtures/extra_model_cases.json).
import 'dart:convert';
import 'dart:io';

import 'package:baidar/logic/analysis.dart';
import 'package:baidar/logic/extra_analysis.dart';
import 'package:baidar/logic/ml.dart';
import 'package:baidar/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

TreeModel _load(String name) =>
    TreeModel.fromJson(jsonDecode(File('assets/models/$name').readAsStringSync()) as Map<String, dynamic>);

Reading _reading({
  double ph = 7,
  double ec = 1,
  double n = 60,
  double p = 40,
  double k = 40,
  double moisture = 30,
  double om = 3,
  double temp = 28,
  double humidity = 55,
  String source = 'manual',
}) => Reading(
  ts: DateTime.now(),
  ph: ph,
  ec: ec,
  n: n,
  p: p,
  k: k,
  moisture: moisture,
  om: om,
  temp: temp,
  humidity: humidity,
  source: source,
);

final _field = Field(
  id: 'f',
  name: 'Test',
  lat: 24.3,
  lng: 56.7,
  area: 10,
  crop: 'wheat',
  soil: 'loamy',
  seasonStart: DateTime.now(),
  seasonDays: 120,
);

void main() {
  final soilModel = _load('soil_health_model.json');
  final cropModel = _load('crop_model.json');
  final scoreModel = _load('soil_score_model.json');
  Models.set(
    _load('fertilizer_model.json'),
    _load('irrigation_model.json'),
    soilHealth: soilModel,
    soilScore: scoreModel,
    crop: cropModel,
  );
  final cases = jsonDecode(File('test/fixtures/extra_model_cases.json').readAsStringSync()) as Map<String, dynamic>;

  for (final (name, model) in [('soil_health', soilModel), ('crop', cropModel)]) {
    test('$name model matches the Python model on 30 inputs', () {
      for (final c in cases[name] as List) {
        final x = [for (final v in c['x'] as List) (v as num).toDouble()];
        final want = [for (final v in c['p'] as List) (v as num).toDouble()];
        final got = model.predictProba(x);
        expect(got.length, want.length);
        for (var i = 0; i < want.length; i++) {
          expect(got[i], closeTo(want[i], 1e-5));
        }
      }
    });
  }

  test('soil score model matches the Python model on 30 inputs', () {
    for (final c in cases['soil_score'] as List) {
      final x = [for (final v in c['x'] as List) (v as num).toDouble()];
      expect(scoreModel.predictScore(x), closeTo((c['y'] as num).toDouble(), 1e-3));
    }
  });

  group('soil health', () {
    test('the score is between 0 and 100 and higher for healthier soil', () {
      final good = analyzeSoilHealth(_reading(ph: 6.8, ec: 1.0, om: 4.0, moisture: 30, p: 40, k: 200))!;
      final bad = analyzeSoilHealth(_reading(ph: 4.0, ec: 12, om: 0.8, moisture: 5, p: 3, k: 20))!;
      expect(good.score, isNotNull);
      expect(good.score!, inInclusiveRange(0, 100));
      expect(bad.score!, inInclusiveRange(0, 100));
      expect(good.score!, greaterThan(bad.score!));
    });

    test('balanced soil is Healthy', () {
      final res = analyzeSoilHealth(_reading(ph: 6.8, ec: 1.0, om: 4.0, moisture: 30, p: 40, k: 200))!;
      expect(res.cls, SoilClass.healthy);
      expect(res.omAssumed, isFalse);
    });

    test('very poor soil is Critical', () {
      final res = analyzeSoilHealth(_reading(ph: 4.0, ec: 12, om: 0.8, moisture: 5, p: 3, k: 20))!;
      expect(res.cls, SoilClass.critical);
    });

    test('a station reading flags organic matter as assumed and never gives it as a reason', () {
      final res = analyzeSoilHealth(_reading(source: 'thingspeak', om: 1.5))!;
      expect(res.omAssumed, isTrue);
      expect(res.factors.any((f) => f.feature == 'om'), isFalse);
    });

    test('values outside the training range are clipped and reported', () {
      final res = analyzeSoilHealth(_reading(ec: 80))!;
      expect(res.clipped, contains('ec'));
      expect(res.values[1], 26.0);
    });

    test('probabilities add up to 1', () {
      final res = analyzeSoilHealth(_reading())!;
      expect(res.ranked.fold<double>(0, (a, b) => a + b.$2), closeTo(1, 1e-9));
    });
  });

  group('crop recommendation', () {
    test('hot, dry, alkaline conditions give Date palm', () {
      final res = analyzeCrop(_field, _reading(n: 60, p: 40, k: 40, temp: 35, humidity: 30, ph: 7.8), 100)!;
      expect(res.bestKey, 'rc_date_palm');
      expect(res.liveRain, isTrue);
    });

    test('without live rainfall the training median is used and is not given as a reason', () {
      final res = analyzeCrop(_field, _reading(), null)!;
      expect(res.liveRain, isFalse);
      expect(res.rainfall, closeTo(114.8, 0.05));
      expect(res.factors.any((f) => f.feature == 'rain'), isFalse);
    });

    test('values outside the training range are clipped and reported', () {
      final res = analyzeCrop(_field, _reading(k: 150), 100)!;
      expect(res.clipped, contains('k'));
      expect(res.values[2], 100.0);
    });

    test('the field crop is scored when the model knows it', () {
      final wheat = analyzeCrop(_field, _reading(), 100)!;
      expect(wheat.ownProb, isNotNull);
      final rice = analyzeCrop(
        Field(
          id: 'g',
          name: 'Rice',
          lat: 24.3,
          lng: 56.7,
          area: 10,
          crop: 'rice',
          soil: 'loamy',
          seasonStart: DateTime.now(),
          seasonDays: 120,
        ),
        _reading(),
        100,
      )!;
      expect(rice.ownProb, isNull);
    });

    test('every crop label has a string key', () {
      expect(cropModel.labels.map(cropRecKey).toSet().length, cropModel.labels.length);
    });
  });
}
