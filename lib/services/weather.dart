import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// Free, key-less forecast from Open-Meteo (https://open-meteo.com). Cached for an hour per place.
/// Returns null when offline; the irrigation model then uses its training fallbacks.
class WeatherService {
  WeatherService._();

  static final _cache = <String, (DateTime, Weather)>{};

  static Future<Weather?> get(double lat, double lng) async {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(hours: 1)) return hit.$2;
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat.toStringAsFixed(3),
        'longitude': lng.toStringAsFixed(3),
        'daily': 'temperature_2m_max,temperature_2m_min,precipitation_sum,sunshine_duration',
        'current': 'relative_humidity_2m',
        'forecast_days': '4',
        'timezone': 'auto',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final daily = j['daily'] as Map<String, dynamic>;
      List<double> nums(String k) => (daily[k] as List).map((e) => (e as num?)?.toDouble() ?? 0).toList();
      final tMax = nums('temperature_2m_max'), tMin = nums('temperature_2m_min'), rain = nums('precipitation_sum');
      final w = Weather(
        tMin: tMin.first,
        tMax: tMax.first,
        humidity: ((j['current'] as Map?)?['relative_humidity_2m'] as num?)?.toDouble() ?? 50,
        rainToday: rain.first,
        rain3d: rain.skip(1).take(3).fold(0.0, (a, b) => a + b),
        rain48h: rain.take(2).fold(0.0, (a, b) => a + b),
        // sunshine_duration is in seconds
        sunHours: daily['sunshine_duration'] is List ? nums('sunshine_duration').first / 3600 : null,
        at: DateTime.now(),
      );
      _cache[key] = (DateTime.now(), w);
      return w;
    } catch (_) {
      return null;
    }
  }
}
