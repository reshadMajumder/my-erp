import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/erp_store.dart';
import '../../core/widgets/brand_logo.dart';

class NeonSetupView extends StatefulWidget {
  const NeonSetupView({super.key, required this.store});

  final ErpStore store;

  @override
  State<NeonSetupView> createState() => _NeonSetupViewState();
}

class _NeonSetupViewState extends State<NeonSetupView> {
  final _formKey = GlobalKey<FormState>();
  final _urlController = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.store.envConfig.hasUrl) {
      _urlController.text = widget.store.envConfig.databaseUrl!;
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    await widget.store.connectWithUrl(_urlController.text.trim(), persist: true);
    if (mounted) setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = widget.store.connectionError;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const BrandLogo(size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Connect Neon',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (error != null && error.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 18,
                                color: theme.colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  error,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (!kIsWeb) ...[
                        Text(
                          'Neon PostgreSQL Connection URL',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _urlController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            hintText:
                                'postgresql://user:pass@ep-xxxx.region.aws.neon.tech/neondb?sslmode=require',
                          ),
                          validator: (v) {
                            final text = (v ?? '').trim();
                            if (text.isEmpty) {
                              return 'Paste your NEON_DATABASE_URL from Neon Console.';
                            }
                            if (!text.startsWith('postgres://') &&
                                !text.startsWith('postgresql://')) {
                              return 'Must start with postgresql:// or postgres://';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _submitting ? null : _connect,
                            child: Text(
                              _submitting ? 'Connecting...' : 'Connect',
                            ),
                          ),
                        ),
                      ] else ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Tip: Run `flutter run -d macos`, `windows`, `android`, or `ios` '
                            'to connect directly to Neon PostgreSQL with your `.env` link.',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ],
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
