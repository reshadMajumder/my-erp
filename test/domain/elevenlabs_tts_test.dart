import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_erp/data/services/voice_tts_service.dart';

void main() {
  test('splitForLowLatencyTts keeps first chunk short and groups remaining sentences', () {
    final text = 'Sprint 1 wraps up tomorrow, Boss. '
        'You still have two open goals left in authentication. '
        'The client paid the mid-project chunk yesterday, so cash flow is healthy. '
        'Want me to push the deadline by two days or keep Friday as planned?';
    final chunks = splitForLowLatencyTts(text);
    expect(chunks.length, greaterThanOrEqualTo(2));
    expect(chunks.first.length, lessThanOrEqualTo(160));
    expect(chunks.join(' '), text);
  });

  test('ElevenLabsTtsClient uses eleven_flash_v2_5 and mp3_22050_32 for low latency', () async {
    final fakeMp3 = Uint8List.fromList([73, 68, 51, 3, 0, 0]);
    final mockClient = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.host, 'api.elevenlabs.io');
      expect(req.url.path, '/v1/text-to-speech/JBFqnCBsd6RMkjVDRZzb');
      expect(req.url.queryParameters['output_format'], 'mp3_22050_32');
      expect(req.headers['xi-api-key'], 'el-key');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['model_id'], 'eleven_flash_v2_5');
      expect(body['text'], 'Hey Boss.');
      return http.Response.bytes(fakeMp3, 200);
    });

    final client = ElevenLabsTtsClient(httpClient: mockClient);
    final bytes = await client.synthesize(
      apiKey: 'el-key',
      voiceId: 'JBFqnCBsd6RMkjVDRZzb',
      text: 'Hey Boss.',
    );

    expect(bytes, fakeMp3);
  });

  test('ElevenLabsTtsClient throws ElevenLabsTtsException on 401', () async {
    final mockClient = MockClient((_) async => http.Response(
          jsonEncode({
            'detail': {'message': 'Invalid API key'},
          }),
          401,
        ));
    final client = ElevenLabsTtsClient(httpClient: mockClient);
    expect(
      () => client.synthesize(
        apiKey: 'bad',
        voiceId: 'JBFqnCBsd6RMkjVDRZzb',
        text: 'Hi',
      ),
      throwsA(
        isA<ElevenLabsTtsException>()
            .having((e) => e.message, 'message', 'Invalid API key'),
      ),
    );
  });
}
