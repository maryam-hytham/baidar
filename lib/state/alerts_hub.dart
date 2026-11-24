import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/alerts.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/weather.dart';

/// One alert and the field it belongs to.
class FieldAlert {
  const FieldAlert(this.field, this.alert, this.readingTime);
  final Field field;
  final AppAlert alert;
  final DateTime? readingTime;

  /// Stable per field, alert kind and day: the same warning counts as new again the next day.
  String get id {
    final d = DateTime.now();
    return '${field.id}|${alert.titleKey}|${d.year}-${d.month}-${d.day}';
  }
}

/// Alerts for all of the user's fields, kept live, with a "seen" state for the bell badge.
class AlertsHub extends ChangeNotifier {
  AlertsHub() {
    _subs.add(Db.fields().listen(_onFields, onError: (_) {}));
    _subs.add(
      Db.devices().listen((d) {
        _devices = d;
        _recompute();
      }, onError: (_) {}),
    );
    Models.load().then((_) => _recompute());
    SharedPreferences.getInstance().then((p) {
      _prefs = p;
      _seen = (p.getStringList(_seenKey) ?? const []).toSet();
      notifyListeners();
    });
    // "Offline" depends on the clock, so re-check now and then.
    _tick = Timer.periodic(const Duration(minutes: 2), (_) => _recompute());
  }

  /// Fixed alerts without Firebase (previews and tests).
  @visibleForTesting
  AlertsHub.fixed(List<FieldAlert> alerts) {
    items = alerts;
    ready = true;
  }

  static const _seenKey = 'seen_alerts';

  final _subs = <StreamSubscription<Object?>>[];
  final _readingSubs = <String, StreamSubscription<Reading?>>{};
  final _readings = <String, Reading?>{};
  final _weather = <String, Weather?>{};
  List<Field> _fields = const [];
  List<Device> _devices = const [];
  SharedPreferences? _prefs;
  Set<String> _seen = {};
  Timer? _tick;
  bool _disposed = false;

  /// Everything, most urgent first.
  List<FieldAlert> items = const [];
  bool ready = false;
  DateTime updatedAt = DateTime.now();

  List<FieldAlert> get warnings => items.where((a) => a.alert.warning).toList();
  bool isNew(FieldAlert a) => a.alert.warning && !_seen.contains(a.id);
  int get unread => items.where(isNew).length;

  List<FieldAlert> forField(String fieldId) => items.where((a) => a.field.id == fieldId).toList();

  void markAllSeen() {
    final ids = items.where((a) => a.alert.warning).map((a) => a.id);
    if (ids.every(_seen.contains)) return;
    _seen.addAll(ids);
    // Keep only today's ids so the list does not grow forever.
    final today = items.isEmpty ? '' : items.first.id.split('|').last;
    _seen.removeWhere((s) => !s.endsWith('|$today'));
    _prefs?.setStringList(_seenKey, _seen.toList());
    notifyListeners();
  }

  void _onFields(List<Field> fields) {
    _fields = fields;
    final ids = fields.map((f) => f.id).toSet();
    for (final id in _readingSubs.keys.where((k) => !ids.contains(k)).toList()) {
      _readingSubs.remove(id)?.cancel();
      _readings.remove(id);
    }
    for (final f in fields) {
      _readingSubs.putIfAbsent(
        f.id,
        () => Db.latestReading(f.id).listen((r) {
          _readings[f.id] = r;
          _recompute();
        }, onError: (_) {}),
      );
      WeatherService.get(f.lat, f.lng).then((w) {
        _weather[f.id] = w;
        _recompute();
      });
    }
    _recompute();
  }

  void _recompute() {
    if (_disposed || !Models.loaded) return;
    final out = <FieldAlert>[];
    for (final f in _fields) {
      final r = _readings[f.id];
      final d = _devices.where((x) => x.id == f.deviceId).firstOrNull;
      for (final a in alertsFor(f, r, d, _weather[f.id])) {
        out.add(FieldAlert(f, a, r?.ts));
      }
    }
    out.sort((x, y) => x.alert.rank.compareTo(y.alert.rank));
    items = out;
    ready = true;
    updatedAt = DateTime.now();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    for (final s in _readingSubs.values) {
      s.cancel();
    }
    super.dispose();
  }
}
