import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/config/ai_config.dart';

/// Splits text into short sentence chunks so ElevenLabs Flash v2.5 starts
/// playing the first audio chunk fast while prefetching the rest in parallel.
List<String> splitForLowLatencyTts(String rawText) {
  final cleaned = rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (cleaned.isEmpty) return const [];
  if (cleaned.length <= 120) return [cleaned];

  final sentences = cleaned
      .split(RegExp(r'(?<=[.!?।])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (sentences.isEmpty) return [cleaned];

  final chunks = <String>[];
  var current = '';
  for (final sentence in sentences) {
    final limit = chunks.isEmpty ? 120 : 280;
    if (current.isEmpty) {
      current = sentence;
    } else if (current.length + 1 + sentence.length <= limit) {
      current = '$current $sentence';
    } else {
      chunks.add(current);
      current = sentence;
    }
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}

class ElevenLabsTtsException implements Exception {
  const ElevenLabsTtsException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ElevenLabsTtsClient {
  ElevenLabsTtsClient({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  final http.Client _client;

  Future<Uint8List> synthesize({
    required String apiKey,
    required String voiceId,
    required String text,
    String modelId = 'eleven_flash_v2_5',
    String outputFormat = 'mp3_22050_32',
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const ElevenLabsTtsException('ElevenLabs API key is missing.');
    }
    final resolvedVoice =
        voiceId.trim().isEmpty ? kDefaultElevenLabsVoiceId : voiceId.trim();

    final uri = Uri(
      scheme: 'https',
      host: 'api.elevenlabs.io',
      path: '/v1/text-to-speech/$resolvedVoice',
      queryParameters: {'output_format': outputFormat},
    );

    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'xi-api-key': trimmedKey,
              'Content-Type': 'application/json',
              'Accept': 'audio/mpeg',
            },
            body: jsonEncode({
              'text': text,
              'model_id': modelId,
              'voice_settings': {
                'stability': 0.5,
                'similarity_boost': 0.75,
              },
            }),
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const ElevenLabsTtsException(
        'ElevenLabs TTS timed out. Falling back to device voice.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'ElevenLabs TTS failed (${response.statusCode}).';
      try {
        final err = jsonDecode(response.body);
        if (err is Map) {
          final d = err['detail'];
          if (d is Map && d['message'] != null) {
            detail = d['message'].toString();
          } else if (d != null) {
            detail = d.toString();
          }
        }
      } catch (_) {}
      throw ElevenLabsTtsException(detail, statusCode: response.statusCode);
    }

    return response.bodyBytes;
  }
}

abstract class VoiceTtsService {
  void setHandlers({
    required VoidCallback onComplete,
    required VoidCallback onError,
  });

  Future<void> speak(
    String text, {
    TtsEngine engine = TtsEngine.deviceNative,
    String? elevenLabsApiKey,
    String? voiceId,
  });

  Future<void> stop();
  void dispose();
}

/// Low-latency pipelined ElevenLabs Flash v2.5 TTS with in-memory LRU cache,
/// falling back cleanly to free zero-dependency native OS TTS (AVSpeechSynthesizer / TextToSpeech).
class FlutterVoiceTtsService implements VoiceTtsService {
  FlutterVoiceTtsService({ElevenLabsTtsClient? elevenLabsClient})
      : _elevenClient = elevenLabsClient ?? ElevenLabsTtsClient();

  static const MethodChannel _channel = MethodChannel('com.myerp/tts');
  static const int _maxCacheEntries = 12;

  final ElevenLabsTtsClient _elevenClient;
  final LinkedHashMap<String, Uint8List> _audioCache = LinkedHashMap();

  bool _handlerRegistered = false;
  int _playbackGeneration = 0;
  Completer<bool>? _chunkCompleter;
  VoidCallback? _onComplete;
  VoidCallback? _onError;

  @override
  void setHandlers({
    required VoidCallback onComplete,
    required VoidCallback onError,
  }) {
    _onComplete = onComplete;
    _onError = onError;
  }

  void _ensureHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      final completer = _chunkCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete(call.method == 'onComplete');
        return;
      }
      switch (call.method) {
        case 'onComplete':
          _onComplete?.call();
          break;
        case 'onError':
          _onError?.call();
          break;
      }
    });
  }

  Future<Uint8List> _fetchOrCacheChunk({
    required String apiKey,
    required String voiceId,
    required String chunk,
  }) async {
    final key = '$voiceId|$chunk';
    final cached = _audioCache.remove(key);
    if (cached != null) {
      // Refresh LRU order.
      _audioCache[key] = cached;
      return cached;
    }
    final bytes = await _elevenClient.synthesize(
      apiKey: apiKey,
      voiceId: voiceId,
      text: chunk,
    );
    _audioCache[key] = bytes;
    while (_audioCache.length > _maxCacheEntries) {
      _audioCache.remove(_audioCache.keys.first);
    }
    return bytes;
  }

  @override
  Future<void> speak(
    String text, {
    TtsEngine engine = TtsEngine.deviceNative,
    String? elevenLabsApiKey,
    String? voiceId,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) {
      _onComplete?.call();
      return;
    }

    final gen = ++_playbackGeneration;
    _cancelChunkWaiter();

    final useEleven = engine == TtsEngine.elevenLabsFlash &&
        (elevenLabsApiKey?.trim().isNotEmpty ?? false);

    if (!useEleven) {
      await _speakNativeFallback(clean);
      return;
    }

    final apiKey = elevenLabsApiKey!.trim();
    final resolvedVoice = (voiceId?.trim().isNotEmpty ?? false)
        ? voiceId!.trim()
        : kDefaultElevenLabsVoiceId;
    final chunks = splitForLowLatencyTts(clean);

    try {
      _ensureHandlerRegistered();
      Future<Uint8List>? nextFetch = _fetchOrCacheChunk(
        apiKey: apiKey,
        voiceId: resolvedVoice,
        chunk: chunks.first,
      );

      for (var i = 0; i < chunks.length; i++) {
        final bytes = await nextFetch!;
        if (gen != _playbackGeneration) return;

        // Prefetch next chunk in parallel while current chunk plays.
        nextFetch = (i + 1 < chunks.length)
            ? _fetchOrCacheChunk(
                apiKey: apiKey,
                voiceId: resolvedVoice,
                chunk: chunks[i + 1],
              )
            : null;

        final playedOk = await _playBytesAndAwait(bytes, gen);
        if (gen != _playbackGeneration) return;
        if (!playedOk && i == 0) {
          await _speakNativeFallback(clean);
          return;
        }
      }

      if (gen == _playbackGeneration) {
        _onComplete?.call();
      }
    } catch (_) {
      if (gen == _playbackGeneration) {
        await _speakNativeFallback(clean);
      }
    }
  }

  Future<bool> _playBytesAndAwait(Uint8List bytes, int gen) async {
    if (gen != _playbackGeneration) return false;
    final completer = Completer<bool>();
    _chunkCompleter = completer;
    try {
      await _channel.invokeMethod<void>('playAudioBytes', {'bytes': bytes});
    } catch (_) {
      if (!completer.isCompleted) completer.complete(false);
    }
    final ok = await completer.future.timeout(
      const Duration(seconds: 45),
      onTimeout: () => true,
    );
    if (identical(_chunkCompleter, completer)) {
      _chunkCompleter = null;
    }
    return ok;
  }

  Future<void> _speakNativeFallback(String text) async {
    try {
      _ensureHandlerRegistered();
      await _channel.invokeMethod<void>('speak', {'text': text});
    } catch (_) {
      _onError?.call();
    }
  }

  void _cancelChunkWaiter() {
    final c = _chunkCompleter;
    _chunkCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete(false);
    }
  }

  @override
  Future<void> stop() async {
    ++_playbackGeneration;
    _cancelChunkWaiter();
    if (!_handlerRegistered) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
  }

  @override
  void dispose() {
    ++_playbackGeneration;
    _cancelChunkWaiter();
    if (!_handlerRegistered) return;
    try {
      _channel.invokeMethod<void>('stop');
    } catch (_) {}
    _channel.setMethodCallHandler(null);
    _handlerRegistered = false;
  }
}
