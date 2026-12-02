import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';

import '../models/user.dart';
import '../models/vehicle.dart';
import '../services/database_service.dart';

class RegisterScreen extends StatefulWidget {
  final ValueChanged<User> onRegistered;
  final Future<User?> Function(String email, String password, String vehicleName, String vehicleType, String engineType, String? plateNumber) onCloudRegister;

  const RegisterScreen({
    super.key,
    required this.onRegistered,
    required this.onCloudRegister,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _vehicleNameController = TextEditingController();
  final _plateController = TextEditingController();
  final _securityAnswerController = TextEditingController();
  final _db = DatabaseService.instance;

  String _vehicleType = vehicleTypes.first;
  String _engineType = engineTypes.first;
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;
  String? _selectedQuestion;
  bool _useCloud = false;

  static const List<String> _securityQuestions = [
    'What is the name of your first pet?',
    'What is your mother\'s maiden name?',
    'What was the name of your elementary school?',
    'What is the name of the town where you were born?',
    'What was the make of your first vehicle?',
    'What is your favorite food?',
    'What was your childhood nickname?',
  ];

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _vehicleNameController.dispose();
    _plateController.dispose();
    _securityAnswerController.dispose();
    super.dispose();
  }

  Future<void> _submitLocal() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await _db.register(
        username: _emailController.text.trim(),
        password: _passwordController.text,
        vehicleName: _vehicleNameController.text.trim(),
        vehicleType: _vehicleType,
        engineType: _engineType,
        plateNumber: _plateController.text.trim().isEmpty
            ? null
            : _plateController.text.trim().toUpperCase(),
        securityQuestion: _selectedQuestion,
        securityAnswer: _securityAnswerController.text.trim().isEmpty
            ? null
            : _securityAnswerController.text.trim(),
      );
      await _db.startSession(user.id);
      if (!mounted) return;
      widget.onRegistered(user);
    } on UsernameTakenException {
      if (!mounted) return;
      setState(() {
        _error = 'That username is already taken. Try another one.';
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not create the account. $error';
        _loading = false;
      });
    }
  }

  Future<void> _submitCloud() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await widget.onCloudRegister(
        _emailController.text.trim(),
        _passwordController.text,
        _vehicleNameController.text.trim(),
        _vehicleType,
        _engineType,
        _plateController.text.trim().isEmpty ? null : _plateController.text.trim().toUpperCase(),
      );
      if (!mounted) return;
      if (user == null) {
        setState(() {
          _error = 'Could not create cloud account.';
          _loading = false;
        });
        return;
      }
      widget.onRegistered(user);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not create cloud account. $error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_useCloud ? 'Create Cloud Account' : 'Create Local Account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Auth mode toggle
                    Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _useCloud = false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: !_useCloud ? colorScheme.primary : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    'LOCAL',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: !_useCloud ? colorScheme.onPrimary : colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _useCloud = true),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: _useCloud ? colorScheme.primary : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.cloud, size: 16, color: _useCloud ? colorScheme.onPrimary : colorScheme.onSurfaceVariant),
                                      const SizedBox(width: 4),
                                      Text(
                                        'CLOUD SYNC',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: _useCloud ? colorScheme.onPrimary : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    _SectionCard(
                      icon: _useCloud ? Icons.cloud_outlined : Icons.person_outline,
                      title: _useCloud ? 'Your cloud account' : 'Your local account',
                      subtitle: _useCloud
                          ? 'Sync data across devices via Firebase'
                          : 'Everything is stored on this device. No internet needed.',
                      children: [
                        TextFormField(
                          controller: _emailController,
                          textInputAction: TextInputAction.next,
                          keyboardType: _useCloud ? TextInputType.emailAddress : TextInputType.text,
                          autofillHints: _useCloud ? const [AutofillHints.email] : const [AutofillHints.username],
                          decoration: InputDecoration(
                            labelText: _useCloud ? 'Email' : 'Username',
                            prefixIcon: Icon(_useCloud ? Icons.email_outlined : Icons.alternate_email),
                          ),
                          validator: (value) {
                            final username = value?.trim() ?? '';
                            if (username.isEmpty) {
                              return _useCloud ? 'Enter your email' : 'Choose a username';
                            }
                            if (_useCloud) {
                              if (!username.contains('@')) return 'Enter a valid email';
                            } else {
                              if (username.length < 3) return 'Use at least 3 characters';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.password],
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () {
                                setState(() => _obscurePassword = !_obscurePassword);
                              },
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Create a password';
                            }
                            if (value.length < 6) {
                              return 'Use at least 6 characters';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _confirmController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Confirm password',
                            prefixIcon: Icon(Icons.lock_reset),
                          ),
                          validator: (value) {
                            if (value != _passwordController.text) {
                              return 'Passwords do not match';
                            }
                            return null;
                          },
                        ),
                        if (!_useCloud) ...[
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedQuestion,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Security question (for recovery)',
                              prefixIcon: Icon(Icons.help_outline),
                            ),
                            hint: const Text('Select a security question'),
                            items: _securityQuestions
                                .map(
                                  (q) => DropdownMenuItem(
                                    value: q,
                                    child: Text(
                                      q,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              setState(() => _selectedQuestion = value);
                            },
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please select a security question';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _securityAnswerController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Security answer',
                              hintText: 'Answer for password recovery',
                              prefixIcon: Icon(Icons.shield_outlined),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please provide an answer';
                              }
                              return null;
                            },
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SectionCard(
                      icon: Icons.garage_outlined,
                      title: 'Your first vehicle',
                      subtitle:
                          'Works with any vehicle — motorcycle, tricycle, car, van, truck, jeepney, and more.',
                      children: [
                        TextFormField(
                          controller: _vehicleNameController,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Vehicle nickname',
                            hintText: 'e.g. My Raider 150',
                            prefixIcon: Icon(Icons.drive_eta),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Give your vehicle a name';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: _vehicleType,
                          decoration: const InputDecoration(
                            labelText: 'Vehicle type',
                            prefixIcon: Icon(Icons.category_outlined),
                          ),
                          items: vehicleTypes
                              .map(
                                (type) => DropdownMenuItem(
                                  value: type,
                                  child: Text(type),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value == null) return;
                            setState(() => _vehicleType = value);
                          },
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: _engineType,
                          decoration: const InputDecoration(
                            labelText: 'Fuel / power source',
                            prefixIcon: Icon(Icons.bolt_outlined),
                          ),
                          items: engineTypes
                              .map(
                                (engine) => DropdownMenuItem(
                                  value: engine,
                                  child: Text(engine),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value == null) return;
                            setState(() => _engineType = value);
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _plateController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Plate number (optional)',
                            prefixIcon: Icon(Icons.pin_outlined),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 18,
                              color: colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _loading ? null : (_useCloud ? _submitCloud : _submitLocal),
                        icon: _loading
                            ? LoadingAnimationWidget.beat(
                                color: colorScheme.onPrimary,
                                size: 20,
                              )
                            : const Icon(Icons.check),
                        label: Text(
                          _loading
                              ? 'Creating account...'
                              : (_useCloud ? 'Create Cloud Account' : 'Create Local Account'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _useCloud
                          ? 'Cloud sync enabled · Data syncs across devices via Firebase'
                          : 'You can add or switch between more vehicles later in the Garage.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;

  const _SectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}