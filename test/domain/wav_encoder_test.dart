import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/utils/wav_encoder.dart';

void main() {
  test('WavEncoder writes valid 44-byte RIFF/WAVE header for 16kHz mono PCM-16', () {
    final pcm = Uint8List(320); // 160 samples = 10ms
    final wav = WavEncoder.encodePcm16(pcm);

    expect(wav.length, 44 + 320);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
    expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');

    final data = ByteData.sublistView(wav);
    expect(data.getUint32(4, Endian.little), 36 + 320);
    expect(data.getUint32(16, Endian.little), 16); // PCM fmt chunk size
    expect(data.getUint16(20, Endian.little), 1); // PCM format
    expect(data.getUint16(22, Endian.little), 1); // mono
    expect(data.getUint32(24, Endian.little), 16000); // sample rate
    expect(data.getUint32(28, Endian.little), 32000); // byte rate
    expect(data.getUint16(32, Endian.little), 2); // block align
    expect(data.getUint16(34, Endian.little), 16); // bits per sample
    expect(data.getUint32(40, Endian.little), 320); // data size
  });

  test('computeNormalizedAmplitude returns 0 for silence and bounded positive value for signal', () {
    final silence = Uint8List(64);
    expect(WavEncoder.computeNormalizedAmplitude(silence), 0.0);

    final signal = Uint8List(64);
    final view = ByteData.sublistView(signal);
    for (var i = 0; i < 32; i++) {
      view.setInt16(i * 2, 6000, Endian.little);
    }
    final level = WavEncoder.computeNormalizedAmplitude(signal);
    expect(level, closeTo(0.5, 0.01));

    final loud = Uint8List(64);
    final loudView = ByteData.sublistView(loud);
    for (var i = 0; i < 32; i++) {
      loudView.setInt16(i * 2, 30000, Endian.little);
    }
    expect(WavEncoder.computeNormalizedAmplitude(loud), 1.0);
  });
}
