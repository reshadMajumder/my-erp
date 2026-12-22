import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_erp/core/config/ai_config.dart';
import 'package:my_erp/data/services/voice_transcription_service.dart';

void main() {
  final sampleWav = Uint8List.fromList([
    82, 73, 70, 70, 36, 0, 0, 0, 87, 65, 86, 69,
  ]);

  test('Gemini 2.5 Flash Audio sends inlineData audio/wav with vocabulary hints and cleans transcript', () async {
    final mockClient = MockClient((req) async {
      expect(req.headers['x-goog-api-key'], 'gem-key');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final parts = ((body['contents'] as List).first as Map)['parts'] as List;
      final prompt = (parts[0] as Map)['text'] as String;
      final inline = (parts[1] as Map)['inlineData'] as Map;

      expect(prompt, contains('Acme E-Commerce'));
      expect(prompt, contains('Sarah Rahman'));
      expect(inline['mimeType'], 'audio/wav');
      expect(base64Decode(inline['data'] as String), sampleWav);

      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '"Push **Sprint 1** by two days for Acme E-Commerce."'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = VoiceTranscriptionService(httpClient: mockClient);
    final transcript = await service.transcribe(
      engine: VoiceEngine.geminiAudio,
      wavBytes: sampleWav,
      geminiApiKey: 'gem-key',
      geminiModel: 'gemini-2.5-flash',
      vocabularyHints: ['Acme E-Commerce', 'acme e-commerce', 'Sarah Rahman'],
    );

    expect(transcript, 'Push Sprint 1 by two days for Acme E-Commerce.');
  });

  test('Deepgram Nova-3 sends Token auth, audio/wav bytes, and keyterms', () async {
    final mockClient = MockClient((req) async {
      expect(req.headers['Authorization'], 'Token dg-key');
      expect(req.headers['Content-Type'], 'audio/wav');
      expect(req.url.host, 'api.deepgram.com');
      expect(req.url.queryParameters['model'], 'nova-3');
      expect(req.url.queryParameters['smart_format'], 'true');
      expect(req.url.queryParametersAll['keyterm'], ['Orbit', 'Nabil']);
      expect(req.bodyBytes, sampleWav);

      return http.Response(
        jsonEncode({
          'results': {
            'channels': [
              {
                'alternatives': [
                  {'transcript': 'Create a proposal for Orbit.'},
                ],
              },
            ],
          },
        }),
        200,
      );
    });

    final service = VoiceTranscriptionService(httpClient: mockClient);
    final transcript = await service.transcribe(
      engine: VoiceEngine.deepgramNova3,
      wavBytes: sampleWav,
      deepgramApiKey: 'dg-key',
      vocabularyHints: ['Orbit', 'Nabil'],
    );

    expect(transcript, 'Create a proposal for Orbit.');
  });

  test('throws VoiceTranscriptionException when key is missing or API returns 401', () async {
    final service = VoiceTranscriptionService(
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'error': {'message': 'Invalid API key'},
            }),
            401,
          )),
    );

    expect(
      () => service.transcribe(
        engine: VoiceEngine.deepgramNova3,
        wavBytes: sampleWav,
        deepgramApiKey: '',
      ),
      throwsA(isA<VoiceTranscriptionException>()),
    );

    expect(
      () => service.transcribe(
        engine: VoiceEngine.geminiAudio,
        wavBytes: sampleWav,
        geminiApiKey: 'bad-key',
      ),
      throwsA(
        isA<VoiceTranscriptionException>()
            .having((e) => e.message, 'message', 'Invalid API key'),
      ),
    );
  });

  test('ElevenLabs Scribe v2 sends multipart WAV with low-latency flags and parses text', () async {
    final mockClient = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.host, 'api.elevenlabs.io');
      expect(req.url.path, '/v1/speech-to-text');
      expect(req.headers['xi-api-key'], 'el-key');
      final bodyText = utf8.decode(req.bodyBytes, allowMalformed: true);
      expect(bodyText, contains('scribe_v2'));
      expect(bodyText, contains('tag_audio_events'));
      expect(bodyText, contains('timestamps_granularity'));
      expect(bodyText, contains('voice.wav'));

      return http.Response(
        jsonEncode({'text': 'Move **Sprint 1** to Friday.'}),
        200,
      );
    });

    final service = VoiceTranscriptionService(httpClient: mockClient);
    final transcript = await service.transcribe(
      engine: VoiceEngine.elevenLabsScribe,
      wavBytes: sampleWav,
      elevenLabsApiKey: 'el-key',
    );

    expect(transcript, 'Move Sprint 1 to Friday.');
  });
}
