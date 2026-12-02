import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';

import '../models/user.dart';
import '../models/vehicle.dart';
import '../services/cloud_data_service.dart';
import 'home_screen.dart';
import 'recent_logs_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'vehicle_form_screen.dart';
import 'vehicles_screen.dart';

class MainShell extends StatefulWidget {
  final User user;
  final Future<void> Function() onLogout;

  const MainShell({
    super.key,
    required this.user,
    required this.onLogout,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final CloudDataService _cloud;

  List<Vehicle> _vehicles = const [];
  Vehicle? _active;
  int _index = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cloud = context.read<CloudDataService>();
    _loadVehicles();
  }

  Future<void> _loadVehicles({int? preferId}) async {
    try {
      final vehicles = await _cloud.getVehicles();
      if (vehicles.isEmpty) {
        if (!mounted) return;
        setState(() {
          _vehicles = vehicles;
          _active = null;
          _loading = false;
          _error = null;
        });
        return;
      }
      final active = vehicles.firstWhere(
        (vehicle) => vehicle.id == preferId,
        orElse: () => vehicles.first,
      );
      if (!mounted) return;
      setState(() {
        _vehicles = vehicles;
        _active = active;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your vehicles. $error';
        _loading = false;
      });
    }
  }

  Future<void> _switchVehicle(Vehicle vehicle) async {
    if (!mounted) return;
    setState(() => _active = vehicle);
  }

  Future<void> _addFirstVehicle() async {
    final created = await Navigator.of(context).push<Vehicle>(
      MaterialPageRoute(
        builder: (_) => VehicleFormScreen(userId: widget.user.id),
      ),
    );
    if (created != null) await _loadVehicles(preferId: created.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LoadingAnimationWidget.beat(
                color: theme.colorScheme.primary,
                size: 44,
              ),
              const SizedBox(height: 16),
              const Text('Loading your garage...'),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('BiyaheLog')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline,
                    size: 44, color: theme.colorScheme.error),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _loadVehicles,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final active = _active;
    if (active == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('BiyaheLog'),
          actions: [
            IconButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings',
            ),
            IconButton(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout),
              tooltip: 'Log out',
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.garage_outlined,
                    size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text(
                  'Add your first vehicle',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'BiyaheLog works with any vehicle — motorcycle, tricycle, car, van, truck, and more.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _addFirstVehicle,
                  icon: const Icon(Icons.add),
                  label: const Text('Add vehicle'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return MultiProvider(
      providers: [
        Provider<CloudDataService>.value(
          value: CloudDataService.instance,
        ),
      ],
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            HomeScreen(
              key: ValueKey('home-${active.id}'),
              user: widget.user,
              vehicle: active,
              vehicles: _vehicles,
              onSwitchVehicle: _switchVehicle,
              onOpenRecentLogs: () => setState(() => _index = 1),
              onOpenGarage: () => setState(() => _index = 3),
              onLogout: widget.onLogout,
            ),
            RecentLogsScreen(
              key: ValueKey('recent-logs-${active.id}'),
              vehicle: active,
            ),
            ReportsScreen(
              key: ValueKey('reports-${active.id}'),
              vehicle: active,
            ),
            VehiclesScreen(
              user: widget.user,
              vehicles: _vehicles,
              activeVehicleId: active.id,
              onSetActive: _switchVehicle,
              onVehiclesChanged: _loadVehicles,
              onVehicleCreated: (vehicle) => _loadVehicles(preferId: vehicle.id),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (index) => setState(() => _index = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Recent Logs',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Reports',
            ),
            NavigationDestination(
              icon: Icon(Icons.garage_outlined),
              selectedIcon: Icon(Icons.garage),
              label: 'Garage',
            ),
          ],
        ),
      ),
    );
  }
}