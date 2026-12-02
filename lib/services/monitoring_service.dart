import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'database_service.dart';

class MonitoringService {
  MonitoringService._();

  static final MonitoringService instance = MonitoringService._();

  HttpServer? _server;
  final int _port = 8080;
  bool _isRunning = false;
  final _db = DatabaseService.instance;
  Timer? _heartbeatTimer;

  Future<void> start() async {
    if (_isRunning) return;

    final router = Router();

    router.get('/health', _healthCheck);
    router.get('/api/vehicles', _getVehicles);
    router.get('/api/vehicles/<vehicleId>/logs', _getVehicleLogs);
    router.get('/api/vehicles/<vehicleId>/logs/recent', _getRecentLogs);
    router.get('/api/vehicles/<vehicleId>/stats', _getVehicleStats);
    router.get('/api/admin/all-logs', _getAllLogs);
    router.get('/api/admin/stats', _getAllStats);

    final handler = Pipeline()
        .addMiddleware(_corsHeaders())
        .addHandler(router.call);

    try {
      _server = await shelf_io.serve(handler, '0.0.0.0', _port);
      _isRunning = true;
      _startHeartbeat();
    } catch (e) {
      // Failed to start monitoring server
    }
  }

  Future<void> stop() async {
    _heartbeatTimer?.cancel();
    await _server?.close(force: true);
    _server = null;
    _isRunning = false;
  }

  bool get isRunning => _isRunning;
  int get port => _port;

  Middleware _corsHeaders() {
    return (Handler innerHandler) {
      return (Request request) async {
        final response = await innerHandler(request);
        return response.change(headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'GET, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type',
        });
      };
    };
  }

  Future<Response> _healthCheck(Request request) async {
    return Response.ok(jsonEncode({
      'status': 'ok',
      'timestamp': DateTime.now().toIso8601String(),
      'service': 'BiyaheLog Monitoring',
    }), headers: {'Content-Type': 'application/json'});
  }

  Future<Response> _getVehicles(Request request) async {
    try {
      final userId = _getUserId(request);
      if (userId == null) return Response.unauthorized('No active session');

      final vehicles = await _db.getVehicles(userId);
      return Response.ok(jsonEncode(vehicles.map((v) => v.toMap()).toList()),
          headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return Response.internalServerError(body: 'Error: $e');
    }
  }

  Future<Response> _getVehicleLogs(Request request) async {
    try {
      final userId = _getUserId(request);
      if (userId == null) return Response.unauthorized('No active session');

      final vehicleId = int.tryParse(request.params['vehicleId'] ?? '');
      if (vehicleId == null) return Response.badRequest(body: 'Invalid vehicle ID');

      final vehicle = await _db.getVehicle(vehicleId);
      if (vehicle == null || vehicle.userId != userId) {
        return Response.forbidden('Vehicle not found');
      }

      final page = int.tryParse(request.url.queryParameters['page'] ?? '0') ?? 0;
      final pageSize = int.tryParse(request.url.queryParameters['pageSize'] ?? '50') ?? 50;
      final offset = page * pageSize;

      final logs = await _db.getLogsForVehiclePaged(
        vehicleId,
        offset: offset,
        pageSize: pageSize,
      );

      return Response.ok(jsonEncode(logs.map((l) => l.toMap()).toList()),
          headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return Response.internalServerError(body: 'Error: $e');
    }
  }

  Future<Response> _getRecentLogs(Request request) async {
    try {
      final userId = _getUserId(request);
      if (userId == null) return Response.unauthorized('No active session');

      final vehicleId = int.tryParse(request.params['vehicleId'] ?? '');
      if (vehicleId == null) return Response.badRequest(body: 'Invalid vehicle ID');

      final vehicle = await _db.getVehicle(vehicleId);
      if (vehicle == null || vehicle.userId != userId) {
        return Response.forbidden('Vehicle not found');
      }

      final hours = int.tryParse(request.url.queryParameters['hours'] ?? '1') ?? 1;
      final since = DateTime.now().subtract(Duration(hours: hours));

      final logs = await _db.getLogsForVehicleSince(
        vehicleId,
        since: since,
        offset: 0,
        pageSize: 100,
      );

      return Response.ok(jsonEncode(logs.map((l) => l.toMap()).toList()),
          headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return Response.internalServerError(body: 'Error: $e');
    }
  }

  Future<Response> _getVehicleStats(Request request) async {
    try {
      final userId = _getUserId(request);
      if (userId == null) return Response.unauthorized('No active session');

      final vehicleId = int.tryParse(request.params['vehicleId'] ?? '');
      if (vehicleId == null) return Response.badRequest(body: 'Invalid vehicle ID');

      final vehicle = await _db.getVehicle(vehicleId);
      if (vehicle == null || vehicle.userId != userId) {
        return Response.forbidden('Vehicle not found');
      }

      final logs = await _db.getLogsForVehicle(vehicleId);
      final now = DateTime.now();
      final lastHour = logs.where((l) => l.createdAt.isAfter(now.subtract(const Duration(hours: 1)))).length;
      final last24Hours = logs.where((l) => l.createdAt.isAfter(now.subtract(const Duration(hours: 24)))).length;
      final totalCost = logs.fold<double>(0, (sum, l) => sum + l.cost);

      return Response.ok(jsonEncode({
        'vehicleId': vehicleId,
        'vehicleName': vehicle.name,
        'totalLogs': logs.length,
        'lastHourLogs': lastHour,
        'last24HoursLogs': last24Hours,
        'totalCost': totalCost,
        'lastLogDate': logs.isNotEmpty ? logs.first.date.toIso8601String() : null,
      }), headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return Response.internalServerError(body: 'Error: $e');
    }
  }

  Future<Response> _getAllLogs(Request request) async {
    try {
      final userId = _getUserId(request);
      if (userId == null) return Response.unauthorized('No active session');

      final vehicles = await _db.getVehicles(userId);
      final allLogs = <Map<String, dynamic>>[];

      for (final vehicle in vehicles) {
        final logs = await _db.getLogsForVehicle(vehicle.id);
        for (final log in logs) {
          final map = log.toMap();
          map['vehicleName'] = vehicle.name;
          map['vehicleType'] = vehicle.type;
          allLogs.add(map);
        }
      }

      allLogs.sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));

      return Response.ok(jsonEncode(allLogs), headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return Response.internalServerError(body: 'Error: $e');
    }
  }

  Future<Response> _getAllStats(Request request) async {
    try {
      final userId = _getUserId(request);
      if (userId == null) return Response.unauthorized('No active session');

      final vehicles = await _db.getVehicles(userId);
      int totalLogs = 0;
      double totalCost = 0;
      int lastHourLogs = 0;
      final now = DateTime.now();

      final vehicleStats = <Map<String, dynamic>>[];

      for (final vehicle in vehicles) {
        final logs = await _db.getLogsForVehicle(vehicle.id);
        final vCost = logs.fold<double>(0, (sum, l) => sum + l.cost);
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

      return Response.ok(jsonEncode({
        'userId': userId,
        'totalVehicles': vehicles.length,
        'totalLogs': totalLogs,
        'totalCost': totalCost,
        'lastHourLogs': lastHourLogs,
        'vehicles': vehicleStats,
        'timestamp': now.toIso8601String(),
      }), headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return Response.internalServerError(body: 'Error: $e');
    }
  }

  int? _getUserId(Request request) {
    final authHeader = request.headers['authorization'];
    if (authHeader != null && authHeader.startsWith('Bearer ')) {
      final token = authHeader.substring(7);
      return int.tryParse(token);
    }
    return null;
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_server != null) {
        // Heartbeat - server running
      }
    });
  }
}