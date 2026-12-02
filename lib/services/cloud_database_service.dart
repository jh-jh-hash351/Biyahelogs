import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide User;

import '../models/log_entry.dart';
import '../models/user.dart';
import '../models/vehicle.dart';

/// CloudDatabaseService - mimics DatabaseService interface but uses Firestore
/// This allows all existing screens to work without modification
class CloudDatabaseService {
  CloudDatabaseService._();

  static final CloudDatabaseService instance = CloudDatabaseService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String? _currentUserId;
  String? get currentUserId => _currentUserId ?? _auth.currentUser?.uid;

  // Initialize with current user - non-blocking
  Future<void> init({String? userId}) async {
    _currentUserId = userId ?? _auth.currentUser?.uid;
    // Don't throw if no user - just wait for sign in
  }

  Future<void> setUserId(String userId) async {
    _currentUserId = userId;
  }

  // ─── Users ──────────────────────────────────────────────────────────────────

  Future<User?> getUser(int id) async {
    // For cloud, we don't use numeric IDs
    final uid = currentUserId;
    if (uid == null) return null;
    final user = _auth.currentUser;
    if (user == null) return null;
    return User(
      id: id,
      username: user.email ?? 'user',
      createdAt: DateTime.now(),
    );
  }

  Future<User?> getSessionUser() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    return User(
      id: int.parse(user.uid.hashCode.toString().substring(0, 8)),
      username: user.email ?? 'user',
      createdAt: DateTime.now(),
    );
  }

  Future<void> startSession(int userId) async {
    // No-op for cloud
  }

  Future<void> endSession() async {
    await _auth.signOut();
    _currentUserId = null;
  }

  // ─── Vehicles ────────────────────────────────────────────────────────────────

  Future<List<Vehicle>> getVehicles(int userId) async {
    final uid = currentUserId;
    if (uid == null) return [];

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map(_vehicleFromDoc).toList();
  }

  Vehicle _vehicleFromDoc(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Vehicle(
      id: _toId(doc.id),
      userId: _toId(data['userId'] as String? ?? ''),
      name: data['name'] as String? ?? '',
      type: data['type'] as String? ?? '',
      engine: data['engine'] as String? ?? '',
      plateNumber: data['plateNumber'] as String?,
      createdAt: _parseTimestamp(data['createdAt']),
      updatedAt: _parseTimestamp(data['updatedAt']),
    );
  }

  Future<Vehicle?> getVehicle(int id) async {
    final uid = currentUserId;
    if (uid == null) return null;
    
    final doc = await _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .doc(id.toString())
        .get();
    
    if (!doc.exists) return null;
    return _vehicleFromDoc(doc as QueryDocumentSnapshot);
  }

  Future<Vehicle> createVehicle({
    required int userId,
    required String name,
    required String type,
    required String engine,
    String? plateNumber,
  }) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('Not signed in');

    final now = DateTime.now();
    final docRef = await _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .add({
      'userId': uid,
      'name': name,
      'type': type,
      'engine': engine,
      'plateNumber': plateNumber,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return Vehicle(
      id: _toId(docRef.id),
      userId: _toId(uid),
      name: name,
      type: type,
      engine: engine,
      plateNumber: plateNumber,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateVehicle(Vehicle vehicle) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('Not signed in');

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .doc(vehicle.id.toString())
        .update({
      'name': vehicle.name,
      'type': vehicle.type,
      'engine': vehicle.engine,
      'plateNumber': vehicle.plateNumber,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteVehicle(int vehicleId) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('Not signed in');

    final batch = _firestore.batch();
    
    final vehicleRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .doc(vehicleId.toString());
    batch.delete(vehicleRef);

    final logsSnapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId.toString())
        .get();
    
    for (final doc in logsSnapshot.docs) {
      batch.delete(doc.reference);
    }

    await batch.commit();
  }

  Future<int?> getActiveVehicleId(int userId) async {
    // For cloud, we don't persist active vehicle locally
    // This could be stored in Firestore if needed
    return null;
  }

  Future<void> setActiveVehicleId(int userId, int vehicleId) async {
    // No-op for cloud
  }

  // ─── Logs ────────────────────────────────────────────────────────────────────

  Future<List<LogEntry>> getLogsForVehicle(int vehicleId) async {
    final uid = currentUserId;
    if (uid == null) return [];

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId.toString())
        .orderBy('date', descending: true)
        .get();

    return snapshot.docs.map(_logFromDoc).toList();
  }

  Future<List<LogEntry>> getLogsForVehiclePaged(
    int vehicleId, {
    required int offset,
    required int pageSize,
  }) async {
    final uid = currentUserId;
    if (uid == null) return [];

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId.toString())
        .orderBy('date', descending: true)
        .limit(pageSize)
        .get();

    return snapshot.docs.map(_logFromDoc).toList();
  }

  Future<int> getLogCount(int vehicleId) async {
    final uid = currentUserId;
    if (uid == null) return 0;

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId.toString())
        .count()
        .get();

    return snapshot.count ?? 0;
  }

  Future<int> getLogCountSince(int vehicleId, DateTime since) async {
    final uid = currentUserId;
    if (uid == null) return 0;

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId.toString())
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .count()
        .get();

    return snapshot.count ?? 0;
  }

  Future<List<LogEntry>> getLogsForVehicleSince(
    int vehicleId, {
    required DateTime since,
    required int offset,
    required int pageSize,
  }) async {
    final uid = currentUserId;
    if (uid == null) return [];

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId.toString())
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('createdAt', descending: true)
        .orderBy('date', descending: true)
        .limit(pageSize)
        .get();

    return snapshot.docs.map(_logFromDoc).toList();
  }

  LogEntry _logFromDoc(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return LogEntry(
      id: _toId(doc.id),
      userId: _toId(data['userId'] as String? ?? ''),
      vehicleId: _toId(data['vehicleId'] as String? ?? ''),
      type: LogType.fromDb(data['type'] as String? ?? 'other'),
      date: _parseTimestamp(data['date']),
      odometer: (data['odometer'] as num?)?.toDouble(),
      cost: (data['cost'] as num?)?.toDouble() ?? 0,
      liters: (data['liters'] as num?)?.toDouble(),
      notes: data['notes'] as String?,
      createdAt: _parseTimestamp(data['createdAt']),
    );
  }

  Future<LogEntry?> getLog(int id) async {
    final uid = currentUserId;
    if (uid == null) return null;

    final doc = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .doc(id.toString())
        .get();

    if (!doc.exists) return null;
    return _logFromDoc(doc as QueryDocumentSnapshot);
  }

  Future<LogEntry> addLog(LogEntry log) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('Not signed in');

    final docRef = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .add({
      'userId': uid,
      'vehicleId': log.vehicleId.toString(),
      'type': log.type.dbValue,
      'date': Timestamp.fromDate(log.date),
      'odometer': log.odometer,
      'cost': log.cost,
      'liters': log.liters,
      'notes': log.notes,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return LogEntry(
      id: _toId(docRef.id),
      userId: _toId(uid),
      vehicleId: log.vehicleId,
      type: log.type,
      date: log.date,
      odometer: log.odometer,
      cost: log.cost,
      liters: log.liters,
      notes: log.notes,
      createdAt: log.createdAt,
    );
  }

  Future<void> updateLog(LogEntry log) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('Not signed in');

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .doc(log.id.toString())
        .update({
      'vehicleId': log.vehicleId.toString(),
      'type': log.type.dbValue,
      'date': Timestamp.fromDate(log.date),
      'odometer': log.odometer,
      'cost': log.cost,
      'liters': log.liters,
      'notes': log.notes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteLog(int id) async {
    final uid = currentUserId;
    if (uid == null) throw Exception('Not signed in');

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .doc(id.toString())
        .delete();
  }

  int _toId(String id) => id.hashCode;

  DateTime _parseTimestamp(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.parse(value);
    return DateTime.now();
  }

  // ─── Settings ────────────────────────────────────────────────────────────────

  Future<String?> _getSetting(String key) async {
    // Could store in Firestore if needed
    return null;
  }

  Future<void> _setSetting(String key, String value) async {
    // No-op
  }

  Future<void> _deleteSetting(String key) async {
    // No-op
  }

  Future<void> close() async {
    // No-op
  }
}