import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_erp/core/config/ai_config.dart';
import 'package:my_erp/data/services/elevenlabs_realtime_stt.dart';
import 'package:my_erp/data/services/system_overlay_service.dart';
import 'package:my_erp/data/services/voice_recorder_service.dart';
import 'package:my_erp/data/services/voice_transcription_service.dart';
import 'package:my_erp/data/services/voice_tts_service.dart';
import 'package:my_erp/domain/models/ai_models.dart';
import 'package:my_erp/ui/core/ai_manager_store.dart';
import 'package:my_erp/ui/core/theme/app_theme.dart';
import 'package:my_erp/ui/features/ai_manager/action_plan_card.dart';
import 'package:my_erp/ui/features/ai_manager/ai_chat_sheet.dart';
import 'package:my_erp/ui/features/ai_manager/ai_live_orb.dart';
import 'package:my_erp/ui/features/ai_manager/ai_voice_orb_view.dart';
import 'package:my_erp/ui/features/ai_manager/floating_chat_bubble.dart';
import 'package:my_erp/ui/features/ai_manager/proposal_preview_card.dart';

class _TestVoiceApprovalStore extends AiManagerStore {
  _TestVoiceApprovalStore({super.ttsService});

  String? approvedMessageId;
  String? rejectedMessageId;

  @override
  Future<void> approveActionPlan(String messageId) async {
    approvedMessageId = messageId;
  }

  @override
  Future<void> rejectActionPlan(String messageId) async {
    rejectedMessageId = messageId;
  }
}

class _FakeRealtimeStt implements RealtimeSttSession {
  void Function(String)? onPartialCb;
  void Function(String)? onCommittedCb;
  String committedResult = 'Push Sprint 1 by two days';

  @override
  Future<bool> connect({
    required String apiKey,
    required void Function(String partial) onPartial,
    required void Function(String committed) onCommitted,
  }) async {
    onPartialCb = onPartial;
    onCommittedCb = onCommitted;
    return true;
  }

  @override
  void sendPcmChunk(Uint8List pcmBytes) {}

  @override
  Future<String?> commitAndClose({
    Duration timeout = const Duration(milliseconds: 900),
  }) async =>
      committedResult;

  @override
  Future<void> cancel() async {}
}

class _FakeVoiceRecorder implements VoiceRecorderService {
  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start({
    required void Function(double level) onLevel,
    void Function(Uint8List pcmChunk)? onPcmChunk,
  }) async {
    onLevel(0.65);
    onPcmChunk?.call(Uint8List.fromList([0, 0, 1, 0]));
  }

  @override
  Future<Uint8List?> stopAndBuildWav() async =>
      Uint8List.fromList([82, 73, 70, 70, 1, 2, 3, 4]);

  @override
  Future<void> cancel() async {}

  @override
  void dispose() {}
}

class _FakeSystemOverlay implements SystemOverlayService {
  bool granted = true;
  bool shown = false;
  bool hidden = false;
  bool pendingOpen = false;
  bool minimized = false;
  int lastUnread = 0;

  @override
  bool get isSupported => true;

  @override
  void setOnOpenChatRequested(VoidCallback callback) {}

  @override
  Future<bool> hasOverlayPermission() async => granted;

  @override
  Future<bool> requestOverlayPermission() async => granted;

  @override
  Future<bool> showOverlay({
    required int unreadCount,
    String previewText = '',
    bool playTone = false,
  }) async {
    shown = true;
    lastUnread = unreadCount;
    return granted;
  }

  @override
  Future<void> hideOverlay() async {
    hidden = true;
  }

  @override
  Future<void> setAlwaysOnEnabled(bool enabled) async {}

  @override
  Future<void> scheduleAiCheckins(List<ScheduledAiBubbleAlert> items) async {}

  @override
  Future<bool> consumePendingOpenChat() async {
    final v = pendingOpen;
    pendingOpen = false;
    return v;
  }

  @override
  Future<bool> minimizeToBubble() async {
    minimized = true;
    return true;
  }
}

class _FakeVoiceTts implements VoiceTtsService {
  String? lastSpoken;
  bool stopped = false;

  @override
  void setHandlers({
    required VoidCallback onComplete,
    required VoidCallback onError,
  }) {}

  @override
  Future<void> speak(
    String text, {
    TtsEngine engine = TtsEngine.deviceNative,
    String? elevenLabsApiKey,
    String? voiceId,
  }) async {
    lastSpoken = text;
    stopped = false;
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets('FloatingAiChatOverlay renders unread badge cleanly on desktop & mobile', (
    tester,
  ) async {
    final aiStore = AiManagerStore();
    aiStore.messages = [
      AiChatMessage(
        id: 'm1',
        role: 'assistant',
        content: 'Hey Boss! Sprint 1 ends in 2 days.',
        isProactive: true,
        isRead: false,
        createdAt: DateTime.now(),
      ),
    ];

    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: FloatingAiChatOverlay(
              aiStore: aiStore,
              child: const Center(child: Text('ERP Body')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('1'), findsOneWidget); // unread badge
      expect(find.byType(AiLiveOrb), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  testWidgets('ActionPlanCard shows checkboxes, DESTRUCTIVE badge, Borrow/Cascade toggle', (
    tester,
  ) async {
    RebalanceMode? switchedMode;
    var approved = false;

    final plan = AiActionPlan(
      actions: [
        const AiProposedAction(
          id: 'a1',
          type: AiActionType.rebalanceSprintTimeline,
          title: 'Rebalance +2d on Sprint 1',
          summary: 'Need extra time for testing',
          details: ['Sprint 1: Dec 1→10 → Dec 1→12'],
          payload: {'mode': 'borrow_from_next', 'extra_days': 2},
        ),
        const AiProposedAction(
          id: 'a2',
          type: AiActionType.deleteSprint,
          title: 'Delete Sprint 99',
          summary: 'Remove obsolete sprint',
          payload: {'sprint_id': 's99'},
          isDestructive: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ActionPlanCard(
              plan: plan,
              isApplying: false,
              onToggleAction: (_, _) {},
              onSwitchRebalanceMode: (_, mode) => switchedMode = mode,
              onApprove: () => approved = true,
              onReject: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DESTRUCTIVE'), findsOneWidget);
    expect(find.text('Borrow Next'), findsOneWidget);
    expect(find.text('Cascade'), findsOneWidget);

    await tester.tap(find.text('Cascade'));
    await tester.pumpAndSettle();
    expect(switchedMode, RebalanceMode.cascade);

    await tester.tap(find.text('Approve & Apply (2)'));
    await tester.pumpAndSettle();
    expect(approved, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProposalPreviewCard displays clean proposal and triggers Add to ERP', (
    tester,
  ) async {
    var converted = false;
    const proposal = AiProjectProposal(
      title: 'Orbit Automation Suite',
      clientName: 'Orbit Logistics',
      summary: 'Automated invoice parsing and Slack notifications.',
      deliverables: ['PDF parser', 'Webhook dispatcher'],
      sprintOutline: ['Sprint 1: Core parser', 'Sprint 2: Alerts & deploy'],
      timeline: '4 weeks',
      budget: 3500,
      currency: 'USD',
      paymentTerms: '50% advance, 50% on delivery',
      nextSteps: 'Approve to begin Monday.',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ProposalPreviewCard(
              proposal: proposal,
              onConvertToErp: () => converted = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Orbit Automation Suite'), findsOneWidget);
    expect(find.text('Copy Proposal'), findsOneWidget);
    await tester.tap(find.text('Add to ERP'));
    await tester.pumpAndSettle();
    expect(converted, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AiChatSheet switches to Boss Memory panel cleanly on desktop & mobile', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 22, 10, 0);
    final aiStore = AiManagerStore();
    aiStore.messages = [
      AiChatMessage(
        id: 'm1',
        role: 'assistant',
        content: 'On it Boss.',
        createdAt: now,
      ),
    ];
    aiStore.learnedNotesByMessageId['m1'] = ['Prefers crisp replies'];
    aiStore.memories = [
      AiMemory(
        id: 'mem1',
        category: AiMemoryCategory.communicationStyle,
        memoryKey: 'prefers_short_replies',
        content: 'Prefers concise plain-text answers without bluff.',
        confidence: 0.92,
        reinforcements: 3,
        isPinned: true,
        source: 'observed',
        lastObservedAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width == 390 ? 370 : 420,
                height: 620,
                child: AiChatSheet(
                  aiStore: aiStore,
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      // Learned note visible under assistant bubble
      expect(find.textContaining('Learned: Prefers crisp replies'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Boss Memory panel via clean WhatsApp overflow menu
      await tester.tap(find.byTooltip('More options'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.text('Boss Memory (1)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('Boss Memory (1)'), findsOneWidget);
      expect(find.text('Communication'), findsOneWidget);
      expect(find.text('Observed 3x'), findsOneWidget);
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Reflect Now'), findsOneWidget);
      expect(find.text('Teach Me'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch back to chat for the next viewport iteration
      await tester.tap(find.byTooltip('Back to chat'));
      await tester.pump(const Duration(milliseconds: 250));
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  testWidgets('AiChatSheet supports voice recording transcription and free TTS Listen/Stop on desktop & mobile', (
    tester,
  ) async {
    final fakeTts = _FakeVoiceTts();
    final aiStore = AiManagerStore(
      config: AiConfig(apiKey: 'test-key'),
      voiceRecorder: _FakeVoiceRecorder(),
      ttsService: fakeTts,
      transcriptionService: VoiceTranscriptionService(
        httpClient: MockClient((_) async => http.Response(
              jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {'text': 'Check Sprint 2 deadline for Acme.'},
                      ],
                    },
                  },
                ],
              }),
              200,
            )),
      ),
    );
    aiStore.messages = [
      AiChatMessage(
        id: 'a1',
        role: 'assistant',
        content: 'Sprint 2 ends Friday, Boss.',
        createdAt: DateTime(2026, 12, 22),
      ),
    ];

    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width == 390 ? 370 : 420,
                height: 620,
                child: AiChatSheet(
                  aiStore: aiStore,
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      // Free TTS Listen -> Stop toggle (compact WhatsApp speaker icon)
      expect(find.byTooltip('Listen'), findsOneWidget);
      await tester.tap(find.byTooltip('Listen'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byTooltip('Stop speaking'), findsOneWidget);
      expect(fakeTts.lastSpoken, 'Sprint 2 ends Friday, Boss.');
      await tester.tap(find.byTooltip('Stop speaking'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(fakeTts.stopped, isTrue);

      // Voice recording -> transcription fills composer
      await tester.tap(find.byTooltip('Voice input'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byTooltip('Cancel recording'), findsOneWidget);
      expect(find.byTooltip('Stop & transcribe'), findsOneWidget);
      aiStore.liveTranscript = 'Check Sprint 2';
      aiStore.notifyListeners();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Check Sprint 2'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Stop & transcribe'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Check Sprint 2 deadline for Acme.'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Clear text field before next viewport iteration
      final tf = tester.widget<TextField>(find.byType(TextField));
      tf.controller?.clear();
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  testWidgets('FloatingAiChatOverlay supports Messenger drag-and-dump to bottom X target', (
    tester,
  ) async {
    final aiStore = AiManagerStore(
      overlayService: _FakeSystemOverlay(),
    );
    aiStore.messages = [
      AiChatMessage(
        id: 'p1',
        role: 'assistant',
        content: 'Hey Boss! Sprint 1 ends tomorrow.',
        isProactive: true,
        isRead: false,
        createdAt: DateTime(2026, 12, 22),
      ),
    ];
    aiStore.latestProactivePreview = 'Hey Boss! Sprint 1 ends tomorrow.';

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: FloatingAiChatOverlay(
            aiStore: aiStore,
            child: const Center(child: Text('ERP Body')),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    final bubbleFinder = find.byKey(const ValueKey('ai_chat_bubble_head'));
    expect(bubbleFinder, findsOneWidget);
    expect(find.text('Hey Boss! Sprint 1 ends tomorrow.'), findsOneWidget);

    // Drag bubble smoothly toward bottom-center dismiss target
    final startCenter = tester.getCenter(bubbleFinder);
    final gesture = await tester.startGesture(startCenter);
    await gesture.moveBy(const Offset(-25, 25)); // cross pan slop to show target
    await tester.pump(const Duration(milliseconds: 120));

    final targetFinder = find.byKey(const ValueKey('bubble_dismiss_target'));
    expect(targetFinder, findsOneWidget);

    final targetCenter = tester.getCenter(targetFinder);
    await gesture.moveTo(targetCenter);
    await tester.pump(const Duration(milliseconds: 160));

    expect(find.text('Release to close'), findsOneWidget);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));

    expect(aiStore.isBubbleHidden, isTrue);
    expect(bubbleFinder, findsNothing);

    // Restoring brings bubble & chat back
    aiStore.restoreBubbleAndOpenChat();
    await tester.pump(const Duration(milliseconds: 250));
    expect(aiStore.isBubbleHidden, isFalse);
    expect(aiStore.isChatOpen, isTrue);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  test('AiManagerStore forwards app lifecycle to Android system overlay service', () async {
    final fakeOverlay = _FakeSystemOverlay();
    final aiStore = AiManagerStore(overlayService: fakeOverlay);
    aiStore.hasOverlayPermission = true;
    aiStore.messages = [
      AiChatMessage(
        id: 'm1',
        role: 'assistant',
        content: 'Ping!',
        isRead: false,
        createdAt: DateTime(2026, 12, 22),
      ),
    ];

    await aiStore.onAppLifecycleChanged(AppLifecycleState.paused);
    expect(fakeOverlay.shown, isTrue);
    expect(fakeOverlay.lastUnread, 1);

    fakeOverlay.pendingOpen = true;
    await aiStore.onAppLifecycleChanged(AppLifecycleState.resumed);
    expect(fakeOverlay.hidden, isTrue);

    aiStore.openChatOnlyFromOverlay();
    expect(aiStore.isChatOnlyMode, isTrue);
    expect(aiStore.isChatOpen, isTrue);

    await aiStore.minimizeFromChatOnly();
    expect(fakeOverlay.minimized, isTrue);

    aiStore.dispose();
  });

  testWidgets('AiChatSheet opens interactive Project Intake Form from inline card cleanly on mobile', (
    tester,
  ) async {
    final aiStore = AiManagerStore();
    aiStore.messages = [
      AiChatMessage(
        id: 'f1',
        role: 'assistant',
        content: 'Fill in the project details below, Boss.',
        createdAt: DateTime(2026, 12, 22),
      ),
    ];
    aiStore.projectIntakeFormsByMessageId['f1'] = const ProjectIntakePrefill(
      title: 'Nova App',
      clientName: 'Nova Corp',
      budget: 5000,
      currency: 'USD',
      sprintCount: 4,
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AiChatSheet(
          aiStore: aiStore,
          isChatOnlyMode: true,
          onClose: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Project Details Form'), findsOneWidget);
    expect(find.text('Fill Project Form'), findsOneWidget);
    await tester.tap(find.text('Fill Project Form'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('New Project Details'), findsOneWidget);
    expect(find.text('Nova App'), findsOneWidget);
    expect(find.text('Send to AI Manager'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  testWidgets('AiVoiceOrbView shows live orb and under-orb approval card cleanly on mobile & desktop', (
    tester,
  ) async {
    final aiStore = AiManagerStore();
    aiStore.messages = [
      AiChatMessage(
        id: 'p_msg',
        role: 'assistant',
        content: 'Ready to push Sprint 1 by 2 days, Boss.',
        actionPlan: const AiActionPlan(
          actions: [
            AiProposedAction(
              id: 'a1',
              type: AiActionType.rebalanceSprintTimeline,
              title: 'Rebalance +2d on Sprint 1',
              summary: 'Borrow 2 days from Sprint 2',
              payload: {'mode': 'borrow_from_next', 'extra_days': 2},
            ),
            AiProposedAction(
              id: 'a2',
              type: AiActionType.deleteSprint,
              title: 'Remove Empty Sprint 4',
              summary: 'No goals assigned',
              payload: {'sprint_id': 's4'},
              isDestructive: true,
            ),
          ],
        ),
        createdAt: DateTime(2026, 12, 22),
      ),
    ];

    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: AiVoiceOrbView(
            aiStore: aiStore,
            onSwitchToChat: () {},
            onClose: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(AiLiveOrb), findsOneWidget);
      expect(find.byKey(const ValueKey('voice_orb_approval_card')), findsOneWidget);
      expect(find.text('Approval Required'), findsOneWidget);
      expect(find.text('DESTRUCTIVE'), findsOneWidget);
      expect(find.text('Say "Yes, approve" or tap below'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  testWidgets('AiChatSheet switches cleanly into full-screen Voice Orb Mode and back', (
    tester,
  ) async {
    final aiStore = AiManagerStore();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AiChatSheet(
          aiStore: aiStore,
          onClose: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byTooltip('Voice Orb Mode'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    await tester.tap(find.byTooltip('Voice Orb Mode'));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(AiVoiceOrbView), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Tap orb to speak'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Switch to chat'));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(AiVoiceOrbView), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  test('handleVoiceOrbTranscript executes approval and rejection immediately when pending plan exists', () async {
    final fakeTts = _FakeVoiceTts();
    final aiStore = _TestVoiceApprovalStore(ttsService: fakeTts);
    aiStore.messages = [
      AiChatMessage(
        id: 'pending_1',
        role: 'assistant',
        content: 'Ready to apply?',
        actionPlan: const AiActionPlan(
          actions: [
            AiProposedAction(
              id: 'a1',
              type: AiActionType.updateSprint,
              title: 'Update Sprint 1',
              summary: 'Shift end date',
              payload: {'sprint_id': 's1'},
            ),
          ],
        ),
        createdAt: DateTime(2026, 12, 22),
      ),
    ];

    final handledApprove =
        await aiStore.handleVoiceOrbTranscript('Yes, approve');
    expect(handledApprove, isTrue);
    expect(aiStore.approvedMessageId, 'pending_1');
    expect(fakeTts.lastSpoken, contains('applied'));

    final handledReject =
        await aiStore.handleVoiceOrbTranscript('No, cancel');
    expect(handledReject, isTrue);
    expect(aiStore.rejectedMessageId, 'pending_1');
    expect(fakeTts.lastSpoken, contains('Cancelled'));

    aiStore.dispose();
  });

  testWidgets('AiChatSheet keeps composer TextField strictly above open mobile keyboard', (
    tester,
  ) async {
    final aiStore = AiManagerStore();
    aiStore.messages = [
      for (var i = 0; i < 8; i++)
        AiChatMessage(
          id: 'k$i',
          role: i.isEven ? 'user' : 'assistant',
          content: 'Message line $i checking keyboard overlap safety.',
          createdAt: DateTime(2026, 12, 22, 10, i),
        ),
    ];

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AiChatSheet(
          aiStore: aiStore,
          onClose: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    final fieldBottom = tester.getBottomLeft(find.byType(TextField)).dy;
    expect(fieldBottom, lessThanOrEqualTo(844 - 320));
    expect(tester.takeException(), isNull);

    tester.view.resetViewInsets();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    aiStore.dispose();
  });

  test('stopAndTranscribeVoice clears isTranscribingVoice on realtime fast path and broadcasts live transcripts', () async {
    late _FakeRealtimeStt fakeRt;
    final aiStore = AiManagerStore(
      config: AiConfig(
        apiKey: 'gem-key',
        elevenLabsApiKey: 'el-key',
        voiceEngine: VoiceEngine.elevenLabsScribe,
      ),
      voiceRecorder: _FakeVoiceRecorder(),
      realtimeSttFactory: () {
        fakeRt = _FakeRealtimeStt();
        return fakeRt;
      },
    );

    final broadcastEvents = <String>[];
    final sub = aiStore.liveTranscriptStream.listen(broadcastEvents.add);

    final started = await aiStore.startVoiceRecording();
    expect(started, isTrue);
    await Future<void>.delayed(Duration.zero);

    fakeRt.onPartialCb?.call('Push Sprint');
    fakeRt.onCommittedCb?.call('Push Sprint 1 by two days');
    await Future<void>.delayed(Duration.zero);

    expect(aiStore.liveTranscriptNotifier.value, 'Push Sprint 1 by two days');
    expect(
      broadcastEvents,
      containsAll(['Push Sprint', 'Push Sprint 1 by two days']),
    );

    final result = await aiStore.stopAndTranscribeVoice();
    expect(result, 'Push Sprint 1 by two days');
    expect(aiStore.isTranscribingVoice, isFalse);
    expect(aiStore.isRecordingVoice, isFalse);
    expect(aiStore.liveTranscript, isEmpty);

    // Must immediately allow starting a second voice recording without getting stuck.
    final startedAgain = await aiStore.startVoiceRecording();
    expect(startedAgain, isTrue);
    await aiStore.cancelVoiceRecording();

    await sub.cancel();
    aiStore.dispose();
  });

  testWidgets('Chat back arrow and system Back return to Dashboard instead of closing app', (
    tester,
  ) async {
    final fakeOverlay = _FakeSystemOverlay();
    final aiStore = AiManagerStore(overlayService: fakeOverlay);
    aiStore.isChatOpen = true;

    final router = GoRouter(
      initialLocation: '/projects',
      routes: [
        ShellRoute(
          builder: (context, state, child) => FloatingAiChatOverlay(
            aiStore: aiStore,
            child: child,
          ),
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(
                body: Center(child: Text('Dashboard Home')),
              ),
            ),
            GoRoute(
              path: '/projects',
              builder: (_, _) => const Scaffold(
                body: Center(child: Text('Projects Page')),
              ),
            ),
          ],
        ),
      ],
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    // 1. AppBar back arrow closes chat and navigates from /projects -> /dashboard.
    expect(find.byTooltip('Back to Dashboard'), findsOneWidget);
    await tester.tap(find.byTooltip('Back to Dashboard'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(aiStore.isChatOpen, isFalse);
    expect(find.text('Dashboard Home'), findsOneWidget);
    expect(fakeOverlay.minimized, isFalse);

    // 2. System back on Voice Orb Mode returns to text chat (does NOT exit app).
    router.go('/projects');
    await tester.pump(const Duration(milliseconds: 200));
    aiStore.enterVoiceOrbMode();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(AiVoiceOrbView), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 250));
    expect(aiStore.isVoiceOrbMode, isFalse);
    expect(aiStore.isChatOpen, isTrue);
    expect(find.byType(AiChatSheet), findsOneWidget);

    // 3. System back on Boss Memory tab returns to Chat tab first.
    await tester.tap(find.byTooltip('More options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Boss Memory (0)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Reflect Now'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(TextField), findsOneWidget);
    expect(aiStore.isChatOpen, isTrue);

    // 4. System back on Chat tab closes chat and navigates straight to /dashboard.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(aiStore.isChatOpen, isFalse);
    expect(find.text('Dashboard Home'), findsOneWidget);
    expect(fakeOverlay.minimized, isFalse);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    router.dispose();
    aiStore.dispose();
  });

  testWidgets('Chat-only mode back arrow invokes Dashboard callback instead of minimizing', (
    tester,
  ) async {
    final fakeOverlay = _FakeSystemOverlay();
    final aiStore = AiManagerStore(overlayService: fakeOverlay);
    aiStore.isChatOnlyMode = true;
    var returnedToDashboard = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AiChatSheet(
          aiStore: aiStore,
          isChatOnlyMode: true,
          onClose: () => returnedToDashboard = true,
          onOpenFullErp: () => returnedToDashboard = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byTooltip('Back to Dashboard'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(returnedToDashboard, isTrue);
    expect(fakeOverlay.minimized, isFalse);
    expect(tester.takeException(), isNull);

    aiStore.dispose();
  });

  testWidgets('Tapping chat bubble opens WhatsApp-style options sheet with Share and multi-select', (
    tester,
  ) async {
    final aiStore = AiManagerStore(overlayService: _FakeSystemOverlay());
    aiStore.messages = [
      AiChatMessage(
        id: 'm1',
        role: 'assistant',
        content: 'Boss, Sprint 1 wraps up tomorrow. Ready to ship?',
        createdAt: DateTime(2026, 12, 23, 10, 0),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AiChatSheet(
          aiStore: aiStore,
          onClose: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.text('Boss, Sprint 1 wraps up tomorrow. Ready to ship?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Copy Message'), findsOneWidget);
    expect(find.text('Save to Notes'), findsOneWidget);
    expect(find.text('Select Messages'), findsOneWidget);

    await tester.tap(find.text('Select Messages'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byTooltip('Share selected'), findsOneWidget);
    expect(tester.takeException(), isNull);

    aiStore.dispose();
  });
}
