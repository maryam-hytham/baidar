import 'dart:async';

import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import 'admin_data.dart';
import 'thingspeak.dart';
import 'weather.dart';

/// A demo account kept in memory: the whole app runs on it, nothing is written to Firebase, and it is
/// gone when the visitor leaves the demo.
///
/// The farmer's field is paired with the real station BDR-0003, whose public ThingSpeak channel feeds
/// the readings. The admin sees a small set of sample farmers (one of them on the live station).
class DemoStore {
  DemoStore._(this.role, this.ar);

  /// 'farmer' or 'admin'.
  final String role;
  final bool ar;

  static const stationId = 'BDR-0003';
  static const channelId = '3610856';

  final _changes = StreamController<void>.broadcast();
  final profile = <String, dynamic>{};
  final fields = <Field>[];
  final readings = <String, List<Reading>>{}; // oldest first
  final history = <HistoryEntry>[];
  final devices = <Device>[];
  DemoAdmin? admin;
  var _n = 0;

  String newId() => 'demo${++_n}';
  void changed() => _changes.add(null);

  /// The current value now and after every change.
  Stream<T> watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  String _t(String en, String a) => ar ? a : en;

  // ---------- Setup ----------

  /// The live readings of the demo station (oldest first). Empty when the channel cannot be reached.
  static Future<List<Reading>> stationReadings({int results = 400}) async {
    try {
      final feeds = await ThingSpeak.feeds(channelId, null, results: results);
      return [for (final f in feeds) ?Reading.fromThingSpeak(f)]..sort((a, b) => a.ts.compareTo(b.ts));
    } catch (_) {
      return const [];
    }
  }

  static Future<DemoStore> forFarmer({required bool ar}) async {
    final s = DemoStore._('farmer', ar);
    s.profile.addAll({
      'name': s._t('Salim (demo farmer)', 'سالم (مزارع تجريبي)'),
      'email': 'farmer@demo.baidar',
      'urgentAlerts': true,
      'dailyRecs': true,
    });
    final now = DateTime.now();
    final sohar = Field(
      id: 'demo-sohar',
      name: s._t('Sohar farm', 'مزرعة صحار'),
      lat: 24.3460,
      lng: 56.7075,
      area: 8,
      crop: 'wheat',
      soil: 'loamy',
      seasonStart: now.subtract(const Duration(days: 46)),
      seasonDays: 120,
      deviceId: stationId,
    );
    final barka = Field(
      id: 'demo-barka',
      name: s._t('Barka tomatoes', 'طماطم بركاء'),
      lat: 23.6790,
      lng: 57.8850,
      area: 3,
      crop: 'tomato',
      soil: 'sandy_loam',
      seasonStart: now.subtract(const Duration(days: 20)),
      seasonDays: 90,
    );
    s.fields.addAll([sohar, barka]);
    final live = await stationReadings();
    s.devices.add(
      Device(
        id: stationId,
        name: s._t('Sohar station', 'محطة صحار'),
        fieldId: sohar.id,
        lastSeen: live.isEmpty ? null : live.last.ts,
        channelId: channelId,
      ),
    );
    await Models.load();
    await s.addReadings(sohar, live, logLast: 24);
    // The second field has no station: the farmer typed two readings by hand.
    await s.addReadings(barka, [
      Reading(
        ts: now.subtract(const Duration(days: 3)),
        ph: 7.4,
        ec: 1.1,
        n: 38,
        p: 22,
        k: 160,
        moisture: 34,
        om: 1.4,
        temp: 31,
        humidity: 48,
        source: 'manual',
      ),
      Reading(
        ts: now.subtract(const Duration(hours: 5)),
        ph: 7.6,
        ec: 1.3,
        n: 30,
        p: 14,
        k: 150,
        moisture: 17,
        om: 1.3,
        temp: 34,
        humidity: 41,
        source: 'manual',
      ),
    ]);
    return s;
  }

  static Future<DemoStore> forAdmin({required bool ar}) async {
    final s = DemoStore._('admin', ar);
    s.profile.addAll({'name': s._t('Admin (demo)', 'المسؤول (تجريبي)'), 'email': 'admin@demo.baidar'});
    await Models.load();
    s.admin = DemoAdmin(ar: ar, live: await stationReadings(results: 60));
    return s;
  }

  // ---------- Farmer data (same shapes as Db) ----------

  Stream<List<Field>> watchFields() => watch(() => List<Field>.of(fields));
  Field? fieldById(String id) => fields.where((f) => f.id == id).firstOrNull;

  Future<String> addField(Field f) async {
    fields.add(f);
    changed();
    return f.id;
  }

  void replaceField(Field f) {
    final i = fields.indexWhere((x) => x.id == f.id);
    if (i >= 0) fields[i] = f;
    changed();
  }

  void deleteField(String id) {
    fields.removeWhere((f) => f.id == id);
    readings.remove(id);
    history.removeWhere((h) => h.fieldId == id);
    devices.removeWhere((d) => d.fieldId == id);
    changed();
  }

  Reading? latest(String fieldId) {
    final l = readings[fieldId];
    return l == null || l.isEmpty ? null : l.last;
  }

  /// Stores readings and logs the four model results to History, like the real app.
  /// Only the newest [logLast] readings are logged (a long import would only repeat itself).
  Future<void> addReadings(Field f, List<Reading> rs, {int logLast = 1 << 30}) async {
    if (rs.isEmpty) return;
    final list = readings.putIfAbsent(f.id, () => []);
    final seen = {for (final r in list) r.ts};
    final fresh = [
      for (final r in rs)
        if (!seen.contains(r.ts)) r,
    ];
    list
      ..addAll(fresh)
      ..sort((a, b) => a.ts.compareTo(b.ts));
    Weather? weather;
    double? rain;
    try {
      weather = await WeatherService.get(f.lat, f.lng);
      rain = await WeatherService.annualRain(f.lat, f.lng);
    } catch (_) {}
    final toLog = fresh.length > logLast ? fresh.sublist(fresh.length - logLast) : fresh;
    for (final r in toLog) {
      final a = analyze(f, r, weather);
      void log(String type, String key, String model) => history.add(
        HistoryEntry(id: newId(), fieldId: f.id, fieldName: f.name, type: type, resultKey: key, ts: r.ts, model: model),
      );
      log('fertilizer', a.fert.locked ? 'locked' : a.fert.bestKey!, fertModelVersion);
      log('irrigation', a.irr.level.key, irrModelVersion);
      final soil = analyzeSoilHealth(r);
      if (soil != null) log('soil', soil.cls.key, soilModelVersion);
      final crop = analyzeCrop(f, r, rain);
      if (crop != null) log('crop', crop.bestKey, cropModelVersion);
    }
    history.sort((a, b) => b.ts.compareTo(a.ts));
    if (fresh.isNotEmpty && !fresh.first.manual && f.deviceId != null) {
      final i = devices.indexWhere((d) => d.id == f.deviceId);
      if (i >= 0) {
        final d = devices[i];
        devices[i] = Device(id: d.id, name: d.name, fieldId: d.fieldId, lastSeen: list.last.ts, channelId: d.channelId);
      }
    }
    changed();
  }

  void startNewSeason(Field f, String newCrop, DateTime planted) {
    history.insert(
      0,
      HistoryEntry(
        id: newId(),
        fieldId: f.id,
        fieldName: f.name,
        type: 'harvest',
        resultKey: 'crop_${f.crop}',
        ts: DateTime.now(),
        model: newCrop,
      ),
    );
    replaceField(
      Field(
        id: f.id,
        name: f.name,
        lat: f.lat,
        lng: f.lng,
        area: f.area,
        crop: newCrop,
        soil: f.soil,
        seasonStart: planted,
        seasonDays: f.seasonDays,
        deviceId: f.deviceId,
      ),
    );
  }

  /// Pairs [deviceId] with [fieldId]. In the demo only the live station can be paired.
  bool pair(String deviceId, String name, String fieldId) {
    devices.removeWhere((d) => d.id == deviceId || d.fieldId == fieldId);
    for (final f in List.of(fields)) {
      if (f.deviceId == deviceId && f.id != fieldId) _setDevice(f, null);
    }
    devices.add(
      Device(id: deviceId, name: name, fieldId: fieldId, channelId: deviceId == stationId ? channelId : null),
    );
    final f = fieldById(fieldId);
    if (f != null) _setDevice(f, deviceId);
    changed();
    return deviceId == stationId;
  }

  void unpair(Device d) {
    devices.removeWhere((x) => x.id == d.id);
    final f = d.fieldId == null ? null : fieldById(d.fieldId!);
    if (f != null) _setDevice(f, null);
    changed();
  }

  void _setDevice(Field f, String? deviceId) => replaceField(
    Field(
      id: f.id,
      name: f.name,
      lat: f.lat,
      lng: f.lng,
      area: f.area,
      crop: f.crop,
      soil: f.soil,
      seasonStart: f.seasonStart,
      seasonDays: f.seasonDays,
      deviceId: deviceId,
    ),
  );
}

/// The admin demo: sample farmers and stations kept in memory. Actions change only this copy.
class DemoAdmin implements AdminSource {
  DemoAdmin({required bool ar, required List<Reading> live}) {
    String t(String en, String a) => ar ? a : en;
    final now = DateTime.now();
    Reading r(double ph, double ec, double n, double p, double k, double m, double temp, double hum, Duration ago) =>
        Reading(
          ts: now.subtract(ago),
          ph: ph,
          ec: ec,
          n: n,
          p: p,
          k: k,
          moisture: m,
          om: 1.5,
          temp: temp,
          humidity: hum,
          source: 'thingspeak',
        );
    Field f(
      String id,
      String name,
      double lat,
      double lng,
      double area,
      String crop,
      String soil,
      int day,
      String? dev,
    ) => Field(
      id: id,
      name: name,
      lat: lat,
      lng: lng,
      area: area,
      crop: crop,
      soil: soil,
      seasonStart: now.subtract(Duration(days: day)),
      seasonDays: 120,
      deviceId: dev,
    );
    final liveLast = live.isEmpty ? null : live.last;

    _users = [
      AdminUser(
        id: 'u1',
        name: t('Salim Al-Balushi', 'سالم البلوشي'),
        email: 'salim@example.om',
        joined: now.subtract(const Duration(days: 74)),
        phone: '+96891234567',
        farms: [
          AdminFarm(
            field: f(
              'f1',
              t('Sohar farm', 'مزرعة صحار'),
              24.346,
              56.7075,
              8,
              'wheat',
              'loamy',
              46,
              DemoStore.stationId,
            ),
            latest: liveLast,
          ),
        ],
      ),
      AdminUser(
        id: 'u2',
        name: t('Aisha Al-Harthi', 'عائشة الحارثي'),
        email: 'aisha@example.om',
        joined: now.subtract(const Duration(days: 52)),
        farms: [
          AdminFarm(
            field: f(
              'f2',
              t('Barka greenhouse', 'بيت بركاء المحمي'),
              23.679,
              57.885,
              3,
              'tomato',
              'sandy_loam',
              30,
              'BDR-0007',
            ),
            latest: r(7.3, 1.2, 41, 26, 170, 12, 38, 30, const Duration(minutes: 20)),
          ),
        ],
      ),
      AdminUser(
        id: 'u3',
        name: t('Hamad Al-Kindi', 'حمد الكندي'),
        email: 'hamad@example.om',
        joined: now.subtract(const Duration(days: 120)),
        farms: [
          AdminFarm(
            field: f('f3', t('Nizwa palms', 'نخيل نزوى'), 22.933, 57.531, 15, 'date_palm', 'sandy', 200, 'BDR-0011'),
            latest: r(8.4, 4.6, 33, 18, 210, 29, 36, 22, const Duration(minutes: 45)),
          ),
          AdminFarm(field: f('f4', t('Birkat Al Mouz', 'بركة الموز'), 22.915, 57.67, 4, 'onion', 'loam', 12, null)),
        ],
      ),
      AdminUser(
        id: 'u4',
        name: t('Fatma Al-Shamsi', 'فاطمة الشامسي'),
        email: 'fatma@example.om',
        joined: now.subtract(const Duration(days: 33)),
        farms: [
          AdminFarm(
            field: f('f5', t('Ibri maize', 'ذرة عبري'), 23.225, 56.515, 10, 'maize', 'clay_loam', 40, null),
            latest: Reading(
              ts: now.subtract(const Duration(days: 2)),
              ph: 6.9,
              ec: 0.8,
              n: 12,
              p: 8,
              k: 95,
              moisture: 38,
              om: 1.1,
              temp: 29,
              humidity: 44,
              source: 'manual',
            ),
          ),
        ],
      ),
      AdminUser(
        id: 'u5',
        name: t('Khalid Al-Amri', 'خالد العامري'),
        email: 'khalid@example.om',
        joined: now.subtract(const Duration(days: 9)),
        farms: [
          AdminFarm(
            field: f('f6', t('Rustaq barley', 'شعير الرستاق'), 23.39, 57.424, 6, 'barley', 'loam', 15, 'BDR-0014'),
            latest: r(7.1, 0.9, 52, 30, 180, 41, 27, 55, const Duration(days: 4)),
          ),
        ],
      ),
      AdminUser(
        id: 'u6',
        name: t('Maryam Al-Lawati', 'مريم اللواتية'),
        email: 'maryam@example.om',
        joined: now.subtract(const Duration(days: 1)),
      ),
      AdminUser(
        id: 'u7',
        name: t('Yousuf Al-Hinai', 'يوسف الهنائي'),
        email: 'yousuf@example.om',
        joined: now.subtract(const Duration(days: 60)),
        disabled: true,
      ),
      AdminUser(
        id: 'u8',
        name: t('Admin (you)', 'المسؤول (أنت)'),
        email: 'admin@demo.baidar',
        joined: now.subtract(const Duration(days: 200)),
        admin: true,
      ),
    ];
    _stations = [
      StationRow(
        id: DemoStore.stationId,
        channel: DemoStore.channelId,
        ownerId: 'u1',
        fieldId: 'f1',
        lastSeen: liveLast?.ts,
      ),
      StationRow(
        id: 'BDR-0007',
        channel: '3610870',
        ownerId: 'u2',
        fieldId: 'f2',
        lastSeen: now.subtract(const Duration(minutes: 20)),
      ),
      StationRow(
        id: 'BDR-0011',
        channel: '3610871',
        ownerId: 'u3',
        fieldId: 'f3',
        lastSeen: now.subtract(const Duration(minutes: 45)),
      ),
      StationRow(
        id: 'BDR-0014',
        channel: '3610872',
        ownerId: 'u5',
        fieldId: 'f6',
        lastSeen: now.subtract(const Duration(days: 4)),
      ),
      StationRow(id: 'BDR-0015', channel: '3610873'),
      StationRow(id: 'BDR-0016'),
    ];
  }

  late List<AdminUser> _users;
  late List<StationRow> _stations;

  @override
  bool get isDemo => true;

  @override
  Future<AdminSnapshot> load() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return AdminSnapshot(users: List.of(_users), stations: List.of(_stations), at: DateTime.now());
  }

  @override
  Future<void> setDisabled(AdminUser u, bool v) async =>
      _users = [for (final x in _users) x.id == u.id ? x.copy(disabled: v) : x];

  @override
  Future<void> setAdmin(AdminUser u, bool v) async =>
      _users = [for (final x in _users) x.id == u.id ? x.copy(admin: v) : x];

  @override
  Future<void> resetPassword(AdminUser u) async {}

  @override
  Future<void> unpair(StationRow s) async {
    _stations = [for (final x in _stations) x.id == s.id ? StationRow(id: x.id, channel: x.channel) : x];
    _users = [
      for (final u in _users)
        u.copy(
          farms: [
            for (final f in u.farms)
              f.field.deviceId == s.id ? AdminFarm(field: f.withoutDevice(), latest: f.latest) : f,
          ],
        ),
    ];
  }

  @override
  Future<void> addStation(String id, String? channel) async {
    if (_stations.any((s) => s.id == id)) throw StateError('exists');
    _stations = [..._stations, StationRow(id: id, channel: channel)];
  }

  @override
  Future<void> createAdmin(String name, String email, String password) async {
    final mail = email.trim().toLowerCase();
    if (_users.any((u) => u.email.toLowerCase() == mail)) throw StateError('exists');
    _users = [
      ..._users,
      AdminUser(id: 'a${_users.length + 1}', name: name.trim(), email: mail, joined: DateTime.now(), admin: true),
    ];
  }
}
