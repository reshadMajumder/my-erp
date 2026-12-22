import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/ai_manager_store.dart';
import 'ai_chat_sheet.dart';
import 'ai_live_orb.dart';
import 'ai_voice_orb_view.dart';

/// Wraps any screen shell with a draggable Messenger-style floating AI Manager bubble,
/// bottom-center `×` drag-and-dump dismiss target, unread preview pill, and zero-overlap
/// full-screen (mobile/tablet) or docked drawer (desktop) WhatsApp-style chat view.
class FloatingAiChatOverlay extends StatefulWidget {
  const FloatingAiChatOverlay({
    super.key,
    required this.aiStore,
    required this.child,
  });

  final AiManagerStore aiStore;
  final Widget child;

  @override
  State<FloatingAiChatOverlay> createState() => _FloatingAiChatOverlayState();
}

class _FloatingAiChatOverlayState extends State<FloatingAiChatOverlay> {
  static const double _bubbleSize = 58.0;
  static const double _edgePad = 16.0;
  static const double _dismissBottomOffset = 34.0;
  static const double _dismissSize = 64.0;
  static const double _dismissHitRadius = 86.0;

  double? _left;
  double? _top;
  bool _isDragging = false;
  bool _isHoveringDismiss = false;

  void _updateHoverState({
    required double bubbleLeft,
    required double bubbleTop,
    required double maxW,
    required double maxH,
  }) {
    final bubbleCx = bubbleLeft + _bubbleSize / 2;
    final bubbleCy = bubbleTop + _bubbleSize / 2;
    final targetCx = maxW / 2;
    final targetCy = maxH - _dismissBottomOffset - _dismissSize / 2 - 22;
    final dist = math.sqrt(
      math.pow(bubbleCx - targetCx, 2) + math.pow(bubbleCy - targetCy, 2),
    );
    final hovering = dist <= _dismissHitRadius;
    if (hovering != _isHoveringDismiss) {
      if (hovering) {
        HapticFeedback.mediumImpact();
      }
      _isHoveringDismiss = hovering;
    }
  }

  void _closeChatToDashboard(BuildContext context) {
    widget.aiStore.exitVoiceOrbMode();
    widget.aiStore.toggleChat(false);
    GoRouter.maybeOf(context)?.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.aiStore,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            final maxH = constraints.maxHeight;
            final safeBottom = maxH - _bubbleSize - 82;
            final safeRight = maxW - _bubbleSize - _edgePad;
            final dragMaxTop = maxH - _bubbleSize - 12;

            final clampedLeft = (_left ?? safeRight)
                .clamp(_edgePad, safeRight < _edgePad ? _edgePad : safeRight);
            final clampedTop = (_top ?? (safeBottom < 80 ? 80 : safeBottom))
                .clamp(
                  68.0,
                  _isDragging
                      ? (dragMaxTop < 68.0 ? 68.0 : dragMaxTop)
                      : (safeBottom < 68.0 ? 68.0 : safeBottom),
                );

            final unread = widget.aiStore.unreadCount;
            final isOpen = widget.aiStore.isChatOpen;
            final isHidden = widget.aiStore.isBubbleHidden && !isOpen;
            final isDesktop = maxW >= 900;
            final preview = widget.aiStore.latestProactivePreview;
            final isOnRight = (clampedLeft + _bubbleSize / 2) >= (maxW / 2);

            return Stack(
              children: [
                widget.child,

                // Full-screen Voice-to-Voice Orb Mode (both mobile & desktop)
                if (isOpen && widget.aiStore.isVoiceOrbMode)
                  Positioned.fill(
                    child: AiVoiceOrbView(
                      aiStore: widget.aiStore,
                      onSwitchToChat: widget.aiStore.exitVoiceOrbMode,
                      onClose: () => _closeChatToDashboard(context),
                    ),
                  ),

                // Expanded chat — ZERO overlap: hides bubble completely while open.
                if (isOpen && !isDesktop && !widget.aiStore.isVoiceOrbMode)
                  Positioned.fill(
                    child: AiChatSheet(
                      aiStore: widget.aiStore,
                      fullScreen: true,
                      onClose: () => _closeChatToDashboard(context),
                    ),
                  ),

                if (isOpen && isDesktop && !widget.aiStore.isVoiceOrbMode) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => _closeChatToDashboard(context),
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.24),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    width: 440,
                    child: Material(
                      elevation: 16,
                      child: AiChatSheet(
                        aiStore: widget.aiStore,
                        fullScreen: false,
                        onClose: () => _closeChatToDashboard(context),
                      ),
                    ),
                  ),
                ],

                // Bottom-center Messenger drag-and-dump X target (shown while dragging)
                if (_isDragging && !isOpen)
                  Positioned(
                    bottom: _dismissBottomOffset,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedScale(
                              scale: _isHoveringDismiss ? 1.22 : 1.0,
                              duration: const Duration(milliseconds: 120),
                              child: AnimatedContainer(
                                key: const ValueKey('bubble_dismiss_target'),
                                duration: const Duration(milliseconds: 120),
                                width: _dismissSize,
                                height: _dismissSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _isHoveringDismiss
                                      ? const Color(0xFFE11D48)
                                      : const Color(0xCC1E293B),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    width: 2.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.3),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _isHoveringDismiss
                                  ? 'Release to close'
                                  : 'Drop to close',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                shadows: [
                                  Shadow(
                                    color: Colors.black54,
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Optional proactive message preview pill beside bubble
                if (!isHidden &&
                    !isOpen &&
                    !_isDragging &&
                    unread > 0 &&
                    preview != null &&
                    preview.trim().isNotEmpty)
                  Positioned(
                    top: clampedTop + 4,
                    right: isOnRight ? (maxW - clampedLeft + 10) : null,
                    left: isOnRight ? null : (clampedLeft + _bubbleSize + 10),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (maxW - _bubbleSize - 46).clamp(140.0, 260.0),
                      ),
                      child: Material(
                        color: const Color(0xF51E293B),
                        borderRadius: BorderRadius.circular(14),
                        elevation: 6,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => widget.aiStore.toggleChat(true),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            child: Text(
                              preview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Draggable Messenger-style chat head bubble (hidden while chat is open)
                if (!isHidden && !isOpen)
                  Positioned(
                    left: clampedLeft,
                    top: clampedTop,
                    child: GestureDetector(
                      onPanStart: (_) {
                        setState(() {
                          _isDragging = true;
                          _isHoveringDismiss = false;
                        });
                      },
                      onPanUpdate: (details) {
                        final nextLeft = clampedLeft + details.delta.dx;
                        final nextTop = clampedTop + details.delta.dy;
                        setState(() {
                          _left = nextLeft;
                          _top = nextTop;
                          _isDragging = true;
                          _updateHoverState(
                            bubbleLeft: nextLeft,
                            bubbleTop: nextTop,
                            maxW: maxW,
                            maxH: maxH,
                          );
                        });
                      },
                      onPanEnd: (_) {
                        if (_isHoveringDismiss) {
                          HapticFeedback.heavyImpact();
                          setState(() {
                            _isDragging = false;
                            _isHoveringDismiss = false;
                            _left = null;
                            _top = null;
                          });
                          widget.aiStore.dismissInAppBubble();
                          return;
                        }
                        // Snap neatly to nearest left or right edge
                        final snapLeft =
                            (clampedLeft + _bubbleSize / 2) < (maxW / 2);
                        setState(() {
                          _isDragging = false;
                          _isHoveringDismiss = false;
                          _left = snapLeft ? _edgePad : safeRight;
                        });
                      },
                      onPanCancel: () {
                        setState(() {
                          _isDragging = false;
                          _isHoveringDismiss = false;
                        });
                      },
                      onTap: () => widget.aiStore.toggleChat(true),
                      child: Semantics(
                        button: true,
                        label: 'Open AI Chief of Staff chat',
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              key: const ValueKey('ai_chat_bubble_head'),
                              width: _bubbleSize,
                              height: _bubbleSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF4F46E5),
                                    Color(0xFF7C3AED),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF4F46E5)
                                        .withValues(alpha: 0.4),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: AiLiveOrb(
                                  size: _bubbleSize - 4,
                                  state: widget.aiStore.isThinking
                                      ? AiOrbState.thinking
                                      : AiOrbState.idle,
                                  showOuterGlow: false,
                                ),
                              ),
                            ),
                            if (unread > 0)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE11D48),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.8,
                                    ),
                                  ),
                                  child: Text(
                                    unread > 9 ? '9+' : '$unread',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
