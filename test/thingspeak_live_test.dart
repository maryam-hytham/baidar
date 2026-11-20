// Live check against a real ThingSpeak channel (skipped unless TS_CHANNEL is set):
//   $env:TS_CHANNEL = '123'; $env:TS_READ_KEY = '...'; flutter test test/thingspeak_live_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:baidar/logic/alerts.dart';
import 'package:baidar/logic/analysis.dart';
import 'package:baidar/logic/ml.dart';
import 'package:baidar/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

TreeModel _load(String name) =>
    TreeModel.fromJson(jsonDecode(File('assets/models/$name').readAsStringSync()) as Map<String, dynamic>);

void main() {
  final channel = Platform.environment['TS_CHANNEL'];
  final key = Platform.environment['TS_READ_KEY'] ?? '';

  test('reads the channel and runs both models', () async {
    Models.set(_load('fertilizer_model.json'), _load('irrigation_model.json'));
    final uri = Uri.https('api.thingspeak.com', '/channels/$channel/feeds.json', {
      'results': '100',
      if (key.isNotEmpty) 'api_key': key,
    });
    final req = await HttpClient().getUrl(uri);
    final body = await (await req.close()).transform(utf8.decoder).join();
    final feeds = (jsonDecode(body) as Map)['feeds'] as List;
    final readings = [for (final f in feeds) ?Reading.fromThingSpeak(Map<String, dynamic>.from(f as Map))];
    expect(readings, isNotEmpty);

    final field = Field(
      id: 'f',
      name: 'Test',
      lat: 24.3,
      lng: 56.7,
      area: 10,
      crop: 'wheat',
      soil: 'loamy',
      seasonStart: DateTime.now(),
      seasonDays: 120,
      deviceId: 'BDR-0001',
    );
    final levels = <IrrLevel, int>{};
    for (final r in readings) {
      final l = analyzeIrrigation(field, r).level;
      levels[l] = (levels[l] ?? 0) + 1;
    }
    final last = readings.last;
    final a = analyze(field, last);
    // ignore: avoid_print
    print('''
readings from ThingSpeak: ${readings.length} (${readings.first.ts} → ${last.ts})
watering levels over the period: ${levels.map((k, v) => MapEntry(k.name, v))}
LAST reading: N ${last.n} P ${last.p} K ${last.k} · moisture ${last.moisture}% · ${last.temp}°C · ${last.humidity}%
  irrigation: ${a.irr.level.name} ${(a.irr.confidence * 100).round()}% · because ${a.irr.factors.map((f) => '${f.feature} ${f.value.round()}').join(', ')}
  fertilizer: ${a.fert.locked ? 'locked' : '${a.fert.bestKey} ${(a.fert.confidence * 100).round()}%'} · because ${a.fert.factors.map((f) => '${f.feature} ${f.value.round()}').join(', ')}
  alerts: ${alertsFor(field, last, null).map((x) => '${x.warning ? '⚠' : '•'} ${x.titleKey}').join(' | ')}
''');
  }, skip: channel == null ? 'set TS_CHANNEL to run' : false);
}
