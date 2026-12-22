import 'dart:typed_data';

import 'elevenlabs_realtime_stt.dart';

RealtimeSttSession createRealtimeSttSession() => _StubRealtimeStt();

class _StubRealtimeStt implements RealtimeSttSession {
  @override
  Future<bool> connect({
    required String apiKey,
    required void Function(String partial) onPartial,
    required void Function(String committed) onCommitted,
  }) async =>
      false;

  @override
  void sendPcmChunk(Uint8List pcmBytes) {}

  @override
  Future<String?> commitAndClose({
    Duration timeout = const Duration(milliseconds: 900),
  }) async =>
      null;

  @override
  Future<void> cancel() async {}
}
