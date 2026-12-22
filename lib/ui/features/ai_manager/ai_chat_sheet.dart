import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/ai_text_formatter.dart';
import '../../../core/utils/db_parsers.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/services/share_service.dart';
import '../../../domain/models/ai_models.dart';
import '../../core/ai_manager_store.dart';
import '../../core/theme/app_theme.dart';
import 'action_plan_card.dart';
import 'ai_live_orb.dart';
import 'ai_voice_orb_view.dart';
import 'project_intake_sheet.dart';
import 'proposal_preview_card.dart';

class AiChatSheet extends StatefulWidget {
  const AiChatSheet({
    super.key,
    required this.aiStore,
    required this.onClose,
    this.isChatOnlyMode = false,
    this.onOpenFullErp,
    this.fullScreen = true,
  });

  final AiManagerStore aiStore;
  final VoidCallback onClose;
  final bool isChatOnlyMode;
  final VoidCallback? onOpenFullErp;
  final bool fullScreen;

  @override
  State<AiChatSheet> createState() => _AiChatSheetState();
}

enum _AiSheetTab { chat, tasks, memory }

enum _MenuAction {
  newProjectForm,
  shareChat,
  checkIn,
  memory,
  tasks,
  openFullErp,
  minimizeToBubble,
  settings,
}

class _AiChatSheetState extends State<AiChatSheet> with WidgetsBindingObserver {
  final _inputCtrl = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _scrollCtrl = ScrollController();
  final Set<String> _selectedMessageIds = <String>{};
  _AiSheetTab _activeTab = _AiSheetTab.chat;
  bool _hasText = false;
  int _lastMessageCount = 0;
  double _lastBottomInset = 0;

  bool get _isSelectionMode => _selectedMessageIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastMessageCount = widget.aiStore.messages.length;
    _inputCtrl.addListener(_handleTextChanged);
    _inputFocusNode.addListener(_handleFocusChanged);
    _scrollToBottom(jump: true);
  }

  void _handleFocusChanged() {
    if (_inputFocusNode.hasFocus) {
      _scrollToBottom();
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final view = View.of(context);
    final bottom = view.viewInsets.bottom / view.devicePixelRatio;
    if (bottom > _lastBottomInset) {
      _scrollToBottom();
    }
    _lastBottomInset = bottom;
  }

  void _handleTextChanged() {
    final next = _inputCtrl.text.trim().isNotEmpty;
    if (next != _hasText) {
      setState(() => _hasText = next);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inputFocusNode.removeListener(_handleFocusChanged);
    _inputFocusNode.dispose();
    _inputCtrl.removeListener(_handleTextChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? quickText]) async {
    final text = (quickText ?? _inputCtrl.text).trim();
    if (text.isEmpty) return;
    if (quickText == null) _inputCtrl.clear();
    if (_activeTab != _AiSheetTab.chat) {
      setState(() => _activeTab = _AiSheetTab.chat);
    }
    await widget.aiStore.sendUserMessage(text);
    _scrollToBottom();
  }

  Future<void> _openProjectForm({
    String? messageId,
    ProjectIntakePrefill? initial,
  }) async {
    final filled = await showProjectIntakeSheet(
      context,
      initial: initial,
      existingClients: widget.aiStore.knownClientNames,
      defaultCurrency: widget.aiStore.defaultCurrency,
    );
    if (filled == null || !mounted) return;
    if (_activeTab != _AiSheetTab.chat) {
      setState(() => _activeTab = _AiSheetTab.chat);
    }
    await widget.aiStore.submitProjectIntakeForm(
      messageId: messageId,
      filled: filled,
    );
    _scrollToBottom();
  }

  Future<void> _openQuickToolsSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(ctx).colorScheme.primaryContainer,
                child: Icon(
                  Icons.add_box_outlined,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
              ),
              title: const Text(
                'New Project Form',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Enter client, budget, timeline & sprints cleanly',
              ),
              onTap: () => Navigator.of(ctx).pop('project'),
            ),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(ctx).colorScheme.secondaryContainer,
                child: Icon(
                  Icons.description_outlined,
                  color: Theme.of(ctx).colorScheme.secondary,
                ),
              ),
              title: const Text(
                'Draft Client Proposal',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Ask AI to prepare a copyable proposal card',
              ),
              onTap: () => Navigator.of(ctx).pop('proposal'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'project') {
      await _openProjectForm();
    } else if (choice == 'proposal') {
      _inputCtrl.text = 'Draft a client project proposal for ';
      _inputCtrl.selection =
          TextSelection.collapsed(offset: _inputCtrl.text.length);
    }
  }

  Future<void> _stopVoiceAndFill() async {
    final transcript = await widget.aiStore.stopAndTranscribeVoice();
    if (!mounted || transcript == null || transcript.isEmpty) return;
    if (widget.aiStore.config.autoSendVoice) {
      await _send(transcript);
      return;
    }
    final existing = _inputCtrl.text.trim();
    final nextText = existing.isEmpty ? transcript : '$existing $transcript';
    _inputCtrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
  }

  void _openSettingsSafely() {
    if (widget.isChatOnlyMode) {
      widget.onOpenFullErp?.call();
      return;
    }
    widget.onClose();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/settings');
    } else {
      widget.onOpenFullErp?.call();
    }
  }

  String _plainMessageText(AiChatMessage msg) {
    final base = msg.isUser ? msg.content.trim() : cleanAiReplyText(msg.content).trim();
    if (msg.proposal != null) {
      return '$base\n\n${msg.proposal!.toPlainText()}'.trim();
    }
    return base;
  }

  String _formatSelectedForShare(List<AiChatMessage> allMessages) {
    final selected =
        allMessages.where((m) => _selectedMessageIds.contains(m.id)).toList();
    if (selected.isEmpty) return '';
    if (selected.length == 1) return _plainMessageText(selected.first);
    return selected
        .map((m) =>
            '${m.isUser ? 'You' : 'AI Chief of Staff'}: ${_plainMessageText(m)}')
        .join('\n\n');
  }

  String _formatRecentChatForShare(List<AiChatMessage> allMessages) {
    final recent = allMessages.length > 20
        ? allMessages.sublist(allMessages.length - 20)
        : allMessages;
    return recent
        .map((m) =>
            '${m.isUser ? 'You' : 'AI Chief of Staff'}: ${_plainMessageText(m)}')
        .join('\n\n');
  }

  Future<void> _shareText(String text, {String? subject}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final outcome = await ShareService.shareText(trimmed, subject: subject);
    if (outcome == ShareOutcome.copiedFallback && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Copied to clipboard — ready to paste in WhatsApp or Messenger!',
          ),
        ),
      );
    }
  }

  Future<void> _copyText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message copied to clipboard.')),
      );
    }
  }

  Future<void> _saveTextToNotes(String text, {String? suggestedTitle}) async {
    final ok = await widget.aiStore.saveTextToNotes(
      title: suggestedTitle,
      content: text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Saved to Notes!'
              : 'Could not save note right now — connect to Neon DB first.',
        ),
      ),
    );
  }

  void _toggleSelectMessage(String id) {
    setState(() {
      if (_selectedMessageIds.contains(id)) {
        _selectedMessageIds.remove(id);
      } else {
        _selectedMessageIds.add(id);
      }
    });
  }

  Future<void> _showMessageOptionsSheet(AiChatMessage msg) async {
    final text = _plainMessageText(msg);
    final isSpeaking = widget.aiStore.speakingMessageId == msg.id;

    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Theme.of(ctx)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.share_rounded),
              title: const Text(
                'Share',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('WhatsApp, Messenger, Email, or other apps'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy Message'),
              onTap: () => Navigator.pop(ctx, 'copy'),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.note_add_outlined),
              title: const Text('Save to Notes'),
              onTap: () => Navigator.pop(ctx, 'note'),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.checklist_rounded),
              title: const Text('Select Messages'),
              onTap: () => Navigator.pop(ctx, 'select'),
            ),
            if (!msg.isUser)
              ListTile(
                dense: true,
                leading: Icon(
                  isSpeaking
                      ? Icons.stop_circle_outlined
                      : Icons.volume_up_outlined,
                ),
                title: Text(isSpeaking ? 'Stop Speaking' : 'Listen'),
                onTap: () => Navigator.pop(ctx, 'speak'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'share':
        await _shareText(text, subject: 'AI Chief of Staff');
        break;
      case 'copy':
        await _copyText(text);
        break;
      case 'note':
        await _saveTextToNotes(
          text,
          suggestedTitle: msg.proposal?.title ??
              (msg.isUser ? 'Saved Chat Message' : 'AI Reply Note'),
        );
        break;
      case 'select':
        setState(() => _selectedMessageIds.add(msg.id));
        break;
      case 'speak':
        widget.aiStore.toggleSpeakMessage(msg);
        break;
    }
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes;
    final secs = d.inSeconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _dateLabel(DateTime dt, DateTime today) {
    final d = dateOnly(dt);
    final diff = daysBetweenDateOnly(d, today);
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEE, MMM d').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final c = context.erpColors;
    final chatBg = isDark ? const Color(0xFF0B141A) : const Color(0xFFEFEAE2);

    return ListenableBuilder(
      listenable: widget.aiStore,
      builder: (context, _) {
        final store = widget.aiStore;
        if (store.isVoiceOrbMode) {
          return AiVoiceOrbView(
            aiStore: store,
            onSwitchToChat: store.exitVoiceOrbMode,
            onClose: () {
              store.exitVoiceOrbMode();
              widget.onClose();
            },
          );
        }

        final messages = store.messages;
        final pendingTasks =
            store.selfTasks.where((t) => t.isPending).toList();

        if (messages.length > _lastMessageCount &&
            _activeTab == _AiSheetTab.chat) {
          _lastMessageCount = messages.length;
          _scrollToBottom();
        } else {
          _lastMessageCount = messages.length;
        }

        final statusText = store.isThinking
            ? 'Typing...'
            : store.isRecordingVoice
                ? 'Recording...'
                : store.isTranscribingVoice
                    ? 'Transcribing...'
                    : 'Online';

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_isSelectionMode) {
              setState(() => _selectedMessageIds.clear());
            } else if (_activeTab != _AiSheetTab.chat) {
              setState(() => _activeTab = _AiSheetTab.chat);
            } else {
              widget.onClose();
            }
          },
          child: Scaffold(
          backgroundColor: chatBg,
          resizeToAvoidBottomInset: true,
          appBar: _isSelectionMode
              ? AppBar(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: Colors.white,
                  leading: IconButton(
                    tooltip: 'Cancel selection',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () =>
                        setState(() => _selectedMessageIds.clear()),
                  ),
                  title: Text(
                    '${_selectedMessageIds.length} selected',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Save to Notes',
                      icon: const Icon(Icons.note_add_outlined),
                      onPressed: () async {
                        final text = _formatSelectedForShare(messages);
                        setState(() => _selectedMessageIds.clear());
                        await _saveTextToNotes(
                          text,
                          suggestedTitle: 'Saved AI Chat',
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Copy selected',
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () async {
                        final text = _formatSelectedForShare(messages);
                        setState(() => _selectedMessageIds.clear());
                        await _copyText(text);
                      },
                    ),
                    IconButton(
                      tooltip: 'Share selected',
                      icon: const Icon(Icons.share_rounded),
                      onPressed: () async {
                        final text = _formatSelectedForShare(messages);
                        setState(() => _selectedMessageIds.clear());
                        await _shareText(text, subject: 'AI Chief of Staff');
                      },
                    ),
                  ],
                )
              : AppBar(
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            titleSpacing: 0,
            leading: IconButton(
              tooltip: _activeTab != _AiSheetTab.chat
                  ? 'Back to chat'
                  : 'Back to Dashboard',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () {
                if (_activeTab != _AiSheetTab.chat) {
                  setState(() => _activeTab = _AiSheetTab.chat);
                } else {
                  widget.onClose();
                }
              },
            ),
            title: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipOval(
                      child: AiLiveOrb(
                        size: 36,
                        state: store.isThinking
                            ? AiOrbState.thinking
                            : (store.speakingMessageId != null
                                ? AiOrbState.speaking
                                : AiOrbState.idle),
                        showOuterGlow: false,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'AI Chief of Staff',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        statusText,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Voice Orb Mode',
                icon: const Icon(Icons.graphic_eq_rounded, color: Colors.white),
                onPressed: store.enterVoiceOrbMode,
              ),
              PopupMenuButton<_MenuAction>(
                tooltip: 'More options',
                icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                onSelected: (action) {
                  switch (action) {
                    case _MenuAction.newProjectForm:
                      _openProjectForm();
                      break;
                    case _MenuAction.shareChat:
                      _shareText(
                        _formatRecentChatForShare(messages),
                        subject: 'AI Chief of Staff Chat',
                      );
                      break;
                    case _MenuAction.checkIn:
                      setState(() => _activeTab = _AiSheetTab.chat);
                      store.runProactiveCheckin(manual: true);
                      _scrollToBottom();
                      break;
                    case _MenuAction.memory:
                      setState(() => _activeTab = _AiSheetTab.memory);
                      break;
                    case _MenuAction.tasks:
                      setState(() => _activeTab = _AiSheetTab.tasks);
                      break;
                    case _MenuAction.openFullErp:
                      widget.onOpenFullErp?.call();
                      break;
                    case _MenuAction.minimizeToBubble:
                      store.minimizeFromChatOnly();
                      break;
                    case _MenuAction.settings:
                      _openSettingsSafely();
                      break;
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: _MenuAction.newProjectForm,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.add_box_outlined, size: 20),
                      title: Text('New Project Form'),
                    ),
                  ),
                  if (messages.isNotEmpty)
                    const PopupMenuItem(
                      value: _MenuAction.shareChat,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.share_rounded, size: 20),
                        title: Text('Share Chat'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: _MenuAction.checkIn,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.radar_rounded, size: 20),
                      title: Text('Run Check-In Now'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _MenuAction.memory,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.psychology_outlined, size: 20),
                      title: Text('Boss Memory (${store.memories.length})'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _MenuAction.tasks,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_note_outlined, size: 20),
                      title: Text('AI Self-Tasks (${pendingTasks.length})'),
                    ),
                  ),
                  if (widget.isChatOnlyMode && widget.onOpenFullErp != null) ...[
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: _MenuAction.openFullErp,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.dashboard_outlined, size: 20),
                        title: Text('Back to Dashboard'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: _MenuAction.minimizeToBubble,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.bubble_chart_outlined, size: 20),
                        title: Text('Minimize to Bubble'),
                      ),
                    ),
                  ] else ...[
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: _MenuAction.settings,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.settings_outlined, size: 20),
                        title: Text('AI & Voice Settings'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Missing API key banner
              if (!store.config.hasApiKey && _activeTab == _AiSheetTab.chat)
                Container(
                  width: double.infinity,
                  color: c.warningAmberBg,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.key_rounded, size: 16, color: c.warningAmber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Add GEMINI_API_KEY in Settings or .env to enable AI replies.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.warningAmber,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _openSettingsSafely,
                        child: Text(
                          widget.isChatOnlyMode ? 'Open ERP' : 'Settings',
                        ),
                      ),
                    ],
                  ),
                ),

              // Main content area
              Expanded(
                child: switch (_activeTab) {
                  _AiSheetTab.tasks => Container(
                      color: theme.scaffoldBackgroundColor,
                      child: _SelfTasksList(
                        tasks: store.selfTasks,
                        onComplete: store.completeSelfTask,
                        onDelete: store.deleteSelfTask,
                      ),
                    ),
                  _AiSheetTab.memory => Container(
                      color: theme.scaffoldBackgroundColor,
                      child: _MemoriesPanel(
                        memories: store.memories,
                        isReflecting: store.isReflecting,
                        hasApiKey: store.config.hasApiKey,
                        onReflectNow: () => store.reflectNow(),
                        onAddManual: (category, content) =>
                            store.addManualMemory(
                          category: category,
                          content: content,
                        ),
                        onTogglePin: store.toggleMemoryPin,
                        onDelete: store.deleteMemory,
                      ),
                    ),
                  _AiSheetTab.chat => LayoutBuilder(
                      builder: (context, bodyConstraints) {
                        final maxBubbleW = math.min(
                          bodyConstraints.maxWidth * 0.80,
                          440.0,
                        );
                        final today = dateOnly(DateTime.now());

                        if (messages.isEmpty) {
                          return Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 30,
                                    backgroundColor: theme.colorScheme.primary
                                        .withValues(alpha: 0.14),
                                    child: Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 30,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Hey Boss! How can I help?',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Chat naturally, use your mic, or tap below to start quickly.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => _openProjectForm(),
                                        icon: const Icon(
                                          Icons.add_box_outlined,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          'Create a New Project',
                                        ),
                                      ),
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.description_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('Draft a Proposal'),
                                        onPressed: () => _send(
                                          'Help me draft a client project proposal.',
                                        ),
                                      ),
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.radar_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('Check Deadlines'),
                                        onPressed: () {
                                          store.runProactiveCheckin(
                                            manual: true,
                                          );
                                          _scrollToBottom();
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        return ListView.builder(
                          controller: _scrollCtrl,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                          itemCount:
                              messages.length + (store.isThinking ? 1 : 0),
                          itemBuilder: (context, idx) {
                            if (idx == messages.length) {
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  margin:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1F2C34)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Typing...',
                                        style: TextStyle(fontSize: 12.5),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final msg = messages[idx];
                            final isLast = idx == messages.length - 1;
                            final showDateChip = idx == 0 ||
                                dateOnly(messages[idx - 1].createdAt) !=
                                    dateOnly(msg.createdAt);
                            final learnedNotes =
                                store.learnedNotesByMessageId[msg.id] ??
                                    const [];
                            final intakeForm =
                                store.projectIntakeFormsByMessageId[msg.id];

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showDateChip)
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF182229)
                                              : Colors.white
                                                  .withValues(alpha: 0.9),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          _dateLabel(msg.createdAt, today),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                _MessageBubble(
                                  msg: msg,
                                  isDark: isDark,
                                  maxWidth: maxBubbleW,
                                  isLatest: isLast,
                                  isApplying: store.isApplyingPlan,
                                  isSelected:
                                      _selectedMessageIds.contains(msg.id),
                                  isSpeaking:
                                      store.speakingMessageId == msg.id,
                                  onToggleSpeak: () =>
                                      store.toggleSpeakMessage(msg),
                                  onShare: () => _shareText(
                                    _plainMessageText(msg),
                                    subject: 'AI Chief of Staff',
                                  ),
                                  onTapBubble: () {
                                    if (_isSelectionMode) {
                                      _toggleSelectMessage(msg.id);
                                    } else {
                                      _showMessageOptionsSheet(msg);
                                    }
                                  },
                                  onLongPressBubble: () =>
                                      _showMessageOptionsSheet(msg),
                                  learnedNotes: learnedNotes,
                                  intakeForm: intakeForm,
                                  onOpenIntakeForm: intakeForm == null
                                      ? null
                                      : () => _openProjectForm(
                                            messageId: msg.id,
                                            initial: intakeForm,
                                          ),
                                  onQuickReply: _send,
                                  onToggleAction: (aid, sel) => store
                                      .toggleActionSelection(msg.id, aid, sel),
                                  onSwitchMode: (aid, mode) => store
                                      .switchRebalanceMode(msg.id, aid, mode),
                                  onApprove: () =>
                                      store.approveActionPlan(msg.id),
                                  onReject: () =>
                                      store.rejectActionPlan(msg.id),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                },
              ),

              // Voice error strip
              if (_activeTab == _AiSheetTab.chat && store.voiceError != null)
                Container(
                  width: double.infinity,
                  color: c.dangerRose.withValues(alpha: 0.14),
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  child: Row(
                    children: [
                      Icon(Icons.mic_off_rounded,
                          size: 15, color: c.dangerRose),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          store.voiceError!,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.dangerRose,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Dismiss voice error',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close_rounded,
                            size: 15, color: c.dangerRose),
                        onPressed: store.clearVoiceError,
                      ),
                    ],
                  ),
                ),

              // Live realtime transcript strip (broadcast via ValueNotifier — zero list rebuilds)
              if (_activeTab == _AiSheetTab.chat && store.isRecordingVoice)
                ValueListenableBuilder<String>(
                  valueListenable: store.liveTranscriptNotifier,
                  builder: (context, transcript, _) {
                    final trimmed = transcript.trim();
                    if (trimmed.isEmpty) return const SizedBox.shrink();
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1F2C34) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        trimmed,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    );
                  },
                ),

              // WhatsApp-style Pill Composer Bar (SafeArea protects gesture bar / home indicator)
              if (_activeTab == _AiSheetTab.chat)
                SafeArea(
                  top: false,
                  maintainBottomViewPadding: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                    child: store.isRecordingVoice
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1F2C34)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ValueListenableBuilder<double>(
                              valueListenable: store.voiceLevelNotifier,
                              builder: (context, level, _) => _RecordingBar(
                                durationText:
                                    _formatDuration(store.recordingDuration),
                                level: level,
                                onCancel: store.cancelVoiceRecording,
                                onStopAndTranscribe: _stopVoiceAndFill,
                              ),
                            ),
                          )
                        : store.isTranscribingVoice
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1F2C34)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(28),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      'Transcribing voice...',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF1F2C34)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(26),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.06),
                                            blurRadius: 5,
                                            offset: const Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          IconButton(
                                            tooltip: 'Quick tools',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: _openQuickToolsSheet,
                                            icon: Icon(
                                              Icons.add_circle_outline_rounded,
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                              size: 22,
                                            ),
                                          ),
                                          Expanded(
                                            child: TextField(
                                              controller: _inputCtrl,
                                              focusNode: _inputFocusNode,
                                              scrollPadding:
                                                  const EdgeInsets.only(
                                                bottom: 120,
                                              ),
                                              textInputAction:
                                                  TextInputAction.send,
                                              onSubmitted: (_) => _send(),
                                              minLines: 1,
                                              maxLines: 4,
                                              decoration: const InputDecoration(
                                                hintText: 'Message',
                                                border: InputBorder.none,
                                                enabledBorder: InputBorder.none,
                                                focusedBorder: InputBorder.none,
                                                filled: false,
                                                contentPadding:
                                                    EdgeInsets.symmetric(
                                                  vertical: 11,
                                                  horizontal: 4,
                                                ),
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: IconButton.filled(
                                      tooltip:
                                          _hasText ? 'Send' : 'Voice input',
                                      style: IconButton.styleFrom(
                                        backgroundColor:
                                            theme.colorScheme.primary,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: store.isThinking
                                          ? null
                                          : (_hasText
                                              ? () => _send()
                                              : store.startVoiceRecording),
                                      icon: Icon(
                                        _hasText
                                            ? Icons.send_rounded
                                            : Icons.mic_rounded,
                                        size: 21,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                  ),
                ),
            ],
          ),
        ),
        );
      },
    );
  }
}

class _RecordingBar extends StatelessWidget {
  const _RecordingBar({
    required this.durationText,
    required this.level,
    required this.onCancel,
    required this.onStopAndTranscribe,
  });

  final String durationText;
  final double level;
  final VoidCallback onCancel;
  final VoidCallback onStopAndTranscribe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const multipliers = [0.45, 0.85, 1.0, 0.72, 0.5];

    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            color: Colors.redAccent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          durationText,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final m in multipliers)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    width: 4,
                    height: 5 + (17 * (level * m).clamp(0.0, 1.0)),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Cancel recording',
          visualDensity: VisualDensity.compact,
          onPressed: onCancel,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
        const SizedBox(width: 4),
        IconButton.filled(
          tooltip: 'Stop & transcribe',
          onPressed: onStopAndTranscribe,
          icon: const Icon(Icons.check_rounded, size: 18),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.msg,
    required this.isDark,
    required this.maxWidth,
    required this.isLatest,
    required this.isApplying,
    this.isSelected = false,
    this.isSpeaking = false,
    this.onToggleSpeak,
    this.onShare,
    this.onTapBubble,
    this.onLongPressBubble,
    this.learnedNotes = const [],
    this.intakeForm,
    this.onOpenIntakeForm,
    required this.onQuickReply,
    required this.onToggleAction,
    required this.onSwitchMode,
    required this.onApprove,
    required this.onReject,
  });

  final AiChatMessage msg;
  final bool isDark;
  final double maxWidth;
  final bool isLatest;
  final bool isApplying;
  final bool isSelected;
  final bool isSpeaking;
  final VoidCallback? onToggleSpeak;
  final VoidCallback? onShare;
  final VoidCallback? onTapBubble;
  final VoidCallback? onLongPressBubble;
  final List<String> learnedNotes;
  final ProjectIntakePrefill? intakeForm;
  final VoidCallback? onOpenIntakeForm;
  final ValueChanged<String> onQuickReply;
  final void Function(String actionId, bool selected) onToggleAction;
  final void Function(String actionId, RebalanceMode mode) onSwitchMode;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = msg.isUser;
    final timeStr = DateFormat('h:mm a').format(msg.createdAt.toLocal());
    final bubbleColor = isUser
        ? theme.colorScheme.primary
        : (isDark ? const Color(0xFF1F2C34) : Colors.white);
    final metaColor = isUser
        ? Colors.white.withValues(alpha: 0.78)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      width: double.infinity,
      color: isSelected
          ? theme.colorScheme.primary.withValues(alpha: 0.14)
          : Colors.transparent,
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onTapBubble,
            onLongPress: onLongPressBubble,
            child: Container(
              constraints: BoxConstraints(maxWidth: maxWidth),
              padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
                border: isSelected
                    ? Border.all(
                        color: theme.colorScheme.primary,
                        width: 1.8,
                      )
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.05),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isUser ? msg.content : cleanAiReplyText(msg.content),
                    style: TextStyle(
                      color: isUser ? Colors.white : theme.colorScheme.onSurface,
                      fontSize: 14,
                      height: 1.38,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeStr,
                        style: TextStyle(fontSize: 10.5, color: metaColor),
                      ),
                      if (isUser) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.done_all_rounded,
                          size: 13.5,
                          color: metaColor,
                        ),
                      ],
                      if (!isUser && onToggleSpeak != null) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: onToggleSpeak,
                          child: Tooltip(
                            message: isSpeaking ? 'Stop speaking' : 'Listen',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 1,
                              ),
                              child: Icon(
                                isSpeaking
                                    ? Icons.stop_circle_outlined
                                    : Icons.volume_up_outlined,
                                size: 14.5,
                                color: isSpeaking
                                    ? theme.colorScheme.primary
                                    : metaColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (!isUser && onShare != null) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: onShare,
                          child: Tooltip(
                            message: 'Share reply',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 1,
                              ),
                              child: Icon(
                                Icons.share_outlined,
                                size: 13.5,
                                color: metaColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!isUser && learnedNotes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3, left: 6, right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.psychology_outlined,
                    size: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Learned: ${learnedNotes.join(' · ')}',
                      style: TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (intakeForm != null && onOpenIntakeForm != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.add_box_outlined,
                              size: 18,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Project Details Form',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            if (intakeForm!.submitted)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Submitted',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (intakeForm!.title.isNotEmpty ||
                            intakeForm!.clientName.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (intakeForm!.title.isNotEmpty)
                                intakeForm!.title,
                              if (intakeForm!.clientName.isNotEmpty)
                                intakeForm!.clientName,
                              if (intakeForm!.budget != null &&
                                  intakeForm!.budget! > 0)
                                '${intakeForm!.currency} ${intakeForm!.budget!.toStringAsFixed(0)}',
                            ].join(' • '),
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: intakeForm!.submitted
                              ? OutlinedButton.icon(
                                  onPressed: onOpenIntakeForm,
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  label: const Text('Edit & Resend'),
                                )
                              : FilledButton.icon(
                                  onPressed: onOpenIntakeForm,
                                  icon: const Icon(
                                    Icons.edit_note_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Fill Project Form'),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (msg.proposal != null)
            ProposalPreviewCard(
              proposal: msg.proposal!,
              onConvertToErp: () => onQuickReply(
                'Turn this proposal "${msg.proposal!.title}" into a project and sprints in my ERP.',
              ),
            ),
          if (msg.actionPlan != null)
            ActionPlanCard(
              plan: msg.actionPlan!,
              isApplying: isApplying,
              onToggleAction: onToggleAction,
              onSwitchRebalanceMode: onSwitchMode,
              onApprove: onApprove,
              onReject: onReject,
            ),
          if (isLatest && msg.quickReplies.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: msg.quickReplies
                  .map(
                    (label) => ActionChip(
                      label: Text(label, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onQuickReply(label),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _SelfTasksList extends StatelessWidget {
  const _SelfTasksList({
    required this.tasks,
    required this.onComplete,
    required this.onDelete,
  });

  final List<AiSelfTask> tasks;
  final ValueChanged<String> onComplete;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    final visible = tasks.where((t) => t.title != 'Auto Check-In Sent').toList();
    if (visible.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No AI self-scheduled tasks yet.\nAsk the AI to check back on any project later!',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final t = visible[idx];
        return Card(
          child: ListTile(
            dense: true,
            title: Text(
              t.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${t.status.toUpperCase()} • ${t.recurrence} • ${formatDateTime(t.triggerAt)}\n${t.promptContext}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (t.isPending)
                  IconButton(
                    tooltip: 'Mark done',
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    onPressed: () => onComplete(t.id),
                  ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () => onDelete(t.id),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MemoriesPanel extends StatelessWidget {
  const _MemoriesPanel({
    required this.memories,
    required this.isReflecting,
    required this.hasApiKey,
    required this.onReflectNow,
    required this.onAddManual,
    required this.onTogglePin,
    required this.onDelete,
  });

  final List<AiMemory> memories;
  final bool isReflecting;
  final bool hasApiKey;
  final VoidCallback onReflectNow;
  final Future<void> Function(AiMemoryCategory category, String content)
      onAddManual;
  final Future<void> Function(String id, bool isPinned) onTogglePin;
  final Future<void> Function(String id) onDelete;

  Future<void> _openTeachDialog(BuildContext context) async {
    var selectedCategory = AiMemoryCategory.communicationStyle;
    final ctrl = TextEditingController();
    final result = await showDialog<(AiMemoryCategory, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Teach Your AI Manager'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<AiMemoryCategory>(
                initialValue: selectedCategory,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  isDense: true,
                ),
                items: AiMemoryCategory.values
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c.label),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => selectedCategory = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                minLines: 2,
                maxLines: 4,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'What should I remember?',
                  hintText: 'e.g., Always suggest 40/30/30 payment splits.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final text = ctrl.text.trim();
                if (text.isEmpty) return;
                Navigator.of(ctx).pop((selectedCategory, text));
              },
              child: const Text('Save & Pin'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (result != null) {
      await onAddManual(result.$1, result.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.psychology_outlined,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Boss Memory (${memories.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed:
                        (!hasApiKey || isReflecting) ? null : onReflectNow,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: isReflecting
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_fix_high_rounded, size: 15),
                    label: Text(
                      isReflecting ? 'Reflecting...' : 'Reflect Now',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openTeachDialog(context),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: const Text(
                      'Teach Me',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: memories.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.psychology_alt_outlined,
                          size: 38,
                          color: theme.colorScheme.primary
                              .withValues(alpha: 0.65),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Still getting to know you, Boss.',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'As we chat, I quietly learn your style, rules, pricing habits, and preferences — or tap Teach Me to pin one right now.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: memories.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final m = memories[idx];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme
                                              .colorScheme.primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          m.category.label,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: theme.colorScheme
                                                .onPrimaryContainer,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'Observed ${m.reinforcements}x',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      if (m.isPinned)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.push_pin_rounded,
                                              size: 12,
                                              color: theme.colorScheme.primary,
                                            ),
                                            const SizedBox(width: 2),
                                            Text(
                                              'Pinned',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    m.content,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    m.memoryKey,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: m.isPinned ? 'Unpin' : 'Pin memory',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    m.isPinned
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    size: 18,
                                    color: m.isPinned
                                        ? theme.colorScheme.primary
                                        : null,
                                  ),
                                  onPressed: () =>
                                      onTogglePin(m.id, !m.isPinned),
                                ),
                                IconButton(
                                  tooltip: 'Forget memory',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  onPressed: () => onDelete(m.id),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
