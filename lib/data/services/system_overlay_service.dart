import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ScheduledAiBubbleAlert {
  const ScheduledAiBubbleAlert({
    required this.id,
    required this.triggerAt,
    required this.title,
    required this.message,
  });

  final int id;
  final DateTime triggerAt;
  final String title;
  final String message;

  Map<String, dynamic> toMap() => {
        'id': id,
        'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
        'title': title,
        'message': message,
      };
}

abstract class SystemOverlayService {
  bool get isSupported;
  void setOnOpenChatRequested(VoidCallback callback);
  Future<bool> hasOverlayPermission();
  Future<bool> requestOverlayPermission();
  Future<bool> showOverlay({
    required int unreadCount,
    String previewText = '',
    bool playTone = false,
  });
  Future<void> hideOverlay();
  Future<void> setAlwaysOnEnabled(bool enabled);
  Future<void> scheduleAiCheckins(List<ScheduledAiBubbleAlert> items);
  Future<bool> consumePendingOpenChat();
  Future<bool> minimizeToBubble();
}

class NoOpSystemOverlayService implements SystemOverlayService {
  const NoOpSystemOverlayService();

  @override
  bool get isSupported => false;

  @override
  void setOnOpenChatRequested(VoidCallback callback) {}

  @override
  Future<bool> hasOverlayPermission() async => false;

  @override
  Future<bool> requestOverlayPermission() async => false;

  @override
  Future<bool> showOverlay({
    required int unreadCount,
    String previewText = '',
    bool playTone = false,
  }) async =>
      false;

  @override
  Future<void> hideOverlay() async {}

  @override
  Future<void> setAlwaysOnEnabled(bool enabled) async {}

  @override
  Future<void> scheduleAiCheckins(List<ScheduledAiBubbleAlert> items) async {}

  @override
  Future<bool> consumePendingOpenChat() async => false;

  @override
  Future<bool> minimizeToBubble() async => false;
}

class MethodChannelSystemOverlayService implements SystemOverlayService {
  static const MethodChannel _channel = MethodChannel('com.myerp/overlay');
  bool _handlerRegistered = false;
  VoidCallback? _onOpenChat;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void setOnOpenChatRequested(VoidCallback callback) {
    _onOpenChat = callback;
    if (!isSupported || _handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openAiChat') {
        _onOpenChat?.call();
      }
    });
  }

  @override
  Future<bool> hasOverlayPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestOverlayPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> showOverlay({
    required int unreadCount,
    String previewText = '',
    bool playTone = false,
  }) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('showOverlay', {
            'unreadCount': unreadCount,
            'previewText': previewText,
            'playTone': playTone,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> hideOverlay() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('hideOverlay');
    } catch (_) {}
  }

  @override
  Future<void> setAlwaysOnEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setAlwaysOnEnabled', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  @override
  Future<void> scheduleAiCheckins(List<ScheduledAiBubbleAlert> items) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('scheduleAiCheckins', {
        'items': items.map((e) => e.toMap()).toList(),
      });
    } catch (_) {}
  }

  @override
  Future<bool> consumePendingOpenChat() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('consumePendingOpenChat') ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> minimizeToBubble() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('minimizeToBubble') ?? false;
    } catch (_) {
      return false;
    }
  }
}
