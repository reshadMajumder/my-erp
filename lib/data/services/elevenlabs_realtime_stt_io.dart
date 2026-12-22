import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'elevenlabs_realtime_stt.dart';

RealtimeSttSession createRealtimeSttSession() => _IoElevenLabsRealtimeStt();

class _IoElevenLabsRealtimeStt implements RealtimeSttSession {
  static const int _targetChunkBytes = 1600; // ~50ms of 16kHz mono PCM-16

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  final BytesBuilder _chunkBuf = BytesBuilder(copy: false);
  final List<String> _committed = [];
  String _partial = '';
  bool _connected = false;
  bool _closed = false;
  Completer<void>? _commitCompleter;

  void Function(String)? _onPartial;
  void Function(String)? _onCommitted;

  String _combined() {
    final parts = [
      ..._committed.where((s) => s.trim().isNotEmpty),
      if (_partial.trim().isNotEmpty) _partial.trim(),
    ];
    return parts.join(' ').trim();
  }

  @override
  Future<bool> connect({
    required String apiKey,
    required void Function(String partial) onPartial,
    required void Function(String committed) onCommitted,
  }) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) return false;
    _onPartial = onPartial;
    _onCommitted = onCommitted;
    _closed = false;

    try {
      final ws = await WebSocket.connect(
        'wss://api.elevenlabs.io/v1/speech-to-text/realtime'
        '?model_id=scribe_v2_realtime&audio_format=pcm_16000&commit_strategy=vad',
        headers: {'xi-api-key': trimmed},
      ).timeout(const Duration(seconds: 4));

      if (_closed) {
        await ws.close();
        return false;
      }

      _socket = ws;
      _connected = true;
      _sub = ws.listen(
        _handleMessage,
        onError: (_) => _finishWaiting(),
        onDone: _finishWaiting,
        cancelOnError: false,
      );

      // Flush any audio buffered before handshake finished immediately.
      _flushChunk(force: true);
      return true;
    } catch (_) {
      _connected = false;
      return false;
    }
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final type = decoded['message_type']?.toString() ?? '';
      final text = decoded['text']?.toString().trim() ?? '';

      if (type == 'partial_transcript') {
        _partial = text;
        final combined = _combined();
        if (combined.isNotEmpty) _onPartial?.call(combined);
      } else if (type == 'committed_transcript') {
        if (text.isNotEmpty) _committed.add(text);
        _partial = '';
        final combined = _combined();
        if (combined.isNotEmpty) _onCommitted?.call(combined);
        _finishWaiting();
      }
    } catch (_) {}
  }

  void _finishWaiting() {
    final c = _commitCompleter;
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  void sendPcmChunk(Uint8List pcmBytes) {
    if (_closed || pcmBytes.isEmpty) return;
    _chunkBuf.add(pcmBytes);
    if (_connected) {
      _flushChunk(force: false);
    }
  }

  void _flushChunk({required bool force}) {
    final ws = _socket;
    if (ws == null || !_connected) return;
    if (!force && _chunkBuf.length < _targetChunkBytes) return;
    if (_chunkBuf.length == 0) return;

    final bytes = _chunkBuf.takeBytes();
    try {
      ws.add(jsonEncode({
        'message_type': 'input_audio_chunk',
        'audio_base_64': base64Encode(bytes),
        'commit': false,
      }));
    } catch (_) {}
  }

  @override
  Future<String?> commitAndClose({
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    _closed = true;
    final ws = _socket;
    try {
      if (ws != null && _connected) {
        _flushChunk(force: true);
        _commitCompleter = Completer<void>();
        ws.add(jsonEncode({
          'message_type': 'input_audio_chunk',
          'audio_base_64': '',
          'commit': true,
        }));
        final waitDuration = _combined().isNotEmpty &&
                timeout > const Duration(milliseconds: 350)
            ? const Duration(milliseconds: 350)
            : timeout;
        await _commitCompleter!.future.timeout(waitDuration, onTimeout: () {});
      }
    } catch (_) {
    } finally {
      await _cleanup();
    }

    final result = _combined();
    return result.isEmpty ? null : result;
  }

  @override
  Future<void> cancel() async {
    _closed = true;
    _finishWaiting();
    await _cleanup();
  }

  Future<void> _cleanup() async {
    _connected = false;
    _chunkBuf.clear();
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }
}
