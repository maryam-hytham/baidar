import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'db.dart';

class ThingSpeakException implements Exception {
  ThingSpeakException(this.code);

  /// 'not_found' (wrong channel id or private without key) | 'network'
  final String code;
}

/// Pulls readings from a ThingSpeak channel into Firestore.
///
/// Channel fields: 1 pH · 2 EC · 3 N · 4 P · 5 K · 6 moisture · 7 temperature · 8 humidity.
class ThingSpeak {
  ThingSpeak._();

  static final _busy = <String>{};

  static Future<List<Map<String, dynamic>>> feeds(String channelId, String? readKey, {int results = 20}) async {
    final uri = Uri.https('api.thingspeak.com', '/channels/$channelId/feeds.json', {
      'results': '$results',
      if (readKey != null && readKey.isNotEmpty) 'api_key': readKey,
    });
    final http.Response res;
    try {
      res = await http.get(uri).timeout(const Duration(seconds: 12));
    } catch (_) {
      throw ThingSpeakException('network');
    }
    if (res.statusCode != 200 || res.body.trim() == '-1') throw ThingSpeakException('not_found');
    final body = jsonDecode(res.body);
    if (body is! Map || body['feeds'] is! List) throw ThingSpeakException('not_found');
    return [for (final f in body['feeds'] as List) Map<String, dynamic>.from(f as Map)];
  }

  /// Checks a channel before pairing. Returns the channel name (or null).
  static Future<String?> check(String channelId, String? readKey) async {
    final uri = Uri.https('api.thingspeak.com', '/channels/$channelId/feeds.json', {
      'results': '0',
      if (readKey != null && readKey.isNotEmpty) 'api_key': readKey,
    });
    final http.Response res;
    try {
      res = await http.get(uri).timeout(const Duration(seconds: 12));
    } catch (_) {
      throw ThingSpeakException('network');
    }
    if (res.statusCode != 200 || res.body.trim() == '-1') throw ThingSpeakException('not_found');
    final body = jsonDecode(res.body);
    return body is Map && body['channel'] is Map ? (body['channel'] as Map)['name'] as String? : null;
  }

  /// Saves new channel entries for [field] (paired with ThingSpeak [device]). Returns how many were added.
  /// The first sync imports the last 100 entries (so the dashboard has history); later syncs take every
  /// entry since the last saved one.
  static Future<int> sync(Field field, Device device) async {
    final channel = device.channelId;
    if (channel == null || !_busy.add(field.id)) return 0;
    try {
      final last = await Db.latestReadingTime(field.id);
      final list = await feeds(channel, device.readKey, results: last == null ? 100 : 20);
      final readings = [for (final f in list) ?Reading.fromThingSpeak(f)]
          .where((r) => last == null || r.ts.isAfter(last))
          .toList();
      await Db.addReadings(field, readings);
      return readings.length;
    } finally {
      _busy.remove(field.id);
    }
  }
}
