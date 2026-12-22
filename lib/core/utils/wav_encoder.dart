import 'dart:math' as math;
import 'dart:typed_data';

class WavEncoder {
  const WavEncoder._();

  /// Wraps raw little-endian PCM bytes into a standard 44-byte RIFF/WAVE container.
  static Uint8List encodePcm16(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
    int channels = 1,
    int bitsPerSample = 16,
  }) {
    final dataLen = pcmBytes.length;
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final output = Uint8List(44 + dataLen);
    final header = ByteData.view(output.buffer);

    void writeAscii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        output[offset + i] = value.codeUnitAt(i);
      }
    }

    writeAscii(0, 'RIFF');
    header.setUint32(4, 36 + dataLen, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    header.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    header.setUint32(40, dataLen, Endian.little);

    output.setRange(44, 44 + dataLen, pcmBytes);
    return output;
  }

  /// Computes a normalized RMS amplitude (0.0..1.0) from 16-bit signed LE PCM bytes.
  static double computeNormalizedAmplitude(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount == 0) return 0.0;
    final view = ByteData.sublistView(pcmBytes);
    double sumSq = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final sample = view.getInt16(i * 2, Endian.little);
      sumSq += sample * sample;
    }
    final rms = math.sqrt(sumSq / sampleCount);
    return (rms / 12000.0).clamp(0.0, 1.0);
  }
}
