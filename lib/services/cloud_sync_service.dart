import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'database_service.dart';
import '../models/log_entry.dart';
import '../models/vehicle.dart';

class CloudSyncService {
  CloudSyncService._();

  static final CloudSyncService instance = CloudSyncService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot>? _vehiclesSub;
  StreamSubscription<QuerySnapshot>? _logsSub;

  bool _syncEnabled = false;
  bool _isSyncing = false;

  final _db = DatabaseService.instance;

  Future<void> init() async {
    _authSub = _auth.authStateChanges().listen(_onAuthChanged);
  }

  void _onAuthChanged(User? user) {
    if (user != null) {
      _startSync(user.uid);
    } else {
      _stopSync();
    }
  }

  Future<void> _startSync(String uid) async {
    if (_syncEnabled) return;
    _syncEnabled = true;

    // Initial push local to cloud
    await _pushLocalToCloud(uid);

    // Listen for cloud changes
    _vehiclesSub = _firestore
        .collection('users')
        .doc(uid)
        .collection('vehicles')
        .snapshots()
        .listen((snapshot) => _onVehiclesChanged(uid, snapshot));

    _logsSub = _firestore
        .collection('users')
        .doc(uid)
        .collection('logs')
        .orderBy('date', descending: true)
        .snapshots()
        .listen((snapshot) => _onLogsChanged(uid, snapshot));
  }

  void _stopSync() {
    _syncEnabled = false;
    _vehiclesSub?.cancel();
    _logsSub?.cancel();
    _vehiclesSub = null;
    _logsSub = null;
  }

  Future<void> _pushLocalToCloud(String uid) async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final vehicles = await _db.getVehiclesForUser(uid);
      final batch = _firestore.batch();

      for (final vehicle in vehicles) {
        final ref = _firestore.collection('users').doc(uid).collection('vehicles').doc(vehicle.id.toString());
        batch.set(ref, {
          'name': vehicle.name,
          'type': vehicle.type,
          'engine': vehicle.engine,
          'plateNumber': vehicle.plateNumber,
          'createdAt': vehicle.createdAt.toIso8601String(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      final allLogs = <LogEntry>[];
      for (final vehicle in vehicles) {
        allLogs.addAll(await _db.getLogsForVehicle(vehicle.id));
      }

      for (final log in allLogs) {
        final ref = _firestore.collection('users').doc(uid).collection('logs').doc(log.id.toString());
        batch.set(ref, {
          'vehicleId': log.vehicleId,
          'type': log.type.dbValue,
          'date': log.date.toIso8601String(),
          'odometer': log.odometer,
          'cost': log.cost,
          'liters': log.liters,
          'notes': log.notes,
          'createdAt': log.createdAt.toIso8601String(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      await batch.commit();
    } catch (e) {
      print('Cloud sync push error: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _onVehiclesChanged(String uid, QuerySnapshot snapshot) async {
    if (!_syncEnabled || _isSyncing) return;
    _isSyncing = true;

    try {
      final cloudVehicles = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Vehicle(
          id: int.parse(doc.id),
          userId: int.tryParse(uid) ?? 0,
          name: data['name'] ?? '',
          type: data['type'] ?? '',
          engine: data['engine'] ?? '',
          plateNumber: data['plateNumber'],
          createdAt: DateTime.parse(data['createdAt'] ?? DateTime.now().toIso8601String()),
        );
      }).toList();

      final localVehicles = await _db.getVehicles(int.tryParse(uid) ?? 0);

      // Merge: cloud wins for conflicts
      for (final cloud in cloudVehicles) {
        final local = localVehicles.firstWhere((v) => v.id == cloud.id, orElse: () => Vehicle(
          id: -1, userId: int.tryParse(uid) ?? 0, name: '', type: '', engine: '', createdAt: DateTime.now()));
        
        if (local.id == -1) {
          await _db.createVehicle(
            userId: int.tryParse(uid) ?? 0,
            name: cloud.name,
            type: cloud.type,
            engine: cloud.engine,
            plateNumber: cloud.plateNumber,
          );
        } else if (local.updatedAt?.isBefore(cloud.updatedAt ?? DateTime.now()) ?? false) {
          await _db.updateVehicle(cloud);
        }
      }
    } catch (e) {
      print('Vehicle sync error: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _onLogsChanged(String uid, QuerySnapshot snapshot) async {
    if (!_syncEnabled || _isSyncing) return;
    _isSyncing = true;

    try {
      final cloudLogs = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return LogEntry(
          id: int.parse(doc.id),
          userId: int.tryParse(uid) ?? 0,
          vehicleId: data['vehicleId'] ?? 0,
          type: LogType.fromDb(data['type'] ?? 'other'),
          date: DateTime.parse(data['date'] ?? DateTime.now().toIso8601String()),
          odometer: (data['odometer'] as num?)?.toDouble(),
          cost: (data['cost'] as num?)?.toDouble() ?? 0,
          liters: (data['liters'] as num?)?.toDouble(),
          notes: data['notes'],
          createdAt: DateTime.parse(data['createdAt'] ?? DateTime.now().toIso8601String()),
        );
      }).toList();

      // Get all local logs across vehicles
      final localVehicles = await _db.getVehicles(int.tryParse(uid) ?? 0);
      final localLogs = <LogEntry>[];
      for (final v in localVehicles) {
        localLogs.addAll(await _db.getLogsForVehicle(v.id));
      }

      final localMap = {for (var l in localLogs) l.id: l};

      for (final cloud in cloudLogs) {
        if (!localMap.containsKey(cloud.id)) {
          await _db.addLog(cloud);
        }
      }
    } catch (e) {
      print('Log sync error: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> signIn(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> register(String email, String password) async {
    await _auth.createUserWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  User? get currentUser => _auth.currentUser;
  bool get isSignedIn => _auth.currentUser != null;

  void dispose() {
    _authSub?.cancel();
    _stopSync();
  }
}