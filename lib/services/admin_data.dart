import 'package:cloud_firestore/cloud_firestore.dart' hide Field;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';

import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../models/models.dart';
import 'db.dart';

/// One field of a farmer, with its station and newest reading (for the admin).
class AdminFarm {
  const AdminFarm({required this.field, this.latest});
  final Field field;
  final Reading? latest;

  /// 2 act now, 1 needs attention, 0 fine (from the live models on the newest reading).
  int get severity {
    final r = latest;
    if (r == null) return 0;
    final irr = analyzeIrrigation(field, r, null).level;
    final soil = analyzeSoilHealth(r)?.cls;
    if (irr == IrrLevel.urgent || soil == SoilClass.critical || r.ec >= 4) return 2;
    if (irr == IrrLevel.medium || soil == SoilClass.stressed || soil == SoilClass.nutrientDeficient || r.ec >= 2) {
      return 1;
    }
    return 0;
  }

  Field withoutDevice() => Field(
    id: field.id,
    name: field.name,
    lat: field.lat,
    lng: field.lng,
    area: field.area,
    crop: field.crop,
    soil: field.soil,
    seasonStart: field.seasonStart,
    seasonDays: field.seasonDays,
  );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.name,
    required this.email,
    this.joined,
    this.phone,
    this.disabled = false,
    this.admin = false,
    this.farms = const [],
  });
  final String id, name, email;
  final DateTime? joined;
  final String? phone;
  final bool disabled, admin;
  final List<AdminFarm> farms;

  int get severity => farms.fold(0, (m, f) => f.severity > m ? f.severity : m);
  double get area => farms.fold(0.0, (s, f) => s + f.field.area);
  int get stations => farms.where((f) => f.field.deviceId != null).length;

  AdminUser copy({bool? disabled, bool? admin, List<AdminFarm>? farms}) => AdminUser(
    id: id,
    name: name,
    email: email,
    joined: joined,
    phone: phone,
    disabled: disabled ?? this.disabled,
    admin: admin ?? this.admin,
    farms: farms ?? this.farms,
  );
}

/// A registered station (device ID → ThingSpeak channel) and who it is paired with.
class StationRow {
  const StationRow({required this.id, this.channel, this.ownerId, this.fieldId, this.lastSeen});
  final String id;
  final String? channel, ownerId, fieldId;
  final DateTime? lastSeen;
  bool get paired => ownerId != null;
  bool get online => lastSeen != null && DateTime.now().difference(lastSeen!) < freshWindow;
}

class AdminSnapshot {
  const AdminSnapshot({required this.users, required this.stations, required this.at});
  final List<AdminUser> users;
  final List<StationRow> stations;
  final DateTime at;

  List<AdminUser> get farmers => users.where((u) => !u.admin).toList();
  Iterable<AdminFarm> get farms => users.expand((u) => u.farms);
}

/// Where the admin pages read and change data: Firestore, or the in-memory demo.
abstract class AdminSource {
  bool get isDemo;
  Future<AdminSnapshot> load();
  Future<void> setDisabled(AdminUser u, bool v);
  Future<void> setAdmin(AdminUser u, bool v);
  Future<void> resetPassword(AdminUser u);
  Future<void> unpair(StationRow s);
  Future<void> addStation(String id, String? channel);

  /// Makes a new admin account (email + password), without signing the current admin out.
  Future<void> createAdmin(String name, String email, String password);

  static AdminSource get current => Db.demo?.admin ?? FireAdmin();
}

/// The real data. Needs the admin rules in firestore.rules (an admin is listed in `admins`).
class FireAdmin implements AdminSource {
  final _fs = FirebaseFirestore.instance;

  @override
  bool get isDemo => false;

  @override
  Future<AdminSnapshot> load() async {
    final results = await Future.wait([
      _fs.collection('users').get(),
      _fs.collectionGroup('fields').get(),
      _fs.collection('devices').get(),
      _fs.collection('stations').get(),
      _fs.collection('admins').get(),
    ]);
    final users = results[0], fieldDocs = results[1], devices = results[2], stations = results[3];
    final admins = {for (final d in results[4].docs) d.id.toLowerCase()};

    // Fields only (what and where it is, and its station). Readings stay private to the farmer.
    final farms = [for (final d in fieldDocs.docs) (d.reference.parent.parent!.id, AdminFarm(field: Field.fromDoc(d)))];
    final byUser = <String, List<AdminFarm>>{};
    for (final (uid, farm) in farms) {
      byUser.putIfAbsent(uid, () => []).add(farm);
    }
    final deviceById = {for (final d in devices.docs) d.id: d.data()};
    DateTime? ts(Object? v) => v is Timestamp ? v.toDate() : null;

    return AdminSnapshot(
      users: [
        for (final u in users.docs)
          AdminUser(
            id: u.id,
            name: u.data()['name'] as String? ?? '',
            email: u.data()['email'] as String? ?? '',
            joined: ts(u.data()['createdAt']),
            phone: u.data()['phone'] as String?,
            disabled: u.data()['disabled'] == true,
            admin: admins.contains((u.data()['email'] as String? ?? '').toLowerCase()),
            farms: byUser[u.id] ?? const [],
          ),
      ]..sort((a, b) => (b.joined ?? DateTime(2000)).compareTo(a.joined ?? DateTime(2000))),
      stations: [
        for (final s in stations.docs)
          StationRow(
            id: s.id,
            channel: s.data()['channelId']?.toString(),
            ownerId: deviceById[s.id]?['ownerId'] as String?,
            fieldId: deviceById[s.id]?['fieldId'] as String?,
            lastSeen: ts(deviceById[s.id]?['lastSeen']),
          ),
      ]..sort((a, b) => a.id.compareTo(b.id)),
      at: DateTime.now(),
    );
  }

  @override
  Future<void> setDisabled(AdminUser u, bool v) => _fs.collection('users').doc(u.id).update({'disabled': v});

  @override
  Future<void> setAdmin(AdminUser u, bool v) {
    final doc = _fs.collection('admins').doc(u.email.toLowerCase());
    return v ? doc.set({'addedAt': FieldValue.serverTimestamp()}) : doc.delete();
  }

  @override
  Future<void> resetPassword(AdminUser u) => FirebaseAuth.instance.sendPasswordResetEmail(email: u.email);

  @override
  Future<void> unpair(StationRow s) async {
    final b = _fs.batch();
    if (s.ownerId != null && s.fieldId != null) {
      b.update(_fs.collection('users').doc(s.ownerId).collection('fields').doc(s.fieldId), {'deviceId': null});
    }
    b.delete(_fs.collection('devices').doc(s.id));
    await b.commit();
  }

  @override
  Future<void> addStation(String id, String? channel) async {
    final doc = _fs.collection('stations').doc(id);
    if ((await doc.get()).exists) throw StateError('exists');
    await doc.set({'channelId': channel});
  }

  @override
  Future<void> createAdmin(String name, String email, String password) async {
    final mail = email.trim().toLowerCase();
    // A second Firebase app makes the account, so this admin stays signed in on the main one.
    final app = await Firebase.initializeApp(
      name: 'admin-maker-${DateTime.now().millisecondsSinceEpoch}',
      options: DefaultFirebaseOptions.currentPlatform,
    );
    try {
      final auth = FirebaseAuth.instanceFor(app: app);
      final cred = await auth.createUserWithEmailAndPassword(email: mail, password: password);
      await cred.user?.updateDisplayName(name.trim());
      // The new account writes its own profile (the rules let only the owner create it).
      await FirebaseFirestore.instanceFor(app: app).collection('users').doc(cred.user!.uid).set({
        'name': name.trim(),
        'email': mail,
        'urgentAlerts': true,
        'dailyRecs': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await auth.signOut();
      // This admin lists it as an admin.
      await _fs.collection('admins').doc(mail).set({'addedAt': FieldValue.serverTimestamp()});
    } finally {
      await app.delete();
    }
  }
}
