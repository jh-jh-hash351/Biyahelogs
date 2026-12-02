import 'dart:async';

import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';

import '../models/user.dart';
import '../models/user.dart' as models;
import '../services/cloud_data_service.dart';
import 'login_screen.dart';
import 'main_shell.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final CloudDataService _cloud = CloudDataService.instance;

  User? _user;
  bool _loading = true;
  String? _error;
  StreamSubscription? _authSub;

  @override
  void initState() {
    super.initState();
    _listenToAuth();
  }

  void _listenToAuth() {
    _authSub = _cloud.authStateChanges.listen((firebaseUser) {
      if (!mounted) return;
      if (firebaseUser != null) {
        final user = User(
          id: int.parse(firebaseUser.uid.hashCode.toString().substring(0, 8)),
          username: firebaseUser.email ?? 'user',
          createdAt: DateTime.now(),
        );
        setState(() {
          _user = user;
          _loading = false;
          _error = null;
        });
      } else {
        setState(() {
          _user = null;
          _loading = false;
          _error = null;
        });
      }
    }, onError: (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Auth error: $error';
        _loading = false;
      });
    });
  }

  void _retry() {
    _listenToAuth();
    setState(() {
      _loading = true;
      _error = null;
    });
  }

  Future<void> _logout() async {
    await _cloud.signOut();
    if (!mounted) return;
    setState(() => _user = null);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      final primary = Theme.of(context).colorScheme.primary;
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LoadingAnimationWidget.beat(
                color: primary,
                size: 44,
              ),
              const SizedBox(height: 16),
              const Text('Loading BiyaheLog...'),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _retry,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final user = _user;
    if (user == null) {
      return MultiProvider(
        providers: [
          Provider<CloudDataService>.value(value: _cloud),
        ],
        child: LoginScreen(
          onAuthenticated: (authenticated) {
            setState(() => _user = authenticated);
          },
        ),
      );
    }
    return MultiProvider(
      providers: [
        Provider<CloudDataService>.value(value: _cloud),
      ],
      child: MainShell(user: user, onLogout: _logout),
    );
  }
}