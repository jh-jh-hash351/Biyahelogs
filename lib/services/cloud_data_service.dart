import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/log_entry.dart';
import '../models/vehicle.dart';

class CloudDataService {
  CloudDataService._();

  static final CloudDataService instance = CloudDataService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Current user streams
  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;
  String? get currentUid => _auth.currentUser?.uid;

  // ─── Auth ────────────────────────────────────────────────────────────────────

  Future<UserCredential> signIn(String email, String password) async {
    return await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<UserCredential> register(String email, String password) async {
    return await _auth.createUserWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  // ─── Vehicles ────────────────────────────────────────────────────────────────

  /// Stream of all vehicles for current user
  Stream<List<Vehicle>> get vehiclesStream {
    final uid = currentUid;
    if (uid == null) return Stream.value([]);
    
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_vehicleFromDoc).toList());
  }

  /// Get vehicles once
  Future<List<Vehicle>> getVehicles() async {
    final uid = currentUid;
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

  Future<Vehicle> createVehicle({
    required String name,
    required String type,
    required String engine,
    String? plateNumber,
  }) async {
    final uid = currentUid;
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
    final uid = currentUid;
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

  Future<void> deleteVehicle(String vehicleId) async {
    final uid = currentUid;
    if (uid == null) throw Exception('Not signed in');

    // Delete vehicle and all its logs
    final batch = _firestore.batch();
    
    final vehicleRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .doc(vehicleId);
    batch.delete(vehicleRef);

    final logsSnapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId)
        .get();
    
    for (final doc in logsSnapshot.docs) {
      batch.delete(doc.reference);
    }

    await batch.commit();
  }

  // ─── Logs ────────────────────────────────────────────────────────────────────

  /// Stream of logs for a vehicle
  Stream<List<LogEntry>> logsStream(String vehicleId, {int limit = 100}) {
    final uid = currentUid;
    if (uid == null) return Stream.value([]);
    
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId)
        .orderBy('date', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_logFromDoc).toList());
  }

  /// Stream of all logs for current user
  Stream<List<LogEntry>> allLogsStream({int limit = 200}) {
    final uid = currentUid;
    if (uid == null) return Stream.value([]);
    
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .orderBy('date', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_logFromDoc).toList());
  }

  /// Stream of recent logs (last hour)
  Stream<List<LogEntry>> recentLogsStream(String vehicleId, {Duration? within}) {
    final uid = currentUid;
    if (uid == null) return Stream.value([]);
    
    final since = within != null 
        ? Timestamp.fromDate(DateTime.now().subtract(within))
        : Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 1)));
    
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .where('vehicleId', isEqualTo: vehicleId)
        .where('createdAt', isGreaterThanOrEqualTo: since)
        .orderBy('createdAt', descending: true)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_logFromDoc).toList());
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

  Future<LogEntry> addLog(LogEntry log) async {
    final uid = currentUid;
    if (uid == null) throw Exception('Not signed in');

    final docRef = await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .add({
      'userId': uid,
      'vehicleId': log.vehicleId,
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
    final uid = currentUid;
    if (uid == null) throw Exception('Not signed in');

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .doc(log.id.toString())
        .update({
      'vehicleId': log.vehicleId,
      'type': log.type.dbValue,
      'date': Timestamp.fromDate(log.date),
      'odometer': log.odometer,
      'cost': log.cost,
      'liters': log.liters,
      'notes': log.notes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteLog(String logId) async {
    final uid = currentUid;
    if (uid == null) throw Exception('Not signed in');

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .doc(logId)
        .delete();
  }

  // ─── Stats ──────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getStats() async {
    final uid = currentUid;
    if (uid == null) return {};

    final vehicles = await getVehicles();
    int totalLogs = 0;
    double totalCost = 0;
    int lastHourLogs = 0;
    final now = DateTime.now();

    final vehicleStats = <Map<String, dynamic>>[];

    for (final vehicle in vehicles) {
      final logsSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('logs')
          .where('vehicleId', isEqualTo: vehicle.id)
          .get();

      final logs = logsSnapshot.docs.map(_logFromDoc).toList();
      final vCost = logs.fold<double>(0, (total, l) => total + l.cost);
      final vLastHour = logs.where((l) => l.createdAt.isAfter(now.subtract(const Duration(hours: 1)))).length;

      totalLogs += logs.length;
      totalCost += vCost;
      lastHourLogs += vLastHour;

      vehicleStats.add({
        'vehicleId': vehicle.id,
        'vehicleName': vehicle.name,
        'vehicleType': vehicle.type,
        'totalLogs': logs.length,
        'totalCost': vCost,
        'lastHourLogs': vLastHour,
        'lastLogDate': logs.isNotEmpty ? logs.first.date.toIso8601String() : null,
      });
    }

    return {
      'totalVehicles': vehicles.length,
      'totalLogs': totalLogs,
      'totalCost': totalCost,
      'lastHourLogs': lastHourLogs,
      'vehicles': vehicleStats,
    };
  }

  // ─── Admin: All Users ────────────────────────────────────────────────────────

  /// Get all users (admin only)
  Stream<List<Map<String, dynamic>>> getAllUsersStream() {
    return _firestore
        .collection('users')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
          final data = doc.data();
          return {
            'uid': doc.id,
            'email': data['email'] ?? '',
            'displayName': data['displayName'] ?? '',
            'createdAt': _parseTimestamp(data['createdAt']),
            'vehicleCount': data['vehicleCount'] ?? 0,
            'logCount': data['logCount'] ?? 0,
          };
        }).toList());
  }

  /// Get all logs across all users (admin only)
  Stream<List<LogEntry>> getAllLogsStream({int limit = 500}) {
    return _firestore
        .collectionGroup('logs')
        .orderBy('date', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
          final data = doc.data();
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
        }).toList());
  }

  /// Get admin stats across all users
  Future<Map<String, dynamic>> getAdminStats() async {
    final usersSnapshot = await _firestore.collection('users').get();
    final logsSnapshot = await _firestore.collectionGroup('logs').limit(500).get();

    int totalUsers = usersSnapshot.docs.length;
    int totalVehicles = 0;
    int totalLogs = logsSnapshot.docs.length;
    double totalCost = 0;
    int lastHourLogs = 0;
    final now = DateTime.now();

    final userStats = <Map<String, dynamic>>[];

    for (final userDoc in usersSnapshot.docs) {
      final userData = userDoc.data();
      final uid = userDoc.id;
      
      final vehiclesSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('vehicles')
          .get();
      
      totalVehicles += vehiclesSnapshot.docs.length;

      final userLogs = logsSnapshot.docs
          .where((doc) => (doc.data()['userId'] as String?) == uid)
          .map(_logFromDoc)
          .toList();
      
      final userCost = userLogs.fold<double>(0, (total, l) => total + l.cost);
      final userLastHour = userLogs.where((l) => l.createdAt.isAfter(now.subtract(const Duration(hours: 1)))).length;
      
      totalCost += userCost;
      lastHourLogs += userLastHour;

      userStats.add({
        'uid': uid,
        'email': userData['email'] ?? '',
        'vehicleCount': vehiclesSnapshot.docs.length,
        'logCount': userLogs.length,
        'totalCost': userCost,
        'lastHourLogs': userLastHour,
      });
    }

    return {
      'totalUsers': totalUsers,
      'totalVehicles': totalVehicles,
      'totalLogs': totalLogs,
      'totalCost': totalCost,
      'lastHourLogs': lastHourLogs,
      'users': userStats,
    };
  }

  int _toId(String id) => id.hashCode;

  DateTime _parseTimestamp(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.parse(value);
    return DateTime.now();
  }

  void dispose() {}
}