import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/config/ai_config.dart';
import '../../core/utils/ai_text_formatter.dart';
import 'gemini_client_service.dart';

class VoiceTranscriptionException implements Exception {
  const VoiceTranscriptionException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class VoiceTranscriptionService {
  VoiceTranscriptionService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  final http.Client _client;

  Future<String> transcribe({
    required VoiceEngine engine,
    required Uint8List wavBytes,
    String? geminiApiKey,
    String geminiModel = 'gemini-2.5-flash',
    String? deepgramApiKey,
    String? elevenLabsApiKey,
    List<String> vocabularyHints = const [],
  }) async {
    if (wavBytes.isEmpty) {
      throw const VoiceTranscriptionException('No audio captured.');
    }

    final dedupedHints = <String>[];
    final seen = <String>{};
    for (final raw in vocabularyHints) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final lower = clean.toLowerCase();
      if (seen.add(lower)) dedupedHints.add(clean);
      if (dedupedHints.length >= 25) break;
    }

    switch (engine) {
      case VoiceEngine.elevenLabsScribe:
        return _transcribeWithElevenLabs(
          apiKey: elevenLabsApiKey ?? '',
          wavBytes: wavBytes,
        );
      case VoiceEngine.geminiAudio:
        return _transcribeWithGemini(
          apiKey: geminiApiKey ?? '',
          model: geminiModel,
          wavBytes: wavBytes,
          vocabularyHints: dedupedHints,
        );
      case VoiceEngine.deepgramNova3:
        return _transcribeWithDeepgram(
          apiKey: deepgramApiKey ?? '',
          wavBytes: wavBytes,
          vocabularyHints: dedupedHints.take(15).toList(),
        );
    }
  }

  Future<String> _transcribeWithElevenLabs({
    required String apiKey,
    required Uint8List wavBytes,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const VoiceTranscriptionException(
        'ElevenLabs API key is missing. Add it in Settings or .env.',
      );
    }

    final uri = Uri.parse('https://api.elevenlabs.io/v1/speech-to-text');
    final request = http.MultipartRequest('POST', uri)
      ..headers['xi-api-key'] = trimmedKey
      ..fields['model_id'] = 'scribe_v2'
      ..fields['tag_audio_events'] = 'false'
      ..fields['timestamps_granularity'] = 'none'
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          wavBytes,
          filename: 'voice.wav',
        ),
      );

    final http.Response response;
    try {
      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 12));
      response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const VoiceTranscriptionException(
        'Voice transcription timed out. Please try again.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail =
          'ElevenLabs transcription failed (${response.statusCode}).';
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
      throw VoiceTranscriptionException(detail, statusCode: response.statusCode);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return cleanAiReplyText((json['text']?.toString() ?? '').trim());
  }

  Future<String> _transcribeWithGemini({
    required String apiKey,
    required String model,
    required Uint8List wavBytes,
    required List<String> vocabularyHints,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const VoiceTranscriptionException(
        'Gemini API key is required for voice transcription. Add it in Settings or .env.',
      );
    }

    final hintLine = vocabularyHints.isEmpty
        ? ''
        : '\nAgency terms / names that may appear: ${vocabularyHints.join(', ')}.';

    final prompt = 'Transcribe this audio accurately in the speaker\'s language. '
        'Fix punctuation and remove meaningless filler stutters (um, uh) while preserving meaning and technical terms.$hintLine '
        'Return ONLY the clean transcript text with no markdown, labels, or surrounding quotes. '
        'If there is no intelligible speech, return an empty string.';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
    );
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmedKey,
            },
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                    {
                      'inlineData': {
                        'mimeType': 'audio/wav',
                        'data': base64Encode(wavBytes),
                      },
                    },
                  ],
                },
              ],
              'generationConfig': {
                'thinkingConfig': {
                  'thinkingBudget':
                      GeminiClientService.minimalThinkingBudgetFor(model),
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const VoiceTranscriptionException(
        'Voice transcription timed out. Please try again.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'Gemini audio transcription failed (${response.statusCode}).';
      try {
        final err = jsonDecode(response.body);
        if (err is Map && err['error'] is Map) {
          detail = err['error']['message']?.toString() ?? detail;
        }
      } catch (_) {}
      throw VoiceTranscriptionException(detail, statusCode: response.statusCode);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = json['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      return '';
    }
    final content = (candidates.first as Map)['content'] as Map?;
    final parts = content?['parts'] as List? ?? const [];
    final buf = StringBuffer();
    for (final p in parts) {
      if (p is Map && p['text'] != null) {
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(p['text'].toString().trim());
      }
    }
    return _stripOuterQuotes(cleanAiReplyText(buf.toString()));
  }

  Future<String> _transcribeWithDeepgram({
    required String apiKey,
    required Uint8List wavBytes,
    required List<String> vocabularyHints,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const VoiceTranscriptionException(
        'Deepgram API key is missing. Add DEEPGRAM_API_KEY in Settings or .env, or switch back to Gemini 2.5 Flash Audio.',
      );
    }

    final queryParams = <String, dynamic>{
      'model': 'nova-3',
      'smart_format': 'true',
      'detect_language': 'true',
      if (vocabularyHints.isNotEmpty) 'keyterm': vocabularyHints,
    };

    final uri = Uri(
      scheme: 'https',
      host: 'api.deepgram.com',
      path: '/v1/listen',
      queryParameters: queryParams,
    );

    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Token $trimmedKey',
              'Content-Type': 'audio/wav',
            },
            body: wavBytes,
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const VoiceTranscriptionException(
        'Voice transcription timed out. Please try again.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'Deepgram transcription failed (${response.statusCode}).';
      try {
        final err = jsonDecode(response.body);
        if (err is Map) {
          detail = err['err_msg']?.toString() ??
              err['message']?.toString() ??
              detail;
        }
      } catch (_) {}
      throw VoiceTranscriptionException(detail, statusCode: response.statusCode);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final results = json['results'];
    if (results is! Map) return '';
    final channels = results['channels'];
    if (channels is! List || channels.isEmpty) return '';
    final alternatives = (channels.first as Map)['alternatives'];
    if (alternatives is! List || alternatives.isEmpty) return '';
    final transcript = (alternatives.first as Map)['transcript']?.toString() ?? '';
    return cleanAiReplyText(transcript.trim());
  }

  String _stripOuterQuotes(String input) {
    var text = input.trim();
    if (text.length >= 2 &&
        ((text.startsWith('"') && text.endsWith('"')) ||
            (text.startsWith("'") && text.endsWith("'")))) {
      text = text.substring(1, text.length - 1).trim();
    }
    return text;
  }
}
