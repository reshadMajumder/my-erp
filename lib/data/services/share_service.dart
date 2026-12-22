import 'package:flutter/services.dart';

enum ShareOutcome { shared, copiedFallback }

class ShareService {
  const ShareService._();

  static const MethodChannel _channel = MethodChannel('com.myerp/share');

  /// Opens the native OS share sheet (WhatsApp, Messenger, Telegram, Email, etc.).
  /// Falls back cleanly to copying to the system clipboard when native sharing
  /// is unavailable (e.g., unsupported platform or tests).
  static Future<ShareOutcome> shareText(
    String text, {
    String? subject,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return ShareOutcome.copiedFallback;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareText',
        {
          'text': trimmed,
          if (subject != null && subject.trim().isNotEmpty)
            'subject': subject.trim(),
        },
      );
      if (ok == true) return ShareOutcome.shared;
    } on MissingPluginException {
      // Fallback below
    } on PlatformException {
      // Fallback below
    }
    await Clipboard.setData(ClipboardData(text: trimmed));
    return ShareOutcome.copiedFallback;
  }
}
