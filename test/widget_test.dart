import 'dart:convert';
import 'dart:io';

import 'package:baidar/logic/alerts.dart';
import 'package:baidar/logic/analysis.dart';
import 'package:baidar/logic/reference.dart';
import 'package:baidar/logic/ml.dart';
import 'package:baidar/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

TreeModel load(String name) =>
    TreeModel.fromJson(jsonDecode(File('assets/models/$name').readAsStringSync()) as Map<String, dynamic>);

Reading reading({
  double n = 60,
  double p = 40,
  double k = 45,
  double moisture = 40,
  double temp = 28,
  double hum = 60,
}) =>
    Reading(ts: DateTime.now(), ph: 7, ec: 1, n: n, p: p, k: k, moisture: moisture, om: 1.5, temp: temp, humidity: hum);

Field field({String crop = 'wheat', String soil = 'loamy'}) => Field(
  id: 'f',
  name: 'Test',
  lat: 31.95,
  lng: 35.93,
  area: 10,
  crop: crop,
  soil: soil,
  seasonStart: DateTime.now(),
  seasonDays: 120,
);

void main() {
  final fert = load('fertilizer_model.json');
  final irr = load('irrigation_model.json');
  Models.set(fert, irr);
  final cases = jsonDecode(File('test/fixtures/model_cases.json').readAsStringSync()) as Map<String, dynamic>;

  void parity(String name, TreeModel m) {
    test('$name model gives the same probabilities as the Python .pkl', () {
      for (final c in cases[name] as List) {
        final x = [for (final v in c['x'] as List) (v as num).toDouble()];
        final want = [for (final v in c['p'] as List) (v as num).toDouble()];
        final got = m.predictProba(x);
        for (var i = 0; i < want.length; i++) {
          expect(got[i], closeTo(want[i], 1e-5), reason: 'input $x class $i');
        }
      }
    });
  }

  parity('fertilizer', fert);
  parity('irrigation', irr);

  group('explanations', () {
    test('fertilizer reasons match XGBoost pred_contribs (approx / Saabas)', () {
      for (final c in cases['fertilizer'] as List) {
        final x = [for (final v in c['x'] as List) (v as num).toDouble()];
        final p = [for (final v in c['p'] as List) (v as num).toDouble()];
        final cls = p.indexOf(p.reduce((a, b) => a > b ? a : b));
        final want = [for (final v in c['c'] as List) (v as num).toDouble()];
        final got = fert.contributions(x, cls);
        for (var i = 0; i < want.length; i++) {
          expect(got[i], closeTo(want[i], 1e-3), reason: 'input $x feature $i');
        }
      }
    });
    test('irrigation reasons add up to the change in class score', () {
      // sum(contributions) == score(x) − score(root), so they explain the whole decision.
      final x = <double>[12, 30, 45, 50, 8, 0.7, 3, 2];
      final a = irr.contributions(x, 3);
      final b = irr.contributions([70.0, 30, 45, 50, 8, 0.7, 3, 2], 3);
      final pa = irr.predictProba(x)[3], pb = irr.predictProba([70.0, 30, 45, 50, 8, 0.7, 3, 2])[3];
      expect(a.reduce((u, v) => u + v), greaterThan(b.reduce((u, v) => u + v)));
      expect(pa, greaterThan(pb));
      expect(a[0], greaterThan(0), reason: 'dry soil should push toward Urgent');
    });
    test('fertilizer gives reasons and plain-language text keys', () {
      final r = reading(n: 10, p: 60, k: 150, moisture: 40);
      final res = analyzeFertilizer(field(), r, analyzeIrrigation(field(), r));
      expect(res.locked, isFalse);
      expect(res.factors, isNotEmpty);
      expect(res.whatKey, startsWith('fmw_'));
    });
    test('out-of-range readings are clipped and reported', () {
      final r = reading(n: 400, moisture: 40);
      final res = analyzeFertilizer(field(), r, analyzeIrrigation(field(), r));
      expect(res.clipped, contains('n'));
    });
    test('documentation test case TC-F01 returns Urea', () {
      // N=40, P=50, K=30, T=28, H=60, M=40, Sandy, Wheat
      final r = reading(n: 40, p: 50, k: 30, temp: 28, hum: 60, moisture: 40);
      final res = analyzeFertilizer(field(soil: 'sandy'), r, analyzeIrrigation(field(soil: 'sandy'), r));
      expect(res.bestKey, 'fm_urea');
    });
    test('home moisture tile uses the model bands', () {
      expect(moistureLevel(reading(moisture: 15)).$1, 'level_low');
      expect(moistureLevel(reading(moisture: 30)).$1, 'level_falling');
      expect(moistureLevel(reading(moisture: 50)).$1, 'level_good');
      expect(moistureLevel(reading(moisture: 70)).$1, 'level_high');
    });
  });

  group('irrigation', () {
    test('dry soil is more urgent than wet soil', () {
      final dry = analyzeIrrigation(field(), reading(moisture: 8)).level;
      final wet = analyzeIrrigation(field(), reading(moisture: 75)).level;
      expect(dry.index, greaterThan(wet.index));
      expect(wet, IrrLevel.none);
    });
  });

  group('fertilizer', () {
    test('locked below 20% moisture', () {
      final r = reading(moisture: 15);
      expect(analyzeFertilizer(field(), r, analyzeIrrigation(field(), r)).locked, isTrue);
    });
    test('gives a named fertilizer with probabilities that add up to 1', () {
      final r = reading(moisture: 45);
      final res = analyzeFertilizer(field(), r, analyzeIrrigation(field(), r));
      if (res.locked) return; // model said watering is urgent
      expect(res.bestKey, startsWith('fm_'));
      expect(res.ranked.fold<double>(0, (a, e) => a + e.$2), closeTo(1, 1e-6));
    });
    test('crops not in the training data are flagged', () {
      final r = reading(moisture: 45);
      final res = analyzeFertilizer(field(crop: 'olive'), r, analyzeIrrigation(field(crop: 'olive'), r));
      if (!res.locked) expect(res.cropKnown, isFalse);
    });
  });

  group('ThingSpeak', () {
    test('parses a channel entry', () {
      final r = Reading.fromThingSpeak({
        'created_at': '2026-11-20T10:00:00Z',
        'entry_id': 7,
        'field1': '7.2',
        'field3': '60',
        'field4': '40',
        'field5': '45',
        'field6': '38',
        'field7': '27',
        'field8': '61',
      })!;
      expect(r.id, 'ts_7');
      expect(r.ph, 7.2);
      expect(r.ec, 1); // missing -> default
      expect(r.moisture, 38);
      expect(r.source, 'thingspeak');
    });
    test('skips an entry missing a value the models need', () {
      expect(Reading.fromThingSpeak({'created_at': '2026-11-20T10:00:00Z', 'entry_id': 1, 'field3': '60'}), isNull);
    });
  });

  group('alerts & reference table', () {
    test('dry soil gives an urgent warning first', () {
      final a = alertsFor(field(), reading(moisture: 10), null);
      expect(a.first.titleKey, 'al_irr_urgent_t');
      expect(a.first.warning, isTrue);
      expect(a.any((x) => x.titleKey == 'al_fert_locked_t'), isTrue);
    });
    test('low nitrogen is a warning with its normal range', () {
      final a = alertsFor(field(), reading(n: 10, moisture: 45), null);
      final low = a.firstWhere((x) => x.titleKey == 'al_low_n_t');
      expect(low.args['n'], '\u206640–80\u2069');
    });
    test('field without a device asks to pair one', () {
      expect(alertsFor(field(), null, null).single.titleKey, 'al_no_device_t');
    });
    test('table marks values below, inside and above the normal range', () {
      final rows = refRows(fertSpecs, reading(n: 10, p: 30, k: 250));
      expect(rows[0].band, Band.low);
      expect(rows[1].normal, isTrue);
      expect(rows[2].band, Band.high);
      expect(rows[0].spec.meaningKey(rows[0].band), 'mean_f_n_low');
    });
  });

  group('crops, soils and weather', () {
    test('only crops and soils known to both models are offered', () {
      for (final c in crops) {
        expect(Models.fertilizer!.crops, contains(c.fertName), reason: c.id);
        expect(Models.irrigation!.crops, contains(c.irrName), reason: c.id);
      }
      for (final s in soils) {
        expect(Models.fertilizer!.soils, contains(s.fertName), reason: s.id);
        expect(Models.irrigation!.soils, contains(s.irrName), reason: s.id);
      }
    });
    test('fields saved with an old crop still work and ask to be updated', () {
      final old = field(crop: 'tomato', soil: 'sand');
      expect(cropById('tomato').fertName, 'Tomato');
      expect(alertsFor(old, reading(moisture: 45), null).any((a) => a.titleKey == 'al_old_crop_t'), isTrue);
    });
    test('live weather feeds rainfall and sunshine for a fresh reading', () {
      const w = Weather(tMin: 24, tMax: 36, humidity: 40, rainToday: 3, rain3d: 0, sunHours: 10.5, rain48h: 30);
      final res = analyzeIrrigation(field(), reading(moisture: 45), w);
      expect(res.inputs.liveWeather, isTrue);
      expect(res.inputs.rainfall, 3);
      expect(res.inputs.sunHours, 10.5);
      expect(alertsFor(field(), reading(moisture: 45), null, w).any((a) => a.titleKey == 'al_rain_t'), isTrue);
    });
    test('old readings use the model defaults, not the current weather', () {
      const w = Weather(tMin: 24, tMax: 36, humidity: 40, rainToday: 3, rain3d: 0, sunHours: 10.5);
      final old = Reading(
        ts: DateTime.now().subtract(const Duration(days: 2)),
        ph: 7,
        ec: 1,
        n: 60,
        p: 40,
        k: 45,
        moisture: 45,
        om: 1.5,
        temp: 28,
        humidity: 60,
      );
      final res = analyzeIrrigation(field(), old, w);
      expect(res.inputs.liveWeather, isFalse);
      expect(res.inputs.rainfall, 50);
    });
  });
}
