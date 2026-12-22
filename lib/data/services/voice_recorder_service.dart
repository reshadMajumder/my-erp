import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import '../../core/utils/wav_encoder.dart';

abstract class VoiceRecorderService {
  Future<bool> hasPermission();
  Future<void> start({
    required void Function(double level) onLevel,
    void Function(Uint8List pcmChunk)? onPcmChunk,
  });
  Future<Uint8List?> stopAndBuildWav();
  Future<void> cancel();
  void dispose();
}

class RecordVoiceRecorderService implements VoiceRecorderService {
  static const int _sampleRate = 16000;
  static const int _maxPcmBytes = 14 * 1024 * 1024; // ~7.5 min mono 16-bit PCM
  static const int _minPcmBytes = 640; // ~20 ms minimum

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _streamSub;
  BytesBuilder _buffer = BytesBuilder(copy: false);

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  @override
  Future<bool> hasPermission() async {
    return _ensureRecorder().hasPermission();
  }

  @override
  Future<void> start({
    required void Function(double level) onLevel,
    void Function(Uint8List pcmChunk)? onPcmChunk,
  }) async {
    final recorder = _ensureRecorder();
    await _streamSub?.cancel();
    _buffer = BytesBuilder(copy: false);

    final stream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
      ),
    );

    _streamSub = stream.listen((chunk) {
      if (chunk.isEmpty) return;
      if (_buffer.length < _maxPcmBytes) {
        final remaining = _maxPcmBytes - _buffer.length;
        if (chunk.length <= remaining) {
          _buffer.add(chunk);
        } else {
          _buffer.add(Uint8List.sublistView(chunk, 0, remaining));
        }
      }
      onPcmChunk?.call(chunk);
      onLevel(WavEncoder.computeNormalizedAmplitude(chunk));
    });
  }

  @override
  Future<Uint8List?> stopAndBuildWav() async {
    await _streamSub?.cancel();
    _streamSub = null;
    try {
      await _recorder?.stop();
    } catch (_) {}

    final pcmBytes = _buffer.takeBytes();
    if (pcmBytes.length < _minPcmBytes) {
      return null;
    }
    return WavEncoder.encodePcm16(
      pcmBytes,
      sampleRate: _sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );
  }

  @override
  Future<void> cancel() async {
    await _streamSub?.cancel();
    _streamSub = null;
    _buffer.clear();
    try {
      await _recorder?.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    _streamSub = null;
    _buffer.clear();
    _recorder?.dispose();
    _recorder = null;
  }
}
