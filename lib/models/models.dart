import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _ts(Object? v) => v is Timestamp ? v.toDate() : null;
double _d(Object? v, [double f = 0]) => v is num ? v.toDouble() : f;

/// A reading is "fresh" (device online) if it is younger than this.
const freshWindow = Duration(minutes: 60);

class Field {
  Field({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.area,
    required this.crop,
    required this.soil,
    required this.seasonStart,
    required this.seasonDays,
    this.deviceId,
  });

  final String id, name, crop, soil;
  final double lat, lng, area;
  final DateTime seasonStart;
  final int seasonDays;
  final String? deviceId;

  factory Field.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const {};
    return Field(
      id: doc.id,
      name: m['name'] as String? ?? '',
      lat: _d(m['lat']),
      lng: _d(m['lng']),
      area: _d(m['area']),
      crop: m['crop'] as String? ?? 'wheat',
      soil: m['soil'] as String? ?? 'loam',
      seasonStart: _ts(m['seasonStart']) ?? DateTime.now(),
      seasonDays: (m['seasonDays'] as num?)?.toInt() ?? 120,
      deviceId: m['deviceId'] as String?,
    );
  }

  String get place => '${lat.toStringAsFixed(3)}°, ${lng.toStringAsFixed(3)}°';

  int get seasonDay {
    final d = DateTime.now().difference(seasonStart).inDays + 1;
    return d.clamp(1, seasonDays);
  }
}

class Device {
  Device({required this.id, required this.name, this.fieldId, this.lastSeen, this.channelId});

  final String id, name;
  final String? fieldId;
  final DateTime? lastSeen;

  /// The device's cloud data source, copied from the admin `stations` registry when paired.
  final String? channelId;

  bool get isThingSpeak => channelId != null && channelId!.isNotEmpty;

  factory Device.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const {};
    return Device(
      id: doc.id,
      name: m['name'] as String? ?? doc.id,
      fieldId: m['fieldId'] as String?,
      lastSeen: _ts(m['lastSeen']),
      channelId: m['channelId'] as String?,
    );
  }

  bool get online => lastSeen != null && DateTime.now().difference(lastSeen!) < freshWindow;
}

class Reading {
  Reading({
    this.id = '',
    required this.ts,
    required this.ph,
    required this.ec,
    required this.n,
    required this.p,
    required this.k,
    required this.moisture,
    required this.om,
    required this.temp,
    required this.humidity,
    this.source = 'device',
  });

  final String id;
  final DateTime ts;

  /// pH, EC (dS/m), N/P/K (mg/kg), moisture (% volumetric), organic matter (%),
  /// air temperature (°C), air humidity (%).
  final double ph, ec, n, p, k, moisture, om, temp, humidity;

  /// 'device', 'thingspeak' or 'manual'
  final String source;

  bool get fresh => DateTime.now().difference(ts) < freshWindow;
  bool get manual => source == 'manual';

  factory Reading.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const {};
    return Reading(
      id: doc.id,
      ts: _ts(m['ts']) ?? DateTime.now(),
      ph: _d(m['ph'], 7),
      ec: _d(m['ec'], 1),
      n: _d(m['n']),
      p: _d(m['p']),
      k: _d(m['k']),
      moisture: _d(m['moisture']),
      om: _d(m['om'], 1.5),
      temp: _d(m['temp'], 22),
      humidity: _d(m['humidity'], 50),
      source: m['source'] as String? ?? 'device',
    );
  }

  Map<String, dynamic> toMap() => {
    'ts': Timestamp.fromDate(ts),
    'ph': ph,
    'ec': ec,
    'n': n,
    'p': p,
    'k': k,
    'moisture': moisture,
    'om': om,
    'temp': temp,
    'humidity': humidity,
    'source': source,
  };

  /// ThingSpeak channel fields: 1 pH · 2 EC · 3 N · 4 P · 5 K · 6 moisture · 7 temperature · 8 humidity.
  /// Returns null if a value the models need (N, P, K, moisture, temperature, humidity) is missing.
  static Reading? fromThingSpeak(Map<String, dynamic> feed) {
    double? v(int i) => double.tryParse('${feed['field$i'] ?? ''}'.trim());
    final ts = DateTime.tryParse('${feed['created_at'] ?? ''}');
    final n = v(3), p = v(4), k = v(5), moisture = v(6), temp = v(7), humidity = v(8);
    if (ts == null || n == null || p == null || k == null || moisture == null || temp == null || humidity == null) {
      return null;
    }
    return Reading(
      id: 'ts_${feed['entry_id']}',
      ts: ts.toLocal(),
      ph: v(1) ?? 7,
      ec: v(2) ?? 1,
      n: n,
      p: p,
      k: k,
      moisture: moisture,
      om: 1.5,
      temp: temp,
      humidity: humidity,
      source: 'thingspeak',
    );
  }

  /// Plausible random reading (in the ranges the models were trained on),
  /// used by "Send test reading" while no hardware exists.
  factory Reading.demo() {
    final r = math.Random();
    double between(double a, double b, [int dp = 1]) {
      final v = a + r.nextDouble() * (b - a);
      final f = math.pow(10, dp);
      return (v * f).round() / f;
    }

    return Reading(
      ts: DateTime.now(),
      ph: between(5.6, 8.4),
      ec: between(0.4, 6.5),
      n: between(10, 140, 0),
      p: between(10, 90, 0),
      k: between(10, 200, 0),
      moisture: between(15, 65, 0),
      om: between(0.6, 3.5),
      temp: between(18, 38, 0),
      humidity: between(40, 80, 0),
    );
  }
}

class HistoryEntry {
  HistoryEntry({
    required this.id,
    required this.fieldId,
    required this.fieldName,
    required this.type,
    required this.resultKey,
    required this.ts,
    required this.model,
  });

  final String id, fieldId, fieldName, type, resultKey, model;
  final DateTime ts;

  factory HistoryEntry.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const {};
    return HistoryEntry(
      id: doc.id,
      fieldId: m['fieldId'] as String? ?? '',
      fieldName: m['fieldName'] as String? ?? '',
      type: m['type'] as String? ?? 'soil',
      resultKey: m['resultKey'] as String? ?? '',
      ts: _ts(m['ts']) ?? DateTime.now(),
      model: m['model'] as String? ?? '',
    );
  }
}

/// Today's weather and the short forecast for a field (Open-Meteo).
class Weather {
  const Weather({
    required this.tMin,
    required this.tMax,
    required this.humidity,
    required this.rainToday,
    required this.rain3d,
    this.sunHours,
    this.rain48h = 0,
    this.at,
    this.days = const [],
  });

  /// °C, %, mm. [rain3d] = next 3 days after today; [rain48h] = today + tomorrow.
  final double tMin, tMax, humidity, rainToday, rain3d, rain48h;

  /// Hours of sunshine today (null if unknown).
  final double? sunHours;

  /// When this forecast was fetched.
  final DateTime? at;

  /// Today and the next days (for the forecast page).
  final List<DayForecast> days;
  double get tMean => (tMin + tMax) / 2;
}

/// One day of the forecast. [code] is the WMO weather code from Open-Meteo.
class DayForecast {
  const DayForecast({
    required this.date,
    required this.tMin,
    required this.tMax,
    required this.rain,
    this.rainChance,
    required this.code,
  });
  final DateTime date;
  final double tMin, tMax, rain;
  final int? rainChance;
  final int code;
}
