// Runs both models on example readings and prints what the app would show.
// Run: flutter test test/scenarios_test.dart --reporter expanded
import 'dart:convert';
import 'dart:io';

import 'package:baidar/logic/analysis.dart';
import 'package:baidar/logic/ml.dart';
import 'package:baidar/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

TreeModel _load(String name) =>
    TreeModel.fromJson(jsonDecode(File('assets/models/$name').readAsStringSync()) as Map<String, dynamic>);

void main() {
  Models.set(_load('fertilizer_model.json'), _load('irrigation_model.json'));

  final scenarios = <(String, String, String, Reading)>[
    ('Urgent watering', 'wheat', 'loamy', _r(60, 40, 45, 15, 30, 40)),
    ('Medium watering', 'wheat', 'loamy', _r(60, 40, 45, 30, 28, 55)),
    ('Light watering', 'wheat', 'loamy', _r(60, 40, 45, 50, 27, 55)),
    ('No watering', 'wheat', 'loamy', _r(60, 40, 45, 70, 25, 60)),
    ('Doc TC-F01 (Sandy, Wheat)', 'wheat', 'sandy', _r(40, 50, 30, 40, 28, 60)),
    ('Doc TC-F08 (N=5, P=100, K=100)', 'wheat', 'sandy', _r(5, 100, 100, 40, 28, 60)),
    ('Low nitrogen', 'maize', 'loamy', _r(10, 80, 100, 35, 25, 55)),
    ('Low potassium', 'cotton', 'clayey', _r(70, 45, 10, 45, 26, 60)),
    ('Hot and dry air', 'barley', 'sandy', _r(60, 40, 45, 45, 40, 20)),
  ];

  test('model results for example readings', () {
    final out = StringBuffer();
    for (final (name, crop, soil, r) in scenarios) {
      final f = Field(
        id: 'f',
        name: name,
        lat: 24.3,
        lng: 56.7,
        area: 10,
        crop: crop,
        soil: soil,
        seasonStart: DateTime.now(),
        seasonDays: 120,
      );
      final a = analyze(f, r);
      final fert = a.fert.locked
          ? 'LOCKED (water first)'
          : '${a.fert.bestKey} ${(a.fert.confidence * 100).round()}%  '
                '(next: ${a.fert.ranked.skip(1).take(2).map((e) => '${e.$1} ${(e.$2 * 100).round()}%').join(', ')})';
      out
        ..writeln('== $name  [crop $crop, soil $soil]')
        ..writeln('   readings: N ${r.n} P ${r.p} K ${r.k} · moisture ${r.moisture}% · ${r.temp}°C · ${r.humidity}%')
        ..writeln(
          '   irrigation: ${a.irr.level.name.toUpperCase()} ${(a.irr.confidence * 100).round()}%'
          '  because: ${a.irr.factors.map((x) => '${x.feature} ${x.value.round()}').join(', ')}',
        )
        ..writeln('   fertilizer: $fert')
        ..writeln(
          a.fert.locked
              ? ''
              : '   because: ${a.fert.factors.map((x) => '${x.feature} ${x.value.round()}').join(', ')}\n',
        );
    }
    // ignore: avoid_print
    print(out);
  });
}

Reading _r(double n, double p, double k, double moisture, double temp, double hum) =>
    Reading(ts: DateTime.now(), ph: 7, ec: 1, n: n, p: p, k: k, moisture: moisture, om: 1.5, temp: temp, humidity: hum);
