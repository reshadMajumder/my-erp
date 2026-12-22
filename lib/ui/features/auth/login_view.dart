import 'package:flutter/material.dart';

import '../../../core/security/password_hasher.dart';
import '../../core/erp_store.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/motion_widgets.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key, required this.store});

  final ErpStore store;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _formKey = GlobalKey<FormState>();
  late final _emailCtrl = TextEditingController(
    text: widget.store.savedBiometricEmail ?? '',
  );
  final _passwordCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _enableBiometric = false;
  bool _submitting = false;
  bool _bioBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _enableBiometric = widget.store.biometricHardwareAvailable &&
        !widget.store.biometricEnabled;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loginWithPassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final err = await widget.store.loginWithPassword(
      email: _emailCtrl.text.trim(),
      password: _passwordCtrl.text,
      enableBiometric:
          widget.store.biometricHardwareAvailable &&
          !widget.store.biometricEnabled &&
          _enableBiometric,
    );
    if (mounted) {
      setState(() {
        _submitting = false;
        _error = err;
      });
    }
  }

  Future<void> _loginWithBiometrics() async {
    setState(() {
      _bioBusy = true;
      _error = null;
    });
    final err = await widget.store.loginWithBiometrics();
    if (mounted) {
      setState(() {
        _bioBusy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bioAvailable = widget.store.biometricHardwareAvailable;
    final bioEnabled = widget.store.biometricEnabled && bioAvailable;
    final bioLabel = widget.store.biometricLabel;

    return Scaffold(
      body: AmbientBackdrop(
        animate: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: StaggeredEntrance(
                duration: const Duration(milliseconds: 380),
                offsetY: 12,
                child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const BrandLogo(size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'ShipSprint',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      if (bioEnabled) ...[
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed:
                              (_bioBusy || _submitting)
                                  ? null
                                  : _loginWithBiometrics,
                          icon: _bioBusy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.fingerprint_rounded, size: 22),
                          label: Text(
                            _bioBusy
                                ? 'Verifying $bioLabel...'
                                : 'Unlock with $bioLabel',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                'OR SIGN IN WITH EMAIL',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Email Address',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) => PasswordHasher.validateEmail(v ?? ''),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _loginWithPassword(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            (v ?? '').isEmpty ? 'Enter your password.' : null,
                      ),
                      if (bioAvailable && !bioEnabled) ...[
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _enableBiometric,
                          onChanged: (v) =>
                              setState(() => _enableBiometric = v ?? false),
                          title: Text(
                            'Enable $bioLabel on this device',
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      ],
                      const SizedBox(height: 16),
                      bioEnabled
                          ? OutlinedButton.icon(
                              onPressed: (_submitting || _bioBusy)
                                  ? null
                                  : _loginWithPassword,
                              icon: const Icon(Icons.login_rounded, size: 18),
                              label: Text(
                                _submitting ? 'Signing in...' : 'Sign In',
                              ),
                            )
                          : FilledButton.icon(
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                              onPressed: (_submitting || _bioBusy)
                                  ? null
                                  : _loginWithPassword,
                              icon: _submitting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.login_rounded, size: 18),
                              label: Text(
                                _submitting ? 'Signing in...' : 'Sign In',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    ),
    );
  }
}
