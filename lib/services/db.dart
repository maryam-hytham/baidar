import 'package:cloud_firestore/cloud_firestore.dart' hide Field;
import 'package:firebase_auth/firebase_auth.dart';

import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../models/models.dart';
import '../logic/ml.dart';
import 'sms.dart';
import 'weather.dart';

class DeviceTakenException implements Exception {}

/// The device ID is not in the `stations` registry.
class DeviceUnknownException implements Exception {}

/// Firestore layout:
///   users/{uid}                                   profile + notification prefs
///   users/{uid}/fields/{fieldId}                  fields
///   users/{uid}/fields/{fieldId}/readings/{id}    sensor / manual readings
///   users/{uid}/history/{id}                      harvests (past seasons)
///   devices/{deviceId}                            global, ownerId = uid (one owner per device)
///   stations/{deviceId}                           admin-only registry: device ID -> data source (ThingSpeak channel)
///   feedback/{id}                                 user feedback
class Db {
  Db._();

  static final _fs = FirebaseFirestore.instance;
  static String get uid => FirebaseAuth.instance.currentUser!.uid;

  /// True when the signed-in email has a document in `admins` (added from the Firebase console only).
  /// The rules let a user read only the document named after their own email.
  static Future<bool> isAdmin() async {
    final email = FirebaseAuth.instance.currentUser?.email;
    if (email == null) return false;
    try {
      return (await _fs.collection('admins').doc(email.toLowerCase()).get()).exists;
    } catch (_) {
      return false;
    }
  }

  static DocumentReference<Map<String, dynamic>> get userDoc => _fs.collection('users').doc(uid);
  static CollectionReference<Map<String, dynamic>> get _fields => userDoc.collection('fields');
  static CollectionReference<Map<String, dynamic>> get _history => userDoc.collection('history');
  static CollectionReference<Map<String, dynamic>> get _devices => _fs.collection('devices');
  static CollectionReference<Map<String, dynamic>> _readings(String fieldId) =>
      _fields.doc(fieldId).collection('readings');

  // ---------- Profile ----------
  static Future<void> createProfile(String name, String email) => userDoc.set({
    'name': name,
    'email': email,
    'urgentAlerts': true,
    'dailyRecs': true,
    'createdAt': FieldValue.serverTimestamp(),
  }, SetOptions(merge: true));

  static Stream<Map<String, dynamic>> profile() => userDoc.snapshots().map((d) => d.data() ?? const {});

  static Future<void> updateProfile(Map<String, dynamic> data) => userDoc.set(data, SetOptions(merge: true));

  /// Saves the phone number and SMS settings. [phone] must already be in +CCNNNNNNNN form (or null to remove it).
  static Future<void> saveSmsSettings({required String? phone, required bool smsAlerts, required String lang}) =>
      userDoc.set({
        'phone': phone ?? FieldValue.delete(),
        'smsAlerts': phone != null && smsAlerts,
        'smsLang': lang,
      }, SetOptions(merge: true));

  static Future<void> sendFeedback(String text, String locale) =>
      _fs.collection('feedback').add({'uid': uid, 'text': text, 'locale': locale, 'ts': FieldValue.serverTimestamp()});

  // ---------- Fields ----------
  static Stream<List<Field>> fields() =>
      _fields.orderBy('createdAt').snapshots().map((s) => s.docs.map(Field.fromDoc).toList());

  static Stream<Field?> field(String id) => _fields.doc(id).snapshots().map((d) => d.exists ? Field.fromDoc(d) : null);

  static Future<Field?> getField(String id) async {
    final d = await _fields.doc(id).get();
    return d.exists ? Field.fromDoc(d) : null;
  }

  static Future<String> addField({
    required String name,
    required double lat,
    required double lng,
    required double area,
    required String crop,
    required String soil,
    required DateTime seasonStart,
    required int seasonDays,
  }) async {
    final ref = await _fields.add({
      'name': name,
      'lat': lat,
      'lng': lng,
      'area': area,
      'crop': crop,
      'soil': soil,
      'seasonStart': Timestamp.fromDate(seasonStart),
      'seasonDays': seasonDays,
      'deviceId': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  /// Updates a field's details (name, area, crop, soil, season).
  static Future<void> updateField(String id, Map<String, dynamic> data) => _fields.doc(id).update(data);

  /// The farmer harvested: logs the harvest and starts a new season with [newCrop].
  static Future<void> startNewSeason(Field f, {required String newCrop, required DateTime planted}) async {
    final batch = _fs.batch();
    batch.update(_fields.doc(f.id), {'crop': newCrop, 'seasonStart': Timestamp.fromDate(planted)});
    batch.set(_history.doc(), {
      'fieldId': f.id,
      'fieldName': f.name,
      'type': 'harvest',
      'resultKey': 'crop_${f.crop}',
      'model': newCrop,
      'ts': Timestamp.now(),
    });
    await batch.commit();
  }

  static Future<void> deleteField(Field f) async {
    final readings = await _readings(f.id).get();
    var batch = _fs.batch();
    var n = 0;
    for (final d in readings.docs) {
      batch.delete(d.reference);
      if (++n % 400 == 0) {
        await batch.commit();
        batch = _fs.batch();
      }
    }
    for (final d in (await _history.where('fieldId', isEqualTo: f.id).get()).docs) {
      batch.delete(d.reference);
      if (++n % 400 == 0) {
        await batch.commit();
        batch = _fs.batch();
      }
    }
    if (f.deviceId != null) batch.delete(_devices.doc(f.deviceId));
    batch.delete(_fields.doc(f.id));
    await batch.commit();
  }

  /// Removes the History entries of one field (used by the admin Test lab, which recreates its test field).
  static Future<void> deleteHistoryOf(String fieldId) async {
    final snap = await _history.where('fieldId', isEqualTo: fieldId).get();
    var batch = _fs.batch();
    var n = 0;
    for (final d in snap.docs) {
      batch.delete(d.reference);
      if (++n % 400 == 0) {
        await batch.commit();
        batch = _fs.batch();
      }
    }
    await batch.commit();
  }

  // ---------- Readings ----------
  static Stream<Reading?> latestReading(String fieldId) =>
      _readings(fieldId)
          .orderBy('ts', descending: true)
          .limit(1)
          .snapshots()
          .map((s) => s.docs.isEmpty ? null : Reading.fromDoc(s.docs.first));

  /// Readings since [since], oldest first (for the dashboard charts).
  static Stream<List<Reading>> readingsSince(String fieldId, DateTime since) =>
      _readings(fieldId)
          .where('ts', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
          .orderBy('ts')
          .limitToLast(720)
          .snapshots()
          .map((s) => s.docs.map(Reading.fromDoc).toList());

  static Future<DateTime?> latestReadingTime(String fieldId) async {
    final s = await _readings(fieldId).orderBy('ts', descending: true).limit(1).get();
    return s.docs.isEmpty ? null : Reading.fromDoc(s.docs.first).ts;
  }

  /// Saves a reading and refreshes the device heartbeat.
  static Future<void> addReading(Field f, Reading r) => addReadings(f, [r]);

  /// Saves readings (a reading with an id, e.g. a ThingSpeak entry, is written to that id so it is
  /// never stored twice) and logs the Fertilizer, Irrigation, Soil Health and Crop results to History.
  static Future<void> addReadings(Field f, List<Reading> rs) async {
    if (rs.isEmpty) return;
    await Models.load();
    final weather = await WeatherService.get(f.lat, f.lng);
    final annualRain = Models.crop == null ? null : await WeatherService.annualRain(f.lat, f.lng);
    // A Firestore batch holds at most 500 writes; each reading writes 1 reading + 4 history entries.
    const perBatch = 80;
    for (var i = 0; i < rs.length; i += perBatch) {
      final chunk = rs.skip(i).take(perBatch).toList();
      final last = i + perBatch >= rs.length;
      final batch = _fs.batch();
      for (final r in chunk) {
        final a = analyze(f, r, weather);
        batch.set(r.id.isEmpty ? _readings(f.id).doc() : _readings(f.id).doc(r.id), r.toMap());
        void log(String type, String key, String model) =>
            batch.set(_history.doc(r.id.isEmpty ? null : '${f.id}_${r.id}_$type'), {
              'fieldId': f.id,
              'fieldName': f.name,
              'type': type,
              'resultKey': key,
              'model': model,
              'ts': Timestamp.fromDate(r.ts),
            });
        log('fertilizer', a.fert.locked ? 'locked' : a.fert.bestKey!, fertModelVersion);
        log('irrigation', a.irr.level.key, irrModelVersion);
        final soil = analyzeSoilHealth(r);
        if (soil != null) log('soil', soil.cls.key, soilModelVersion);
        final crop = analyzeCrop(f, r, annualRain);
        if (crop != null) log('crop', crop.bestKey, cropModelVersion);
      }
      if (last && !rs.first.manual && f.deviceId != null) {
        final newest = rs.map((r) => r.ts).reduce((a, b) => a.isAfter(b) ? a : b);
        // Also removes a read key copied by older app versions.
        batch.update(_devices.doc(f.deviceId), {'lastSeen': Timestamp.fromDate(newest), 'readKey': FieldValue.delete()});
      }
      await batch.commit();
    }
    await SmsAlerts.onNewReadings(f, rs, weather);
  }

  static Future<void> sendTestReading(String fieldId) async {
    final f = await getField(fieldId);
    if (f != null) await addReading(f, Reading.demo());
  }

  // ---------- Devices ----------
  static Stream<List<Device>> devices() => _devices
      .where('ownerId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map(Device.fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name)));

  static Future<Device?> getDevice(String id) async {
    final d = await _devices.doc(id).get();
    return d.exists ? Device.fromDoc(d) : null;
  }

  /// Pairs [deviceId] with [fieldId]. The device must be listed in `stations/{deviceId}` (added by the
  /// admin when the device is built). Its data source is copied onto the device, so the farmer never
  /// sees it. Returns true if the device has a live data source.
  /// Throws [DeviceUnknownException] or [DeviceTakenException].
  static Future<bool> pairDevice({required String deviceId, required String name, required String fieldId}) async {
    final station = await _fs.collection('stations').doc(deviceId).get();
    if (!station.exists) throw DeviceUnknownException();
    final channelId = station.data()?['channelId']?.toString();
    final ref = _devices.doc(deviceId);
    DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await ref.get();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw DeviceTakenException();
      rethrow;
    }
    if (snap.exists && snap.data()?['ownerId'] != uid) throw DeviceTakenException();

    final fieldSnap = await _fields.doc(fieldId).get();
    final oldDevice = fieldSnap.data()?['deviceId'] as String?;
    final prevField = snap.data()?['fieldId'] as String?;

    final batch = _fs.batch();
    if (oldDevice != null && oldDevice != deviceId) batch.delete(_devices.doc(oldDevice));
    if (prevField != null && prevField != fieldId) batch.update(_fields.doc(prevField), {'deviceId': null});
    // Full overwrite (no merge): the device keeps only the allowed fields. The ThingSpeak read key
    // stays in `stations` and is read only when syncing.
    batch.set(ref, {
      'ownerId': uid,
      'name': name,
      'fieldId': fieldId,
      'pairedAt': FieldValue.serverTimestamp(),
      'lastSeen': snap.data()?['lastSeen'],
      'channelId': channelId,
    });
    batch.update(_fields.doc(fieldId), {'deviceId': deviceId});
    await batch.commit();
    return channelId != null && channelId.isNotEmpty;
  }

  /// The ThingSpeak read key for [deviceId] (only readable by the device's owner).
  static Future<String?> stationReadKey(String deviceId) async {
    final s = await _fs.collection('stations').doc(deviceId).get();
    return s.data()?['readKey']?.toString();
  }

  /// Deletes everything this farmer stored (fields, readings, history, devices, profile).
  /// The caller then deletes the sign-in account.
  static Future<void> deleteAllMyData() async {
    Future<void> wipe(Query<Map<String, dynamic>> q) async {
      while (true) {
        final page = await q.limit(400).get();
        if (page.docs.isEmpty) return;
        final b = _fs.batch();
        for (final d in page.docs) {
          b.delete(d.reference);
        }
        await b.commit();
      }
    }

    final fields = await _fields.get();
    for (final f in fields.docs) {
      await wipe(f.reference.collection('readings'));
    }
    await wipe(_fields);
    await wipe(_history);
    await wipe(_devices.where('ownerId', isEqualTo: uid));
    await userDoc.delete();
  }

  /// Removes the device from this account so it can be paired again.
  static Future<void> unpairDevice(Device d) async {
    final batch = _fs.batch();
    if (d.fieldId != null) batch.update(_fields.doc(d.fieldId), {'deviceId': null});
    batch.delete(_devices.doc(d.id));
    await batch.commit();
  }

  // ---------- Past seasons ----------
  /// The field's harvests, newest first (logged by [startNewSeason]).
  static Stream<List<HistoryEntry>> harvests(String fieldId) => _history
      .where('fieldId', isEqualTo: fieldId)
      .where('type', isEqualTo: 'harvest')
      .snapshots()
      .map((s) => s.docs.map(HistoryEntry.fromDoc).toList()..sort((a, b) => b.ts.compareTo(a.ts)));

  /// Every logged result (model runs and harvests), newest first.
  static Stream<List<HistoryEntry>> history() => _history
      .orderBy('ts', descending: true)
      .limit(300)
      .snapshots()
      .map((s) => s.docs.map(HistoryEntry.fromDoc).toList());
}
