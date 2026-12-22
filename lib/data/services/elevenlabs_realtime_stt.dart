import 'dart:typed_data';

import 'elevenlabs_realtime_stt_stub.dart'
    if (dart.library.io) 'elevenlabs_realtime_stt_io.dart' as impl;

abstract class RealtimeSttSession {
  Future<bool> connect({
    required String apiKey,
    required void Function(String partial) onPartial,
    required void Function(String committed) onCommitted,
  });

  void sendPcmChunk(Uint8List pcmBytes);

  Future<String?> commitAndClose({
    Duration timeout = const Duration(milliseconds: 900),
  });

  Future<void> cancel();
}

RealtimeSttSession createElevenLabsRealtimeSttSession() =>
    impl.createRealtimeSttSession();
