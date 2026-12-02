import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'database_service.dart';
import 'monitoring_service.dart';

class NetworkService {
  NetworkService._();

  static final NetworkService instance = NetworkService._();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _wasOffline = true;
  bool _isMonitoring = false;

  Stream<ConnectivityStatus> get statusStream => _controller.stream;
  final _controller = StreamController<ConnectivityStatus>.broadcast();

  ConnectivityStatus _currentStatus = ConnectivityStatus.offline;
  ConnectivityStatus get currentStatus => _currentStatus;

  Future<void> init() async {
    if (_isMonitoring) return;
    _isMonitoring = true;

    final results = await _connectivity.checkConnectivity();
    _updateStatus(results);

    _subscription = _connectivity.onConnectivityChanged.listen(_updateStatus);
  }

  void _updateStatus(List<ConnectivityResult> results) {
    final hasWifi = results.any((r) => r == ConnectivityResult.wifi);
    final hasMobile = results.any((r) => r == ConnectivityResult.mobile);
    final hasEthernet = results.any((r) => r == ConnectivityResult.ethernet);

    final newStatus = (hasWifi || hasMobile || hasEthernet)
        ? ConnectivityStatus.online
        : ConnectivityStatus.offline;

    if (newStatus != _currentStatus) {
      _currentStatus = newStatus;
      _controller.add(newStatus);

      if (newStatus == ConnectivityStatus.online && _wasOffline) {
        _onBackOnline();
      }
      _wasOffline = newStatus == ConnectivityStatus.offline;
    }
  }

  Future<void> _onBackOnline() async {
    try {
      // Restart monitoring server if it was enabled
      final monitoring = MonitoringService.instance;
      if (monitoring.isRunning) {
        await monitoring.stop();
        await monitoring.start();
      }
    } catch (e) {
      debugPrint('Failed to restart monitoring on reconnect: $e');
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    await _controller.close();
    _isMonitoring = false;
  }

  bool get isOnline => _currentStatus == ConnectivityStatus.online;
  bool get isWifiConnected => _currentStatus == ConnectivityStatus.online;
}

enum ConnectivityStatus { offline, online }