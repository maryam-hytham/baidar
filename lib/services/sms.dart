import 'package:cloud_firestore/cloud_firestore.dart' hide Field;

import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/phone.dart';
import '../models/models.dart';
import 'db.dart';

/// Urgent SMS alerts.
///
/// The app does not send SMS itself. It puts a message in the `smsQueue` collection; a small program
/// on the administrator's computer (tool/sms-notifier) reads the queue and sends it through an SMS provider.
/// The rules only accept a message addressed to the phone number saved in the farmer's own profile.
class SmsAlerts {
  SmsAlerts._();

  static CollectionReference<Map<String, dynamic>> get _queue => FirebaseFirestore.instance.collection('smsQueue');

  static Future<void> _enqueue({
    required String id,
    required String phone,
    required String text,
    required String kind,
    String? fieldId,
  }) => _queue.doc(id).set({
    'ownerId': Db.uid,
    'phone': phone,
    'text': text,
    'kind': kind,
    'status': 'pending',
    'fieldId': ?fieldId,
    'createdAt': FieldValue.serverTimestamp(),
  });

  /// Called after new station readings are stored. Queues at most one urgent SMS per field every 6 hours,
  /// and only for a fresh reading (not for an old import) and only if the farmer turned SMS alerts on.
  /// Never throws: a failed SMS must not break storing readings.
  static Future<void> onNewReadings(Field f, List<Reading> rs, Weather? weather) async {
    try {
      if (Db.demo != null || rs.isEmpty || rs.first.manual) return; // station readings only
      final newest = rs.reduce((a, b) => a.ts.isAfter(b.ts) ? a : b);
      if (DateTime.now().difference(newest.ts) > const Duration(hours: 3)) return;
      final prof = (await Db.userDoc.get()).data();
      if (prof == null || prof['smsAlerts'] != true || prof['urgentAlerts'] == false) return;
      final phone = prof['phone'] as String?;
      if (phone == null || !isE164(phone)) return;
      final lang = prof['smsLang'] == 'ar' ? 'ar' : 'en';

      final irrUrgent = analyze(f, newest, weather).irr.level == IrrLevel.urgent;
      final soilCritical = analyzeSoilHealth(newest)?.cls == SoilClass.critical;
      if (!irrUrgent && !soilCritical) return;

      final bucket = newest.ts.millisecondsSinceEpoch ~/ const Duration(hours: 6).inMilliseconds;
      await _enqueue(
        id: '${Db.uid}_${f.id}_$bucket',
        phone: phone,
        text: urgentSmsText(lang, f.name, soil: !irrUrgent),
        kind: 'urgent',
        fieldId: f.id,
      );
    } catch (_) {
      // Already queued for this period (the rules refuse a second write), or offline: nothing to do.
    }
  }

  /// A test message to the saved number. Returns false when SMS alerts are not set up.
  static Future<bool> sendTest() async {
    if (Db.demo != null) return false;
    final prof = (await Db.userDoc.get()).data();
    final phone = prof?['phone'] as String?;
    if (prof == null || prof['smsAlerts'] != true || phone == null || !isE164(phone)) return false;
    final lang = prof['smsLang'] == 'ar' ? 'ar' : 'en';
    await _enqueue(
      id: '${Db.uid}_test_${DateTime.now().millisecondsSinceEpoch ~/ 60000}', // one per minute
      phone: phone,
      text: testSmsText(lang),
      kind: 'test',
    );
    return true;
  }
}
