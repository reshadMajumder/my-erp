import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/config/ai_config.dart';
import '../../core/utils/ai_text_formatter.dart';
import '../../core/utils/db_parsers.dart';
import '../../core/utils/voice_approval_parser.dart';
import '../../data/repositories/ai_repository.dart';
import '../../data/services/ai_action_executor.dart';
import '../../data/services/database_service.dart';
import '../../data/services/elevenlabs_realtime_stt.dart';
import '../../data/services/gemini_client_service.dart';
import '../../data/services/system_overlay_service.dart';
import '../../data/services/voice_recorder_service.dart';
import '../../data/services/voice_transcription_service.dart';
import '../../data/services/voice_tts_service.dart';
import '../../domain/models/ai_models.dart';
import '../../domain/models/infra_asset.dart';
import '../../domain/models/payment.dart';
import '../../domain/use_cases/erp_context_builder.dart';
import '../../domain/use_cases/notification_schedule_planner.dart';
import '../../domain/use_cases/proactive_checkin_use_case.dart';
import '../../domain/use_cases/sprint_rebalance_use_case.dart';
import 'erp_store.dart';

class AiManagerStore extends ChangeNotifier {
  AiManagerStore({
    AiConfig? config,
    GeminiClientService? geminiClient,
    AiActionExecutor? executor,
    VoiceRecorderService? voiceRecorder,
    VoiceTranscriptionService? transcriptionService,
    VoiceTtsService? ttsService,
    SystemOverlayService? overlayService,
    RealtimeSttSession Function()? realtimeSttFactory,
    this.rebalanceUseCase = const SprintRebalanceUseCase(),
    this.checkinUseCase = const ProactiveCheckinUseCase(),
    this.contextBuilder = const ErpContextBuilder(),
  })  : config = config ?? AiConfig(),
        geminiClient = geminiClient ?? GeminiClientService(),
        executor = executor ?? const AiActionExecutor(),
        voiceRecorder = voiceRecorder ?? RecordVoiceRecorderService(),
        transcriptionService =
            transcriptionService ?? VoiceTranscriptionService(),
        ttsService = ttsService ?? FlutterVoiceTtsService(),
        overlayService = overlayService ?? MethodChannelSystemOverlayService(),
        _realtimeSttFactory =
            realtimeSttFactory ?? createElevenLabsRealtimeSttSession {
    this.ttsService.setHandlers(
      onComplete: _handleTtsDone,
      onError: _handleTtsDone,
    );
    this.overlayService.setOnOpenChatRequested(_handleOpenChatFromOverlay);
  }

  AiConfig config;
  final GeminiClientService geminiClient;
  final AiActionExecutor executor;
  final VoiceRecorderService voiceRecorder;
  final VoiceTranscriptionService transcriptionService;
  final VoiceTtsService ttsService;
  final SystemOverlayService overlayService;
  final RealtimeSttSession Function() _realtimeSttFactory;
  final SprintRebalanceUseCase rebalanceUseCase;
  final ProactiveCheckinUseCase checkinUseCase;
  final ErpContextBuilder contextBuilder;

  AiRepository? _repo;
  ErpStore? _erpStore;
  Timer? _recordTimer;
  DateTime? _lastLevelEmit;
  RealtimeSttSession? _activeRealtimeStt;
  bool _realtimeConnected = false;

  List<AiChatMessage> messages = const [];
  List<AiSelfTask> selfTasks = const [];
  List<AiMemory> memories = const [];
  final Map<String, List<String>> learnedNotesByMessageId = {};
  final Map<String, ProjectIntakePrefill> projectIntakeFormsByMessageId = {};
  bool isThinking = false;
  bool isApplyingPlan = false;
  bool isReflecting = false;
  bool isChatOpen = false;
  bool isChatOnlyMode = false;
  bool isVoiceOrbMode = false;
  bool isBubbleHidden = false;
  bool hasOverlayPermission = false;
  bool _pendingOpenChat = false;
  String? latestProactivePreview;
  bool isRecordingVoice = false;
  bool isTranscribingVoice = false;
  Duration recordingDuration = Duration.zero;
  final StreamController<String> _liveTranscriptBroadcast =
      StreamController<String>.broadcast();
  Stream<String> get liveTranscriptStream => _liveTranscriptBroadcast.stream;
  final ValueNotifier<String> liveTranscriptNotifier = ValueNotifier<String>('');
  final ValueNotifier<double> voiceLevelNotifier = ValueNotifier<double>(0.0);

  double get voiceLevel => voiceLevelNotifier.value;
  set voiceLevel(double value) => voiceLevelNotifier.value = value;

  String get liveTranscript => liveTranscriptNotifier.value;
  set liveTranscript(String value) {
    liveTranscriptNotifier.value = value;
    if (!_liveTranscriptBroadcast.isClosed) {
      _liveTranscriptBroadcast.add(value);
    }
  }

  String? voiceError;
  String? speakingMessageId;
  String? error;
  int _userMessagesSinceReflection = 0;

  List<String> get knownClientNames =>
      _erpStore?.clients.map((c) => c.client.name).toList() ?? const [];

  String get defaultCurrency => _erpStore?.settings.defaultCurrency ?? 'USD';

  int get unreadCount => messages.where((m) => !m.isUser && !m.isRead).length;
  int get pendingSelfTaskCount => selfTasks.where((t) => t.isPending).length;
  int get memoryCount => memories.length;

  AiChatMessage? get latestPendingApprovalMessage {
    for (final m in messages.reversed) {
      if (m.actionPlan != null && m.actionPlan!.isPending) return m;
    }
    return null;
  }

  AiChatMessage? get latestAssistantMessage {
    for (final m in messages.reversed) {
      if (!m.isUser) return m;
    }
    return null;
  }

  Future<void> loadConfig() async {
    config = await AiConfig.load();
    notifyListeners();
  }

  Future<void> attach({
    required DatabaseService db,
    required ErpStore erpStore,
  }) async {
    _repo = AiRepository(db);
    _erpStore = erpStore;
    await loadConfig();
    await overlayService.setAlwaysOnEnabled(config.alwaysOnOverlayEnabled);
    await refreshOverlayPermission();
    await refresh();
    await runProactiveCheckin();
    await syncBackgroundCheckinAlarms();
    final shouldOpen =
        _pendingOpenChat || await overlayService.consumePendingOpenChat();
    if (shouldOpen) {
      _pendingOpenChat = false;
      openChatOnlyFromOverlay();
    }
  }

  void detach() {
    _repo = null;
    _erpStore = null;
    isChatOpen = false;
    notifyListeners();
  }

  Future<void> refresh() async {
    final repo = _repo;
    if (repo == null) return;
    try {
      final results = await Future.wait([
        repo.getRecentMessages(limit: 80),
        repo.getSelfTasks(),
        repo.getMemories(limit: 60),
      ]);
      messages = results[0] as List<AiChatMessage>;
      selfTasks = results[1] as List<AiSelfTask>;
      memories = results[2] as List<AiMemory>;
      await syncBackgroundCheckinAlarms();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  void toggleChat([bool? forceOpen]) {
    final next = forceOpen ?? !isChatOpen;
    if (next == isChatOpen) return;
    isChatOpen = next;
    if (isChatOpen) {
      isBubbleHidden = false;
      latestProactivePreview = null;
      if (unreadCount > 0) {
        messages = messages.map((m) => m.copyWith(isRead: true)).toList();
        _repo?.markAllMessagesRead();
      }
    } else if (isVoiceOrbMode) {
      isVoiceOrbMode = false;
      unawaited(cancelVoiceRecording());
      unawaited(stopSpeaking());
    }
    notifyListeners();
  }

  void enterVoiceOrbMode() {
    isVoiceOrbMode = true;
    isChatOpen = true;
    isBubbleHidden = false;
    latestProactivePreview = null;
    voiceError = null;
    if (unreadCount > 0) {
      messages = messages.map((m) => m.copyWith(isRead: true)).toList();
      _repo?.markAllMessagesRead();
    }
    notifyListeners();
  }

  void exitVoiceOrbMode() {
    if (!isVoiceOrbMode) return;
    isVoiceOrbMode = false;
    unawaited(cancelVoiceRecording());
    unawaited(stopSpeaking());
    notifyListeners();
  }

  Future<void> speakPlainText(
    String text, {
    String id = '_voice_orb_tts',
  }) async {
    final clean = cleanAiReplyText(text);
    if (clean.isEmpty) return;
    speakingMessageId = id;
    notifyListeners();
    await ttsService.speak(
      clean,
      engine: config.ttsEngine,
      elevenLabsApiKey: config.elevenLabsApiKey,
      voiceId: config.elevenLabsVoiceId,
    );
  }

  Future<bool> handleVoiceOrbTranscript(String rawTranscript) async {
    final text = rawTranscript.trim();
    if (text.isEmpty) return false;

    final pending = latestPendingApprovalMessage;
    if (pending != null) {
      final cmd = detectVoiceApprovalCommand(text);
      if (cmd == VoiceApprovalCommand.approve) {
        await approveActionPlan(pending.id);
        unawaited(speakPlainText('Done, Boss. Your changes are applied.'));
        return true;
      }
      if (cmd == VoiceApprovalCommand.reject) {
        await rejectActionPlan(pending.id);
        unawaited(speakPlainText('Cancelled, Boss. No changes made.'));
        return true;
      }
    }

    await sendUserMessage(text, voiceMode: true);
    return true;
  }

  Future<void> sendUserMessage(
    String rawText, {
    bool voiceMode = false,
  }) async {
    final text = rawText.trim();
    if (text.isEmpty || isThinking) return;
    final repo = _repo;
    final erp = _erpStore;
    if (repo == null || erp == null) return;

    error = null;
    isThinking = true;

    // Optimistic user bubble renders immediately (0ms perceived latency)
    // while Neon DB write runs in parallel with Gemini.
    final tempUserId = 'tmp_u_${DateTime.now().microsecondsSinceEpoch}';
    final optimisticUserMsg = AiChatMessage(
      id: tempUserId,
      role: 'user',
      content: text,
      isRead: true,
      createdAt: DateTime.now(),
    );
    final historyBeforeTurn = List<AiChatMessage>.from(messages);
    messages = [...messages, optimisticUserMsg];
    notifyListeners();

    Future<AiChatMessage>? userInsertFuture;
    try {
      userInsertFuture = repo.insertMessage(
        role: 'user',
        content: text,
        isRead: true,
      );
      // Replace optimistic user message with persisted row as soon as DB finishes.
      unawaited(
        userInsertFuture.then((saved) {
          messages = [
            for (final m in messages)
              if (m.id == tempUserId) saved else m,
          ];
        }).catchError((_) {}),
      );

      if (!config.hasApiKey) {
        final reply = await repo.insertMessage(
          role: 'assistant',
          content:
              'Boss, I need your Gemini API key to think and manage your ERP! '
              'Open **Settings → AI Personal Manager (Gemini)** or add `GEMINI_API_KEY=...` to your `.env` file.',
          isRead: isChatOpen,
        );
        messages = [...messages, reply];
        try {
          await userInsertFuture;
        } catch (_) {}
        return;
      }

      final ctx = contextBuilder.build(
        now: DateTime.now(),
        settings: erp.settings,
        clients: erp.clients,
        projects: erp.projects,
        projectFinancials: erp.projectFinancials,
        sprints: erp.sprints,
        teamMembers: erp.teamMembers,
        infraAssets: erp.infraAssets,
        alerts: erp.alerts,
        selfTasks: selfTasks,
        memories: memories,
        extraCosts: erp.extraCosts,
        expenses: erp.expenses,
        incomes: erp.incomes,
        notes: erp.notes,
        noteFolders: erp.noteFolders,
      );

      final result = await geminiClient.sendTurn(
        apiKey: config.apiKey!,
        model: config.model,
        erpContext: ctx,
        history: historyBeforeTurn,
        userMessage: text,
        voiceMode: voiceMode,
      );

      // Start speaking immediately before waiting on Neon DB writes.
      final shouldAutoSpeak = (voiceMode && isVoiceOrbMode) ||
          (config.autoSpeakReplies && isChatOpen);
      String? provisionalTtsId;
      if (shouldAutoSpeak && result.text.trim().isNotEmpty) {
        provisionalTtsId = 'tts_${DateTime.now().microsecondsSinceEpoch}';
        unawaited(speakPlainText(result.text, id: provisionalTtsId));
      }

      AiActionPlan? plan;
      if (result.proposedActions.isNotEmpty) {
        final enriched = result.proposedActions
            .map((a) => _enrichRebalancePreview(a, erp))
            .toList();
        plan = AiActionPlan(actions: enriched);
      }

      final assistantMsg = await repo.insertMessage(
        role: 'assistant',
        content: result.text,
        isRead: isChatOpen,
        actionPlan: plan,
        proposal: result.proposal,
        quickReplies: result.quickReplies,
      );
      if (provisionalTtsId != null && speakingMessageId == provisionalTtsId) {
        speakingMessageId = assistantMsg.id;
      }
      if (result.projectIntakeForm != null) {
        projectIntakeFormsByMessageId[assistantMsg.id] =
            result.projectIntakeForm!;
      }
      try {
        await userInsertFuture;
      } catch (_) {}
      messages = [...messages, assistantMsg];

      // Persist silent memory observations in the background so replies never stall.
      if (result.memoryUpdates.isNotEmpty) {
        unawaited(
          _applyMemoryUpdates(repo, result.memoryUpdates).then((notes) {
            if (notes.isNotEmpty) {
              learnedNotesByMessageId[assistantMsg.id] = notes;
              notifyListeners();
            }
          }),
        );
      }

      _userMessagesSinceReflection++;
      if (_userMessagesSinceReflection >= 6) {
        _userMessagesSinceReflection = 0;
        unawaited(reflectNow(silent: true));
      }
    } catch (e) {
      error = e.toString();
      if (userInsertFuture != null) {
        try {
          await userInsertFuture;
        } catch (_) {}
      }
      final repo2 = _repo;
      if (repo2 != null) {
        final errMsg = await repo2.insertMessage(
          role: 'assistant',
          content: 'Sorry Boss, I ran into an issue: $e',
          isRead: isChatOpen,
        );
        messages = [...messages, errMsg];
      }
    } finally {
      isThinking = false;
      notifyListeners();
    }
  }

  AiProposedAction _enrichRebalancePreview(
    AiProposedAction action,
    ErpStore erp,
  ) {
    if (action.type != AiActionType.rebalanceSprintTimeline) return action;
    final sid = action.payload['sprint_id']?.toString();
    final target = erp.sprints.where((s) => s.id == sid).firstOrNull;
    if (target == null) return action;
    final proj =
        erp.projects.where((p) => p.id == target.projectId).firstOrNull;
    if (proj == null) return action;
    final extraDays = parseDbInt(action.payload['extra_days'], 2).clamp(1, 365);

    final rawMode = action.payload['mode']?.toString();
    final mode = rawMode != null && rawMode.isNotEmpty
        ? RebalanceMode.fromDb(rawMode)
        : rebalanceUseCase.recommendMode(
            project: proj,
            allSprints: erp.sprints,
            targetSprint: target,
            extraDays: extraDays,
          );

    final preview = rebalanceUseCase.calculate(
      project: proj,
      allSprints: erp.sprints,
      targetSprint: target,
      extraDays: extraDays,
      mode: mode,
    );

    final updatedPayload = Map<String, dynamic>.from(action.payload)
      ..['mode'] = mode.dbValue
      ..['extra_days'] = extraDays;

    return action.copyWith(
      title: 'Rebalance +${extraDays}d on ${target.title} (${mode.label})',
      details: preview.toPreviewLines(),
      payload: updatedPayload,
    );
  }

  void toggleActionSelection(String messageId, String actionId, bool selected) {
    messages = messages.map((msg) {
      if (msg.id != messageId || msg.actionPlan == null) return msg;
      final updatedActions = msg.actionPlan!.actions
          .map((a) => a.id == actionId ? a.copyWith(selected: selected) : a)
          .toList();
      return msg.copyWith(
        actionPlan: msg.actionPlan!.copyWith(actions: updatedActions),
      );
    }).toList();
    notifyListeners();
  }

  void switchRebalanceMode(
    String messageId,
    String actionId,
    RebalanceMode mode,
  ) {
    final erp = _erpStore;
    if (erp == null) return;
    messages = messages.map((msg) {
      if (msg.id != messageId || msg.actionPlan == null) return msg;
      final updatedActions = msg.actionPlan!.actions.map((a) {
        if (a.id != actionId ||
            a.type != AiActionType.rebalanceSprintTimeline) {
          return a;
        }
        final nextPayload = Map<String, dynamic>.from(a.payload)
          ..['mode'] = mode.dbValue;
        return _enrichRebalancePreview(a.copyWith(payload: nextPayload), erp);
      }).toList();
      return msg.copyWith(
        actionPlan: msg.actionPlan!.copyWith(actions: updatedActions),
      );
    }).toList();
    notifyListeners();
  }

  Future<void> approveActionPlan(String messageId) async {
    final repo = _repo;
    final erp = _erpStore;
    if (repo == null || erp == null || isApplyingPlan) return;

    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final msg = messages[idx];
    final plan = msg.actionPlan;
    if (plan == null || !plan.isPending) return;

    final selected = plan.actions.where((a) => a.selected).toList();
    if (selected.isEmpty) {
      await rejectActionPlan(messageId);
      return;
    }

    isApplyingPlan = true;
    notifyListeners();

    try {
      final receipt = await executor.executeSelected(
        store: erp,
        aiRepo: repo,
        actions: plan.actions,
      );

      final nextStatus = receipt.failedCount == 0
          ? ActionPlanStatus.applied
          : (receipt.appliedCount > 0
              ? ActionPlanStatus.partiallyApplied
              : ActionPlanStatus.pending);

      final updatedPlan = plan.copyWith(
        status: nextStatus,
        appliedNote: receipt.lines.join('\n'),
      );
      await repo.updateActionPlan(messageId, updatedPlan);

      messages = [
        for (final m in messages)
          if (m.id == messageId) m.copyWith(actionPlan: updatedPlan) else m,
      ];

      await erp.refreshAll(silent: true);
      selfTasks = await repo.getSelfTasks();
      await syncBackgroundCheckinAlarms();

      final receiptMsg = await repo.insertMessage(
        role: 'assistant',
        content: receipt.failedCount == 0
            ? 'Done, Boss! Applied ${receipt.appliedCount} change${receipt.appliedCount == 1 ? '' : 's'}:\n${receipt.lines.join('\n')}'
            : 'Boss, finished with ${receipt.appliedCount} applied and ${receipt.failedCount} failed:\n${receipt.lines.join('\n')}',
        isRead: isChatOpen,
      );
      messages = [...messages, receiptMsg];
    } finally {
      isApplyingPlan = false;
      notifyListeners();
    }
  }

  Future<void> rejectActionPlan(String messageId) async {
    final repo = _repo;
    if (repo == null) return;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final plan = messages[idx].actionPlan;
    if (plan == null) return;

    final rejected = plan.copyWith(
      status: ActionPlanStatus.rejected,
      appliedNote: 'Rejected by Boss — no changes were made.',
    );
    await repo.updateActionPlan(messageId, rejected);
    messages = [
      for (final m in messages)
        if (m.id == messageId) m.copyWith(actionPlan: rejected) else m,
    ];
    notifyListeners();
  }

  Future<void> runProactiveCheckin({bool manual = false}) async {
    if (!config.proactiveEnabled && !manual) return;
    final repo = _repo;
    final erp = _erpStore;
    if (repo == null || erp == null) return;

    try {
      final existingKeys = await repo.getExistingDedupeKeys();
      final candidates = checkinUseCase.findDueCheckins(
        now: DateTime.now(),
        projects: erp.projects,
        sprints: erp.sprints,
        payments: erp.payments,
        infraAssets: erp.infraAssets,
        selfTasks: selfTasks,
        existingDedupeKeys: existingKeys,
      );

      if (candidates.isEmpty) {
        if (manual) {
          final okMsg = await repo.insertMessage(
            role: 'assistant',
            content:
                'Just checked everything, Boss! All sprints, payments, domains, and scheduled tasks are looking clean right now.',
            isProactive: true,
            isRead: isChatOpen,
          );
          messages = [...messages, okMsg];
          notifyListeners();
        }
        return;
      }

      for (final c in candidates.take(4)) {
        final msg = await repo.insertMessage(
          role: 'assistant',
          content: c.content,
          isProactive: true,
          isRead: isChatOpen,
          quickReplies: c.quickReplies,
          relatedProjectId: c.relatedProjectId,
        );
        messages = [...messages, msg];

        if (c.dueSelfTask != null) {
          await repo.markSelfTaskTriggered(c.dueSelfTask!);
        } else {
          // Record dedupe marker so this check-in isn't repeated.
          await repo.createSelfTask(
            title: 'Auto Check-In Sent',
            promptContext: c.content,
            triggerAt: DateTime.now(),
            status: 'completed',
            projectId: c.relatedProjectId,
            dedupeKey: c.dedupeKey,
          );
        }
      }

      selfTasks = await repo.getSelfTasks();
      isBubbleHidden = false;
      latestProactivePreview = cleanAiReplyText(candidates.first.content);
      await syncBackgroundCheckinAlarms();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> completeSelfTask(String id) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.updateSelfTaskStatus(id, 'completed');
    selfTasks = await repo.getSelfTasks();
    notifyListeners();
  }

  Future<void> deleteSelfTask(String id) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.deleteSelfTask(id);
    selfTasks = await repo.getSelfTasks();
    notifyListeners();
  }

  Future<void> clearChatHistory() async {
    final repo = _repo;
    if (repo == null) return;
    await repo.clearHistory();
    messages = const [];
    learnedNotesByMessageId.clear();
    projectIntakeFormsByMessageId.clear();
    notifyListeners();
  }

  Future<List<String>> _applyMemoryUpdates(
    AiRepository repo,
    List<AiMemoryUpdate> updates,
  ) async {
    final notes = <String>[];
    for (final u in updates) {
      try {
        if (u.isForget) {
          await repo.deleteMemoryByKey(u.memoryKey);
          notes.add('Forgot ${u.memoryKey.replaceAll('_', ' ')}');
        } else if (u.content.trim().isNotEmpty) {
          await repo.upsertMemory(
            category: u.category,
            memoryKey: u.memoryKey,
            content: u.content,
            confidence: u.confidence,
            source: 'observed',
          );
          final shortText = u.content.trim();
          notes.add(
            shortText.length > 60
                ? '${shortText.substring(0, 57)}...'
                : shortText,
          );
        }
      } catch (_) {}
    }
    try {
      memories = await repo.getMemories(limit: 60);
    } catch (_) {}
    return notes;
  }

  Future<int> reflectNow({bool silent = false}) async {
    final repo = _repo;
    if (repo == null || isReflecting || !config.hasApiKey) return 0;
    if (messages.isEmpty) return 0;

    isReflecting = true;
    if (!silent) error = null;
    notifyListeners();

    try {
      final updates = await geminiClient.reflectOnConversation(
        apiKey: config.apiKey!,
        model: config.model,
        history: messages,
        existingMemories: memories,
      );
      if (updates.isEmpty) return 0;
      for (final u in updates) {
        if (u.isForget) {
          await repo.deleteMemoryByKey(u.memoryKey);
        } else if (u.content.trim().isNotEmpty) {
          await repo.upsertMemory(
            category: u.category,
            memoryKey: u.memoryKey,
            content: u.content,
            confidence: u.confidence,
            source: 'reflected',
          );
        }
      }
      memories = await repo.getMemories(limit: 60);
      return updates.length;
    } catch (e) {
      if (!silent) error = e.toString();
      return 0;
    } finally {
      isReflecting = false;
      notifyListeners();
    }
  }

  Future<void> addManualMemory({
    required AiMemoryCategory category,
    required String content,
  }) async {
    final repo = _repo;
    final trimmed = content.trim();
    if (repo == null || trimmed.isEmpty) return;
    final keySeed = trimmed.split(RegExp(r'\s+')).take(6).join('_');
    final key = AiRepository.normalizeMemoryKey('${category.dbValue}_$keySeed');
    await repo.upsertMemory(
      category: category,
      memoryKey: key,
      content: trimmed,
      confidence: 1.0,
      isPinned: true,
      source: 'manual',
    );
    memories = await repo.getMemories(limit: 60);
    notifyListeners();
  }

  Future<void> toggleMemoryPin(String id, bool isPinned) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.toggleMemoryPin(id, isPinned);
    memories = await repo.getMemories(limit: 60);
    notifyListeners();
  }

  Future<void> deleteMemory(String id) async {
    final repo = _repo;
    if (repo == null) return;
    await repo.deleteMemory(id);
    memories = await repo.getMemories(limit: 60);
    notifyListeners();
  }

  // --- Voice-to-Text (STT) & Free Native TTS ---

  void _handleTtsDone() {
    if (speakingMessageId == null) return;
    speakingMessageId = null;
    notifyListeners();
  }

  void clearVoiceError() {
    if (voiceError == null) return;
    voiceError = null;
    notifyListeners();
  }

  List<String> _buildVocabularyHints() {
    final erp = _erpStore;
    if (erp == null) return const [];
    return [
      ...erp.projects.map((p) => p.title),
      ...erp.clients.map((c) => c.client.name),
      ...erp.teamMembers.map((m) => m.name),
    ];
  }

  Future<bool> startVoiceRecording() async {
    if (isRecordingVoice || isTranscribingVoice) return false;
    voiceError = null;
    await stopSpeaking();

    try {
      final permitted = await voiceRecorder.hasPermission();
      if (!permitted) {
        voiceError = 'Microphone permission is required for voice input.';
        notifyListeners();
        return false;
      }

      recordingDuration = Duration.zero;
      voiceLevel = 0.0;
      liveTranscript = '';
      _lastLevelEmit = null;
      _realtimeConnected = false;

      // Start ElevenLabs Realtime WebSocket in parallel so mic opens with zero delay.
      if (config.voiceEngine == VoiceEngine.elevenLabsScribe &&
          config.hasElevenLabsKey) {
        final session = _realtimeSttFactory();
        _activeRealtimeStt = session;
        unawaited(
          session
              .connect(
                apiKey: config.elevenLabsApiKey!,
                onPartial: (text) {
                  if (!isRecordingVoice) return;
                  liveTranscript = text;
                },
                onCommitted: (text) {
                  if (!isRecordingVoice) return;
                  liveTranscript = text;
                },
              )
              .then((ok) {
            if (identical(_activeRealtimeStt, session)) {
              _realtimeConnected = ok;
            }
          }),
        );
      } else {
        _activeRealtimeStt = null;
      }

      await voiceRecorder.start(
        onLevel: (level) {
          final now = DateTime.now();
          if (_lastLevelEmit != null &&
              now.difference(_lastLevelEmit!).inMilliseconds < 50) {
            return;
          }
          _lastLevelEmit = now;
          if (isRecordingVoice) voiceLevel = level;
        },
        onPcmChunk: (chunk) {
          _activeRealtimeStt?.sendPcmChunk(chunk);
        },
      );

      isRecordingVoice = true;
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        recordingDuration += const Duration(seconds: 1);
        notifyListeners();
      });
      notifyListeners();
      return true;
    } catch (e) {
      voiceError = 'Could not start microphone: $e';
      isRecordingVoice = false;
      notifyListeners();
      return false;
    }
  }

  Future<String?> stopAndTranscribeVoice() async {
    if (!isRecordingVoice) return null;
    _recordTimer?.cancel();
    _recordTimer = null;
    isRecordingVoice = false;
    isTranscribingVoice = true;
    voiceLevel = 0.0;
    voiceError = null;
    notifyListeners();

    final rtSession = _activeRealtimeStt;
    final wasRtConnected = _realtimeConnected;
    _activeRealtimeStt = null;
    _realtimeConnected = false;

    try {
      // Stop recorder concurrently with committing the realtime WebSocket stream.
      final wavFuture = voiceRecorder.stopAndBuildWav();

      // Fast path: ElevenLabs Realtime WebSocket already transcribed while speaking.
      if (rtSession != null && wasRtConnected) {
        try {
          final rtText = (await rtSession.commitAndClose())?.trim() ?? '';
          if (rtText.isNotEmpty) {
            // Drain recorder stop silently without unhandled future errors.
            unawaited(wavFuture.then((_) {}, onError: (_) {}));
            return cleanAiReplyText(rtText);
          }
        } catch (_) {}
        // If realtime returned empty, fall through cleanly to batch Scribe v2.
      } else if (rtSession != null) {
        unawaited(rtSession.cancel());
      }

      final wavBytes = await wavFuture;
      if (wavBytes == null || wavBytes.isEmpty) {
        voiceError = 'No speech detected. Try speaking a bit longer.';
        return null;
      }

      final transcript = await transcriptionService.transcribe(
        engine: config.voiceEngine,
        wavBytes: wavBytes,
        geminiApiKey: config.apiKey,
        geminiModel: config.model,
        deepgramApiKey: config.deepgramApiKey,
        elevenLabsApiKey: config.elevenLabsApiKey,
        vocabularyHints: _buildVocabularyHints(),
      );
      final cleaned = transcript.trim();
      if (cleaned.isEmpty) {
        voiceError = 'Could not hear clear speech. Please try again.';
        return null;
      }
      return cleaned;
    } catch (e) {
      voiceError = e.toString();
      return null;
    } finally {
      // Always clear transcribing loader regardless of exit path (realtime, batch, error).
      isTranscribingVoice = false;
      liveTranscript = '';
      voiceLevel = 0.0;
      recordingDuration = Duration.zero;
      notifyListeners();
    }
  }

  Future<void> cancelVoiceRecording() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    final rt = _activeRealtimeStt;
    _activeRealtimeStt = null;
    _realtimeConnected = false;
    if (rt != null) unawaited(rt.cancel());
    await voiceRecorder.cancel();
    isRecordingVoice = false;
    isTranscribingVoice = false;
    liveTranscript = '';
    recordingDuration = Duration.zero;
    voiceLevel = 0.0;
    voiceError = null;
    notifyListeners();
  }

  Future<void> toggleSpeakMessage(AiChatMessage msg) async {
    if (speakingMessageId == msg.id) {
      await stopSpeaking();
      return;
    }
    final clean = cleanAiReplyText(msg.content);
    if (clean.isEmpty) return;
    speakingMessageId = msg.id;
    notifyListeners();
    await ttsService.speak(
      clean,
      engine: config.ttsEngine,
      elevenLabsApiKey: config.elevenLabsApiKey,
      voiceId: config.elevenLabsVoiceId,
    );
  }

  Future<void> stopSpeaking() async {
    if (speakingMessageId != null) {
      speakingMessageId = null;
      notifyListeners();
    }
    await ttsService.stop();
  }

  // --- Always-On Messenger Bubble & Drag-to-Dismiss ---

  void _handleOpenChatFromOverlay() {
    if (_erpStore == null || _repo == null) {
      _pendingOpenChat = true;
      isChatOnlyMode = true;
      notifyListeners();
      return;
    }
    openChatOnlyFromOverlay();
  }

  void openChatOnlyFromOverlay() {
    isChatOnlyMode = true;
    isBubbleHidden = false;
    isChatOpen = true;
    latestProactivePreview = null;
    if (unreadCount > 0) {
      messages = messages.map((m) => m.copyWith(isRead: true)).toList();
      _repo?.markAllMessagesRead();
    }
    notifyListeners();
  }

  void exitChatOnlyToFullErp() {
    isChatOnlyMode = false;
    isChatOpen = false;
    notifyListeners();
  }

  Future<void> minimizeFromChatOnly() async {
    if (overlayService.isSupported) {
      isBubbleHidden = false;
      notifyListeners();
      final minimized = await overlayService.minimizeToBubble();
      if (!minimized) {
        exitChatOnlyToFullErp();
      }
      return;
    }
    exitChatOnlyToFullErp();
  }

  Future<void> submitProjectIntakeForm({
    String? messageId,
    required ProjectIntakePrefill filled,
  }) async {
    if (messageId != null) {
      projectIntakeFormsByMessageId[messageId] = filled.copyWith(
        submitted: true,
      );
      notifyListeners();
    }

    final b = StringBuffer();
    b.writeln('Please create this new project using these details:');
    b.writeln('• Project Name: ${filled.title.trim()}');
    if (filled.clientName.trim().isNotEmpty) {
      b.writeln('• Client: ${filled.clientName.trim()}');
    }
    b.writeln('• Project Type: ${filled.projectType}');
    if (filled.budget != null && filled.budget! > 0) {
      final rounded = filled.budget == filled.budget!.roundToDouble()
          ? filled.budget!.toStringAsFixed(0)
          : filled.budget!.toStringAsFixed(2);
      b.writeln('• Budget: ${filled.currency} $rounded');
    }
    if ((filled.startDate ?? '').isNotEmpty &&
        (filled.endDate ?? '').isNotEmpty) {
      b.writeln('• Timeline: ${filled.startDate} to ${filled.endDate}');
    }
    b.writeln(
      filled.sprintCount > 0
          ? '• Sprints: Create ${filled.sprintCount} well-structured sprints with realistic deliverable goals.'
          : '• Sprints: None for now.',
    );
    if (filled.requirements.trim().isNotEmpty) {
      b.writeln('• Requirements: ${filled.requirements.trim()}');
    }
    b.write(
      '\nPrepare the approval card with the client (if new), project, and sprints.',
    );
    await sendUserMessage(b.toString());
  }

  void dismissInAppBubble() {
    isBubbleHidden = true;
    isChatOpen = false;
    latestProactivePreview = null;
    notifyListeners();
  }

  void restoreBubbleAndOpenChat() {
    isBubbleHidden = false;
    if (!isChatOpen) {
      toggleChat(true);
    } else {
      notifyListeners();
    }
  }

  Future<void> refreshOverlayPermission() async {
    hasOverlayPermission = await overlayService.hasOverlayPermission();
    notifyListeners();
  }

  Future<void> requestOverlayPermission() async {
    await overlayService.requestOverlayPermission();
  }

  Future<void> setAlwaysOnOverlayEnabled(bool enabled) async {
    await config.saveAlwaysOnOverlayEnabled(enabled);
    await overlayService.setAlwaysOnEnabled(enabled);
    if (!enabled) {
      await overlayService.hideOverlay();
    }
    notifyListeners();
  }

  Future<bool> testOverlayBubblePopUp() async {
    final granted = await overlayService.hasOverlayPermission();
    hasOverlayPermission = granted;
    notifyListeners();
    if (!granted) return false;
    return overlayService.showOverlay(
      unreadCount: unreadCount > 0 ? unreadCount : 1,
      previewText: 'Hey Boss! Messenger bubble & tone are working.',
      playTone: true,
    );
  }

  Future<void> onAppLifecycleChanged(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (overlayService.isSupported &&
          config.alwaysOnOverlayEnabled &&
          hasOverlayPermission &&
          (!isBubbleHidden || isChatOnlyMode)) {
        await overlayService.showOverlay(
          unreadCount: unreadCount,
          previewText: '',
          playTone: false,
        );
      }
      return;
    }

    if (state == AppLifecycleState.resumed) {
      await overlayService.hideOverlay();
      await refreshOverlayPermission();
      final shouldOpen = await overlayService.consumePendingOpenChat();
      if (shouldOpen) {
        _handleOpenChatFromOverlay();
      }
    }
  }

  Future<void> syncBackgroundCheckinAlarms() async {
    final erp = _erpStore;
    if (erp == null || !overlayService.isSupported) return;

    final now = DateTime.now();
    final alerts = <ScheduledAiBubbleAlert>[];

    void addAlert({
      required String key,
      required DateTime at,
      required String title,
      required String message,
    }) {
      if (!at.isAfter(now.add(const Duration(seconds: 10)))) return;
      alerts.add(
        ScheduledAiBubbleAlert(
          id: NotificationSchedulePlanner.stableId('bubble:$key'),
          triggerAt: at,
          title: title,
          message: message,
        ),
      );
    }

    // 1. AI self-scheduled tasks
    for (final t in selfTasks.where((t) => t.isPending)) {
      addAlert(
        key: 'task:${t.id}:${t.triggerAt.millisecondsSinceEpoch}',
        at: t.triggerAt,
        title: 'AI Check-In: ${t.title}',
        message: 'Hey Boss! Quick check-in: ${t.title}. ${t.promptContext}',
      );
    }

    // 2. Active sprints (2d before, 1d before, due day at 9:00 AM)
    final projById = {for (final p in erp.projects) p.id: p};
    for (final s in erp.sprints.where((s) => !s.isCompleted)) {
      final p = projById[s.projectId];
      if (p != null && p.isFinished) continue;
      final pName = s.projectTitle ?? p?.title ?? 'your project';
      for (final d in const [2, 1, 0]) {
        final day = addCalendarDays(dateOnly(s.currentEndDate), -d);
        final at = DateTime(day.year, day.month, day.day, 9, 0);
        final msg = d == 0
            ? 'Hey Boss! ${s.title} for $pName is due today. Are we shipping or adding extra days?'
            : d == 1
                ? 'Heads up Boss — ${s.title} for $pName ends tomorrow (24h left). On track?'
                : 'Hey Boss! ${s.title} for $pName wraps up in 2 days. How is work going?';
        addAlert(
          key: 'sprint:${s.id}:${formatSqlDate(s.currentEndDate)}:$d',
          at: at,
          title: 'AI Chief of Staff • $pName',
          message: msg,
        );
      }
    }

    // 3. Planned client payments (1d before & due day at 9:00 AM)
    for (final pay in erp.payments
        .where((p) => p.status == PaymentStatus.planned && p.dueDate != null)) {
      final pName = pay.projectTitle ?? projById[pay.projectId]?.title ?? 'client';
      for (final d in const [1, 0]) {
        final day = addCalendarDays(dateOnly(pay.dueDate!), -d);
        final at = DateTime(day.year, day.month, day.day, 9, 0);
        final when = d == 0 ? 'today' : 'tomorrow';
        addAlert(
          key: 'pay:${pay.id}:${formatSqlDate(pay.dueDate!)}:$d',
          at: at,
          title: 'Payment Check-In',
          message:
              'Boss, "${pay.label}" for $pName is due $when. Want me to remind the client?',
        );
      }
    }

    // 4. Expiring active domains/hosting (7d, 1d, due day at 9:00 AM)
    for (final asset in erp.infraAssets.where((a) => a.status == InfraStatus.active)) {
      for (final d in const [7, 1, 0]) {
        final day = addCalendarDays(dateOnly(asset.renewalDate), -d);
        final at = DateTime(day.year, day.month, day.day, 9, 0);
        final when = d == 0 ? 'today' : (d == 1 ? 'tomorrow' : 'in 7 days');
        addAlert(
          key: 'infra:${asset.id}:${formatSqlDate(asset.renewalDate)}:$d',
          at: at,
          title: 'Renewal Alert: ${asset.name}',
          message:
              'Boss, ${asset.name} (${asset.provider}) renews $when. Let me know when handled!',
        );
      }
    }

    alerts.sort((a, b) => a.triggerAt.compareTo(b.triggerAt));
    await overlayService.scheduleAiCheckins(alerts.take(25).toList());
  }

  Future<bool> saveTextToNotes({
    String? title,
    required String content,
  }) async {
    final erp = _erpStore;
    if (erp == null) return false;
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    try {
      await erp.noteRepo.createNote(
        title: title?.trim() ?? '',
        content: trimmed,
        tags: const ['chat'],
      );
      await erp.refreshAll(silent: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    final rt = _activeRealtimeStt;
    _activeRealtimeStt = null;
    if (rt != null) unawaited(rt.cancel());
    _liveTranscriptBroadcast.close();
    liveTranscriptNotifier.dispose();
    voiceLevelNotifier.dispose();
    voiceRecorder.dispose();
    ttsService.dispose();
    super.dispose();
  }
}
