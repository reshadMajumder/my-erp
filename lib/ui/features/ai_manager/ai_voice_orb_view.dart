import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/ai_text_formatter.dart';
import '../../../domain/models/ai_models.dart';
import '../../core/ai_manager_store.dart';
import 'ai_live_orb.dart';

/// Minimal full-screen Voice-to-Voice Orb Mode.
/// Displays only the animated living AI orb, concise spoken captions, and an
/// under-orb approval card where saying "Yes, approve" (or tapping Approve)
/// immediately applies pending ERP actions.
class AiVoiceOrbView extends StatelessWidget {
  const AiVoiceOrbView({
    super.key,
    required this.aiStore,
    required this.onSwitchToChat,
    required this.onClose,
  });

  final AiManagerStore aiStore;
  final VoidCallback onSwitchToChat;
  final VoidCallback onClose;

  Future<void> _handleOrbTap(AiManagerStore store) async {
    if (store.isRecordingVoice) {
      final transcript = await store.stopAndTranscribeVoice();
      if (transcript != null && transcript.trim().isNotEmpty) {
        await store.handleVoiceOrbTranscript(transcript);
      }
      return;
    }

    if (store.isThinking || store.isTranscribingVoice || store.isApplyingPlan) {
      return;
    }

    if (store.speakingMessageId != null) {
      await store.stopSpeaking();
    }
    await store.startVoiceRecording();
  }

  Future<void> _handleApproveTap(
    AiManagerStore store,
    AiChatMessage pending,
  ) async {
    await store.approveActionPlan(pending.id);
    unawaited(store.speakPlainText('Done, Boss. Your changes are applied.'));
  }

  Future<void> _handleRejectTap(
    AiManagerStore store,
    AiChatMessage pending,
  ) async {
    await store.rejectActionPlan(pending.id);
    unawaited(store.speakPlainText('Cancelled, Boss. No changes made.'));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: aiStore,
      builder: (context, _) {
        final store = aiStore;
        final pending = store.latestPendingApprovalMessage;
        final hasPending = pending != null && pending.actionPlan != null;
        final isBusy = store.isThinking ||
            store.isTranscribingVoice ||
            store.isApplyingPlan;

        final orbState = store.isRecordingVoice
            ? AiOrbState.listening
            : isBusy
                ? AiOrbState.thinking
                : store.speakingMessageId != null
                    ? AiOrbState.speaking
                    : AiOrbState.idle;

        final statusLabel = switch (orbState) {
          AiOrbState.listening => 'Listening...',
          AiOrbState.thinking => store.isApplyingPlan
              ? 'Applying...'
              : store.isTranscribingVoice
                  ? 'Understanding...'
                  : 'Thinking...',
          AiOrbState.speaking => 'Speaking...',
          AiOrbState.idle =>
            hasPending ? 'Waiting for approval' : 'Tap orb to speak',
        };

        final latestReply = store.latestAssistantMessage;
        final fallbackCaption = store.voiceError != null
            ? store.voiceError!
            : latestReply != null
                ? cleanAiReplyText(latestReply.content)
                : '';

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            onSwitchToChat();
          },
          child: Scaffold(
          backgroundColor: const Color(0xFF060913),
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF060913),
                  Color(0xFF0F172A),
                  Color(0xFF111827),
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  // Minimal top bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Switch to chat',
                          style: IconButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 20,
                          ),
                          onPressed: onSwitchToChat,
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Close',
                          style: IconButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.08),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: onClose,
                        ),
                      ],
                    ),
                  ),

                  // Center stage: Living Orb + concise caption + under-orb approval card
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final maxOrb = hasPending ? 140.0 : 196.0;
                        final orbSize = math
                            .min(
                              maxOrb,
                              math.min(
                                constraints.maxWidth * 0.56,
                                constraints.maxHeight * (hasPending ? 0.34 : 0.44),
                              ),
                            )
                            .clamp(96.0, maxOrb);

                        return Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ValueListenableBuilder<double>(
                                  valueListenable: store.voiceLevelNotifier,
                                  builder: (context, level, _) => AiLiveOrb(
                                    size: orbSize,
                                    state: orbState,
                                    voiceLevel: level,
                                    onTap: () => _handleOrbTap(store),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  statusLabel,
                                  style: TextStyle(
                                    color: switch (orbState) {
                                      AiOrbState.listening =>
                                        const Color(0xFF67E8F9),
                                      AiOrbState.thinking =>
                                        const Color(0xFFC4B5FD),
                                      AiOrbState.speaking =>
                                        const Color(0xFF7DD3FC),
                                      AiOrbState.idle => Colors.white70,
                                    },
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                ValueListenableBuilder<String>(
                                  valueListenable: store.liveTranscriptNotifier,
                                  builder: (context, liveText, _) {
                                    final captionText = store.voiceError != null
                                        ? store.voiceError!
                                        : (store.isRecordingVoice &&
                                                liveText.trim().isNotEmpty)
                                            ? liveText.trim()
                                            : fallbackCaption;
                                    if (captionText.isEmpty) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 420,
                                        ),
                                        child: Text(
                                          captionText,
                                          textAlign: TextAlign.center,
                                          maxLines: hasPending ? 2 : 4,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: store.voiceError != null
                                                ? const Color(0xFFFDA4AF)
                                                : Colors.white
                                                    .withValues(alpha: 0.9),
                                            fontSize: 14.5,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                if (hasPending) ...[
                                  const SizedBox(height: 16),
                                  _UnderOrbApprovalCard(
                                    plan: pending.actionPlan!,
                                    isApplying: store.isApplyingPlan,
                                    onApprove: () =>
                                        _handleApproveTap(store, pending),
                                    onReject: () =>
                                        _handleRejectTap(store, pending),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Minimal bottom voice controls
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 22),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: store.isRecordingVoice
                              ? IconButton(
                                  tooltip: 'Cancel recording',
                                  style: IconButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.1),
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: store.cancelVoiceRecording,
                                )
                              : null,
                        ),
                        const SizedBox(width: 24),
                        SizedBox(
                          width: 64,
                          height: 64,
                          child: Material(
                            color: store.isRecordingVoice
                                ? const Color(0xFFE11D48)
                                : const Color(0xFF4F46E5),
                            shape: const CircleBorder(),
                            elevation: 6,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: isBusy ? null : () => _handleOrbTap(store),
                              child: Center(
                                child: isBusy
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.4,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        store.isRecordingVoice
                                            ? Icons.stop_rounded
                                            : Icons.mic_rounded,
                                        color: Colors.white,
                                        size: 30,
                                      ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: store.speakingMessageId != null
                              ? IconButton(
                                  tooltip: 'Stop speaking',
                                  style: IconButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.1),
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.volume_off_rounded),
                                  onPressed: store.stopSpeaking,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        );
      },
    );
  }
}

class _UnderOrbApprovalCard extends StatelessWidget {
  const _UnderOrbApprovalCard({
    required this.plan,
    required this.isApplying,
    required this.onApprove,
    required this.onReject,
  });

  final AiActionPlan plan;
  final bool isApplying;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final actions = plan.actions.where((a) => a.selected).toList();
    final visibleActions = actions.isNotEmpty ? actions : plan.actions;
    final hasDestructive = visibleActions.any((a) => a.isDestructive);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Container(
        key: const ValueKey('voice_orb_approval_card'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasDestructive
                ? const Color(0x88FB7185)
                : const Color(0x66818CF8),
            width: 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 16,
                  color: Color(0xFFA5B4FC),
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Approval Required',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasDestructive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x33F43F5E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'DESTRUCTIVE',
                      style: TextStyle(
                        color: Color(0xFFFDA4AF),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 112),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final action in visibleActions) ...[
                      Text(
                        '• ${action.title}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      if (action.summary.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 10, bottom: 4),
                          child: Text(
                            action.summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.68),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Say "Yes, approve" or tap below',
              style: TextStyle(
                color: const Color(0xFFA5B4FC).withValues(alpha: 0.95),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: isApplying ? null : onReject,
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: hasDestructive
                          ? const Color(0xFFE11D48)
                          : const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: isApplying ? null : onApprove,
                    child: isApplying
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
