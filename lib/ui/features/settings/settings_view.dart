import 'package:flutter/material.dart';

import '../../../core/config/ai_config.dart';
import '../../../core/security/password_hasher.dart';
import '../../../core/utils/formatters.dart';
import '../../core/erp_store.dart';
import '../../core/theme/app_theme.dart';

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.store});

  final ErpStore store;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final _agencyName =
      TextEditingController(text: widget.store.settings.agencyName);
  late final _sprintDays = TextEditingController(
      text: widget.store.settings.sprintWarnDays.toString());
  late final _paymentDays = TextEditingController(
      text: widget.store.settings.paymentWarnDays.toString());
  late final _infraDays = TextEditingController(
      text: widget.store.settings.infraWarnDays.toString());
  late String _currency = widget.store.settings.defaultCurrency;

  bool _saving = false;
  bool _testing = false;
  bool _seeding = false;
  bool _testingAi = false;
  String? _pingResult;
  String? _aiTestResult;
  late final _geminiKeyCtrl = TextEditingController();
  late final _deepgramKeyCtrl = TextEditingController();
  late final _elevenLabsKeyCtrl = TextEditingController();

  @override
  void dispose() {
    _agencyName.dispose();
    _sprintDays.dispose();
    _paymentDays.dispose();
    _infraDays.dispose();
    _geminiKeyCtrl.dispose();
    _deepgramKeyCtrl.dispose();
    _elevenLabsKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    setState(() => _saving = true);
    try {
      final updated = widget.store.settings.copyWith(
        agencyName: _agencyName.text.trim().isEmpty
            ? 'ShipSprint'
            : _agencyName.text.trim(),
        defaultCurrency: _currency,
        sprintWarnDays: int.tryParse(_sprintDays.text) ?? 3,
        paymentWarnDays: int.tryParse(_paymentDays.text) ?? 5,
        infraWarnDays: int.tryParse(_infraDays.text) ?? 30,
      );
      await widget.store.settingsRepo.updateSettings(updated);
      await widget.store.refreshAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _pingResult = null;
    });
    try {
      final latency = await widget.store.testCurrentConnection();
      if (mounted) {
        setState(() => _pingResult = 'Connected (${latency.inMilliseconds} ms)');
      }
    } catch (e) {
      if (mounted) setState(() => _pingResult = 'Error: $e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _seedDemo() async {
    setState(() => _seeding = true);
    try {
      await widget.store.seedDemoData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sample data ready')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  Future<void> _openChangePassword() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String? error;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Change Password'),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (error != null) ...[
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextFormField(
                    controller: currentCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Current'),
                    validator: (v) => (v ?? '').isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: newCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'New password'),
                    validator: (v) =>
                        PasswordHasher.validateNewPassword(v ?? ''),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Confirm'),
                    validator: (v) =>
                        v != newCtrl.text ? 'Passwords do not match' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      final err = await widget.store.changePassword(
                        currentPassword: currentCtrl.text,
                        newPassword: newCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setLocal(() {
                          saving = false;
                          error = err;
                        });
                      } else {
                        Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Password updated')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Update'),
            ),
          ],
        ),
      ),
    );
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.erpColors;
    final theme = Theme.of(context);
    final user = widget.store.currentUser;
    final ai = widget.store.aiManager;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. General
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'General',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _agencyName,
                                decoration:
                                    const InputDecoration(labelText: 'Name'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue:
                                    kSupportedCurrencies.contains(_currency)
                                        ? _currency
                                        : 'USD',
                                decoration: const InputDecoration(
                                  labelText: 'Currency',
                                ),
                                items: kSupportedCurrencies
                                    .map((code) => DropdownMenuItem(
                                          value: code,
                                          child: Text(code),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _currency = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _sprintDays,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Sprint (d)',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _paymentDays,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Payment (d)',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _infraDays,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Domain (d)',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: _saving ? null : _saveSettings,
                            child: Text(_saving ? 'Saving...' : 'Save'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. AI & Voice
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI & Voice',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Gemini: ${ai.config.maskedApiKey}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _geminiKeyCtrl,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Gemini API Key',
                            hintText: 'AIza...',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: kSupportedGeminiModels
                                        .contains(ai.config.model)
                                    ? ai.config.model
                                    : 'gemini-2.5-flash',
                                decoration:
                                    const InputDecoration(labelText: 'Model'),
                                items: kSupportedGeminiModels
                                    .map((m) => DropdownMenuItem(
                                          value: m,
                                          child: Text(
                                            m,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  await ai.config.saveModel(v);
                                  if (mounted) setState(() {});
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<VoiceEngine>(
                                isExpanded: true,
                                initialValue: ai.config.voiceEngine,
                                decoration:
                                    const InputDecoration(labelText: 'STT'),
                                items: VoiceEngine.values
                                    .map((e) => DropdownMenuItem(
                                          value: e,
                                          child: Text(
                                            switch (e) {
                                              VoiceEngine.elevenLabsScribe =>
                                                'ElevenLabs Scribe',
                                              VoiceEngine.geminiAudio =>
                                                'Gemini Audio',
                                              VoiceEngine.deepgramNova3 =>
                                                'Deepgram Nova-3',
                                            },
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  await ai.config.saveVoiceEngine(v);
                                  ai.clearVoiceError();
                                  if (mounted) setState(() {});
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<TtsEngine>(
                                isExpanded: true,
                                initialValue: ai.config.ttsEngine,
                                decoration:
                                    const InputDecoration(labelText: 'TTS'),
                                items: TtsEngine.values
                                    .map((e) => DropdownMenuItem(
                                          value: e,
                                          child: Text(
                                            e.label,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (v) async {
                                  if (v == null) return;
                                  await ai.config.saveTtsEngine(v);
                                  if (mounted) setState(() {});
                                },
                              ),
                            ),
                            if (ai.config.ttsEngine ==
                                TtsEngine.elevenLabsFlash) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: kElevenLabsVoices.any(
                                    (v) => v.$1 == ai.config.elevenLabsVoiceId,
                                  )
                                      ? ai.config.elevenLabsVoiceId
                                      : kDefaultElevenLabsVoiceId,
                                  decoration: const InputDecoration(
                                    labelText: 'Speaker',
                                  ),
                                  items: kElevenLabsVoices
                                      .map((v) => DropdownMenuItem(
                                            value: v.$1,
                                            child: Text(
                                              v.$2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (v) async {
                                    if (v == null) return;
                                    await ai.config.saveElevenLabsVoiceId(v);
                                    if (mounted) setState(() {});
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (ai.config.voiceEngine ==
                                VoiceEngine.elevenLabsScribe ||
                            ai.config.ttsEngine ==
                                TtsEngine.elevenLabsFlash) ...[
                          const SizedBox(height: 10),
                          Text(
                            'ElevenLabs: ${ai.config.maskedElevenLabsKey}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _elevenLabsKeyCtrl,
                                  obscureText: true,
                                  decoration: const InputDecoration(
                                    labelText: 'ElevenLabs API Key',
                                    hintText: 'sk_...',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () async {
                                  await ai.config.saveElevenLabsApiKey(
                                    _elevenLabsKeyCtrl.text,
                                  );
                                  _elevenLabsKeyCtrl.clear();
                                  if (!context.mounted) return;
                                  setState(() {});
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('ElevenLabs key saved'),
                                    ),
                                  );
                                },
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        ],
                        if (ai.config.voiceEngine ==
                            VoiceEngine.deepgramNova3) ...[
                          const SizedBox(height: 10),
                          TextField(
                            controller: _deepgramKeyCtrl,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: 'Deepgram Key',
                              hintText: ai.config.maskedDeepgramKey,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton(
                              onPressed: () async {
                                await ai.config.saveDeepgramApiKey(
                                  _deepgramKeyCtrl.text,
                                );
                                _deepgramKeyCtrl.clear();
                                if (mounted) setState(() {});
                              },
                              child: const Text('Save Deepgram Key'),
                            ),
                          ),
                        ],
                        if (_aiTestResult != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _aiTestResult!,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _aiTestResult!.startsWith('Connected')
                                  ? c.profitGreen
                                  : c.dangerRose,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton(
                              onPressed: () async {
                                await ai.config.saveApiKey(_geminiKeyCtrl.text);
                                _geminiKeyCtrl.clear();
                                if (!context.mounted) return;
                                setState(() => _aiTestResult = null);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Key saved')),
                                );
                              },
                              child: const Text('Save Key'),
                            ),
                            OutlinedButton(
                              onPressed: _testingAi || !ai.config.hasApiKey
                                  ? null
                                  : () async {
                                      setState(() {
                                        _testingAi = true;
                                        _aiTestResult = null;
                                      });
                                      try {
                                        await ai.geminiClient.testApiKey(
                                          apiKey: ai.config.apiKey!,
                                          model: ai.config.model,
                                        );
                                        if (mounted) {
                                          setState(() => _aiTestResult =
                                              'Connected (${ai.config.model})');
                                        }
                                      } catch (e) {
                                        if (mounted) {
                                          setState(() =>
                                              _aiTestResult = 'Error: $e');
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(() => _testingAi = false);
                                        }
                                      }
                                    },
                              child: Text(_testingAi ? 'Testing...' : 'Test'),
                            ),
                          ],
                        ),
                        const Divider(height: 22),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: ai.config.proactiveEnabled,
                          onChanged: (v) async {
                            await ai.config.saveProactiveEnabled(v);
                            if (mounted) setState(() {});
                          },
                          title: const Text('Proactive check-ins'),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: ai.config.autoSendVoice,
                          onChanged: (v) async {
                            await ai.config.saveAutoSendVoice(v);
                            if (mounted) setState(() {});
                          },
                          title: const Text('Auto-send voice'),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: ai.config.autoSpeakReplies,
                          onChanged: (v) async {
                            await ai.config.saveAutoSpeakReplies(v);
                            if (mounted) setState(() {});
                          },
                          title: const Text('Auto-speak replies'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Bubble & Notifications
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bubble & Notifications',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (ai.overlayService.isSupported)
                          ListenableBuilder(
                            listenable: ai,
                            builder: (context, _) {
                              final granted = ai.hasOverlayPermission;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SwitchListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    value: ai.config.alwaysOnOverlayEnabled,
                                    onChanged: (v) async {
                                      await ai.setAlwaysOnOverlayEnabled(v);
                                      if (mounted) setState(() {});
                                    },
                                    title: const Text('Floating bubble'),
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      if (!granted)
                                        FilledButton(
                                          onPressed: ai.requestOverlayPermission,
                                          child:
                                              const Text('Grant Permission'),
                                        ),
                                      OutlinedButton(
                                        onPressed: granted
                                            ? () async {
                                                await ai
                                                    .testOverlayBubblePopUp();
                                              }
                                            : null,
                                        child: const Text('Test Bubble'),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 22),
                                ],
                              );
                            },
                          ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: widget.store.notificationService.isEnabled,
                          onChanged:
                              widget.store.notificationService.isSupported
                                  ? (enabled) async {
                                      await widget.store.notificationService
                                          .setEnabled(enabled);
                                      if (enabled) {
                                        await widget.store.refreshAll();
                                      }
                                      if (mounted) setState(() {});
                                    }
                                  : null,
                          title: const Text('Reminders'),
                          subtitle: Text(
                            '${widget.store.notificationService.scheduledCount} scheduled',
                          ),
                        ),
                        const SizedBox(height: 4),
                        OutlinedButton(
                          onPressed:
                              widget.store.notificationService.isSupported
                                  ? () async {
                                      final ok = await widget
                                          .store.notificationService
                                          .sendTestNotification();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ok ? 'Sent' : 'Unavailable',
                                          ),
                                        ),
                                      );
                                    }
                                  : null,
                          child: const Text('Send Test Notification'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Security & Cloud
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Security & Cloud',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (user != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            user.email,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: widget.store.biometricEnabled,
                          onChanged: widget.store.biometricHardwareAvailable
                              ? (v) async {
                                  await widget.store.setBiometricEnabled(v);
                                  if (mounted) setState(() {});
                                }
                              : null,
                          title: Text('${widget.store.biometricLabel} login'),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed:
                                  user != null ? _openChangePassword : null,
                              child: const Text('Change Password'),
                            ),
                            OutlinedButton(
                              onPressed: user != null
                                  ? () {
                                      widget.store.lockAndLogout();
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    }
                                  : null,
                              child: const Text('Sign Out'),
                            ),
                          ],
                        ),
                        const Divider(height: 22),
                        Text(
                          widget.store.envConfig.maskedUrl,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (_pingResult != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _pingResult!,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _pingResult!.startsWith('Connected')
                                  ? c.profitGreen
                                  : c.dangerRose,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: _testing ? null : _testConnection,
                              child: Text(_testing ? 'Testing...' : 'Test DB'),
                            ),
                            OutlinedButton(
                              onPressed: _seeding ? null : _seedDemo,
                              child:
                                  Text(_seeding ? 'Loading...' : 'Demo Data'),
                            ),
                            TextButton(
                              onPressed: () async {
                                await widget.store
                                    .disconnectAndClearSavedUrl();
                                if (context.mounted) Navigator.pop(context);
                              },
                              child: const Text('Change URL'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
