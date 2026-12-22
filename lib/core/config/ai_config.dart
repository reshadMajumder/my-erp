import 'package:shared_preferences/shared_preferences.dart';

import 'env_file_loader.dart';

enum GeminiKeySource { none, saved, dartDefine, envFile }

enum VoiceEngine {
  elevenLabsScribe('elevenlabs_scribe', 'ElevenLabs Scribe (Fastest)'),
  geminiAudio('gemini_audio', 'Gemini 2.5 Flash Audio'),
  deepgramNova3('deepgram_nova3', 'Deepgram Nova-3 (Pro STT)');

  const VoiceEngine(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static VoiceEngine fromDb(String? value) {
    return VoiceEngine.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => VoiceEngine.geminiAudio,
    );
  }
}

enum TtsEngine {
  elevenLabsFlash('elevenlabs_flash', 'ElevenLabs Flash'),
  deviceNative('device_native', 'Device Free');

  const TtsEngine(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static TtsEngine fromDb(String? value) {
    return TtsEngine.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TtsEngine.deviceNative,
    );
  }
}

const List<(String, String)> kElevenLabsVoices = [
  ('JBFqnCBsd6RMkjVDRZzb', 'George'),
  ('21m00Tcm4TlvDq8ikWAM', 'Rachel'),
  ('EXAVITQu4vr4xnSDxMaL', 'Sarah'),
  ('TX3LPaxmHKxFdv7VOQHJ', 'Liam'),
  ('CwhRBWXzGAHq8TQ4Fs17', 'Roger'),
  ('IKne3meq5aSn9XLyUdCD', 'Charlie'),
];

const String kDefaultElevenLabsVoiceId = 'JBFqnCBsd6RMkjVDRZzb';

const List<String> kSupportedGeminiModels = [
  'gemini-2.5-flash',
  'gemini-2.5-pro',
  'gemini-2.5-flash-lite',
];

class AiConfig {
  AiConfig({
    this.apiKey,
    this.keySource = GeminiKeySource.none,
    this.model = 'gemini-2.5-flash',
    this.proactiveEnabled = true,
    this.voiceEngine = VoiceEngine.geminiAudio,
    this.deepgramApiKey,
    this.deepgramKeySource = GeminiKeySource.none,
    this.elevenLabsApiKey,
    this.elevenLabsKeySource = GeminiKeySource.none,
    this.ttsEngine = TtsEngine.deviceNative,
    this.elevenLabsVoiceId = kDefaultElevenLabsVoiceId,
    this.autoSendVoice = false,
    this.autoSpeakReplies = false,
    this.alwaysOnOverlayEnabled = true,
  });

  static const String _keyPrefs = 'erp_gemini_api_key';
  static const String _modelPrefs = 'erp_gemini_model';
  static const String _proactivePrefs = 'erp_ai_proactive_enabled';
  static const String _voiceEnginePrefs = 'erp_voice_engine';
  static const String _deepgramKeyPrefs = 'erp_deepgram_api_key';
  static const String _elevenLabsKeyPrefs = 'erp_elevenlabs_api_key';
  static const String _ttsEnginePrefs = 'erp_tts_engine';
  static const String _elevenLabsVoicePrefs = 'erp_elevenlabs_voice_id';
  static const String _autoSendVoicePrefs = 'erp_auto_send_voice';
  static const String _autoSpeakRepliesPrefs = 'erp_auto_speak_replies';
  static const String _alwaysOnOverlayPrefs = 'erp_ai_always_on_overlay';
  static const String _dartDefineKey = String.fromEnvironment('GEMINI_API_KEY');
  static const String _dartDefineDeepgramKey =
      String.fromEnvironment('DEEPGRAM_API_KEY');
  static const String _dartDefineElevenLabsKey =
      String.fromEnvironment('ELEVENLABS_API_KEY');

  String? apiKey;
  GeminiKeySource keySource;
  String model;
  bool proactiveEnabled;
  VoiceEngine voiceEngine;
  String? deepgramApiKey;
  GeminiKeySource deepgramKeySource;
  String? elevenLabsApiKey;
  GeminiKeySource elevenLabsKeySource;
  TtsEngine ttsEngine;
  String elevenLabsVoiceId;
  bool autoSendVoice;
  bool autoSpeakReplies;
  bool alwaysOnOverlayEnabled;

  bool get hasApiKey => apiKey != null && apiKey!.trim().isNotEmpty;
  bool get hasDeepgramKey =>
      deepgramApiKey != null && deepgramApiKey!.trim().isNotEmpty;
  bool get hasElevenLabsKey =>
      elevenLabsApiKey != null && elevenLabsApiKey!.trim().isNotEmpty;

  String _maskKey(String? raw) {
    final k = raw?.trim();
    if (k == null || k.isEmpty) return 'Not configured';
    if (k.length <= 8) return '••••••••';
    return '${k.substring(0, 4)}••••••${k.substring(k.length - 4)}';
  }

  String _sourceLabel(GeminiKeySource src) {
    switch (src) {
      case GeminiKeySource.saved:
        return 'Saved on device';
      case GeminiKeySource.dartDefine:
        return '--dart-define';
      case GeminiKeySource.envFile:
        return '.env file';
      case GeminiKeySource.none:
        return 'Not set';
    }
  }

  String get maskedApiKey => _maskKey(apiKey);
  String get keySourceLabel => _sourceLabel(keySource);
  String get maskedDeepgramKey => _maskKey(deepgramApiKey);
  String get deepgramKeySourceLabel => _sourceLabel(deepgramKeySource);
  String get maskedElevenLabsKey => _maskKey(elevenLabsApiKey);
  String get elevenLabsKeySourceLabel => _sourceLabel(elevenLabsKeySource);

  static Future<AiConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedModel = prefs.getString(_modelPrefs)?.trim();
    final model = (savedModel != null &&
            kSupportedGeminiModels.contains(savedModel))
        ? savedModel
        : 'gemini-2.5-flash';
    final proactive = prefs.getBool(_proactivePrefs) ?? true;
    final savedVoiceEngine = prefs.getString(_voiceEnginePrefs);
    final savedTtsEngine = prefs.getString(_ttsEnginePrefs);
    final savedVoiceId = prefs.getString(_elevenLabsVoicePrefs)?.trim();
    final voiceId = (savedVoiceId != null && savedVoiceId.isNotEmpty)
        ? savedVoiceId
        : kDefaultElevenLabsVoiceId;
    final autoSendVoice = prefs.getBool(_autoSendVoicePrefs) ?? false;
    final autoSpeakReplies = prefs.getBool(_autoSpeakRepliesPrefs) ?? false;
    final alwaysOnOverlay = prefs.getBool(_alwaysOnOverlayPrefs) ?? true;

    String? resolvedGeminiKey;
    var resolvedGeminiSource = GeminiKeySource.none;
    final savedKey = prefs.getString(_keyPrefs)?.trim();
    if (savedKey != null && savedKey.isNotEmpty) {
      resolvedGeminiKey = savedKey;
      resolvedGeminiSource = GeminiKeySource.saved;
    } else if (_dartDefineKey.trim().isNotEmpty) {
      resolvedGeminiKey = _dartDefineKey.trim();
      resolvedGeminiSource = GeminiKeySource.dartDefine;
    } else {
      final envKey = await loadEnvValueFromFile(const ['GEMINI_API_KEY']);
      if (envKey != null && envKey.trim().isNotEmpty) {
        resolvedGeminiKey = envKey.trim();
        resolvedGeminiSource = GeminiKeySource.envFile;
      }
    }

    String? resolvedDeepgramKey;
    var resolvedDeepgramSource = GeminiKeySource.none;
    final savedDg = prefs.getString(_deepgramKeyPrefs)?.trim();
    if (savedDg != null && savedDg.isNotEmpty) {
      resolvedDeepgramKey = savedDg;
      resolvedDeepgramSource = GeminiKeySource.saved;
    } else if (_dartDefineDeepgramKey.trim().isNotEmpty) {
      resolvedDeepgramKey = _dartDefineDeepgramKey.trim();
      resolvedDeepgramSource = GeminiKeySource.dartDefine;
    } else {
      final envDg = await loadEnvValueFromFile(const ['DEEPGRAM_API_KEY']);
      if (envDg != null && envDg.trim().isNotEmpty) {
        resolvedDeepgramKey = envDg.trim();
        resolvedDeepgramSource = GeminiKeySource.envFile;
      }
    }

    String? resolvedElevenKey;
    var resolvedElevenSource = GeminiKeySource.none;
    final savedEl = prefs.getString(_elevenLabsKeyPrefs)?.trim();
    if (savedEl != null && savedEl.isNotEmpty) {
      resolvedElevenKey = savedEl;
      resolvedElevenSource = GeminiKeySource.saved;
    } else if (_dartDefineElevenLabsKey.trim().isNotEmpty) {
      resolvedElevenKey = _dartDefineElevenLabsKey.trim();
      resolvedElevenSource = GeminiKeySource.dartDefine;
    } else {
      final envEl = await loadEnvValueFromFile(const [
        'ELEVENLABS_API_KEY',
        'ELEVEN_LABS_API_KEY',
        'ELLEVEN_LABS_API_KEY',
      ]);
      if (envEl != null && envEl.trim().isNotEmpty) {
        resolvedElevenKey = envEl.trim();
        resolvedElevenSource = GeminiKeySource.envFile;
      }
    }

    final voiceEngine = savedVoiceEngine != null
        ? VoiceEngine.fromDb(savedVoiceEngine)
        : (resolvedElevenKey != null
            ? VoiceEngine.elevenLabsScribe
            : VoiceEngine.geminiAudio);
    final ttsEngine = savedTtsEngine != null
        ? TtsEngine.fromDb(savedTtsEngine)
        : (resolvedElevenKey != null
            ? TtsEngine.elevenLabsFlash
            : TtsEngine.deviceNative);

    return AiConfig(
      apiKey: resolvedGeminiKey,
      keySource: resolvedGeminiSource,
      model: model,
      proactiveEnabled: proactive,
      voiceEngine: voiceEngine,
      deepgramApiKey: resolvedDeepgramKey,
      deepgramKeySource: resolvedDeepgramSource,
      elevenLabsApiKey: resolvedElevenKey,
      elevenLabsKeySource: resolvedElevenSource,
      ttsEngine: ttsEngine,
      elevenLabsVoiceId: voiceId,
      autoSendVoice: autoSendVoice,
      autoSpeakReplies: autoSpeakReplies,
      alwaysOnOverlayEnabled: alwaysOnOverlay,
    );
  }

  Future<void> saveApiKey(String rawKey) async {
    final cleaned = rawKey.trim();
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_keyPrefs);
      final reloaded = await AiConfig.load();
      apiKey = reloaded.apiKey;
      keySource = reloaded.keySource;
      return;
    }
    await prefs.setString(_keyPrefs, cleaned);
    apiKey = cleaned;
    keySource = GeminiKeySource.saved;
  }

  Future<void> saveDeepgramApiKey(String rawKey) async {
    final cleaned = rawKey.trim();
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_deepgramKeyPrefs);
      final reloaded = await AiConfig.load();
      deepgramApiKey = reloaded.deepgramApiKey;
      deepgramKeySource = reloaded.deepgramKeySource;
      return;
    }
    await prefs.setString(_deepgramKeyPrefs, cleaned);
    deepgramApiKey = cleaned;
    deepgramKeySource = GeminiKeySource.saved;
  }

  Future<void> saveElevenLabsApiKey(String rawKey) async {
    final cleaned = rawKey.trim();
    final prefs = await SharedPreferences.getInstance();
    if (cleaned.isEmpty) {
      await prefs.remove(_elevenLabsKeyPrefs);
      final reloaded = await AiConfig.load();
      elevenLabsApiKey = reloaded.elevenLabsApiKey;
      elevenLabsKeySource = reloaded.elevenLabsKeySource;
      return;
    }
    await prefs.setString(_elevenLabsKeyPrefs, cleaned);
    elevenLabsApiKey = cleaned;
    elevenLabsKeySource = GeminiKeySource.saved;
  }

  Future<void> saveTtsEngine(TtsEngine engine) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ttsEnginePrefs, engine.dbValue);
    ttsEngine = engine;
  }

  Future<void> saveElevenLabsVoiceId(String voiceId) async {
    final cleaned = voiceId.trim();
    if (cleaned.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_elevenLabsVoicePrefs, cleaned);
    elevenLabsVoiceId = cleaned;
  }

  Future<void> saveModel(String nextModel) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelPrefs, nextModel);
    model = nextModel;
  }

  Future<void> saveProactiveEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_proactivePrefs, enabled);
    proactiveEnabled = enabled;
  }

  Future<void> saveVoiceEngine(VoiceEngine engine) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_voiceEnginePrefs, engine.dbValue);
    voiceEngine = engine;
  }

  Future<void> saveAutoSendVoice(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSendVoicePrefs, enabled);
    autoSendVoice = enabled;
  }

  Future<void> saveAutoSpeakReplies(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSpeakRepliesPrefs, enabled);
    autoSpeakReplies = enabled;
  }

  Future<void> saveAlwaysOnOverlayEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_alwaysOnOverlayPrefs, enabled);
    alwaysOnOverlayEnabled = enabled;
  }
}
