import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';
import '../models/app_models.dart';
import 'alarm_helper.dart';
import 'firebase_service.dart';
import 'web_audio_recorder.dart';

class VoiceService {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  final WebAudioRecorder _webRecorder = WebAudioRecorder();
  final FirebaseService _firebase;

  bool _sttInitialized = false;
  bool _isListening = false;
  bool _usingWebRecorder = false;
  bool _isSpeaking = false;
  String _lastSpokenText = '';
  AppLang _lastSpokenLang = AppLang.uz;

  VoiceService(this._firebase);

  bool get isListening => _isListening;
  bool get isUsingWebRecorder => _usingWebRecorder;
  bool get isSpeaking => _isSpeaking;
  String get lastSpokenText => _lastSpokenText;

  Future<void> initialize() async {
    if (kIsWeb) return;
    try {
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playAndRecord,
        [
          IosTextToSpeechAudioCategoryOptions.allowBluetooth,
          IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
          IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
        ],
      );
    } catch (_) {}
  }

  Future<bool> startListening({
    required AppLang lang,
    required void Function(String partial) onPartialResult,
    required void Function(String finalResult) onFinalResult,
    required VoidCallback onStopped,
  }) async {
    await stopSpeaking();

    // On Web (especially iPhone Safari where uz-UZ SpeechRecognition fails), use MediaRecorder -> Gemini Audio
    if (kIsWeb) {
      final started = await _webRecorder.start();
      if (started) {
        _isListening = true;
        _usingWebRecorder = true;
        onPartialResult(
          lang == AppLang.ru
              ? 'Запись... Нажмите ещё раз чтобы отправить'
              : lang == AppLang.en
                  ? 'Recording... Tap again to send'
                  : 'Yozilmoqda... Tugatish uchun yana bosing',
        );
        return true;
      }
    }

    _usingWebRecorder = false;
    try {
      if (!_sttInitialized) {
        _sttInitialized = await _stt.initialize(
          onStatus: (status) {
            if (status == 'done' || status == 'notListening') {
              _isListening = false;
              onStopped();
            }
          },
          onError: (_) {
            _isListening = false;
            onStopped();
          },
        );
      }
      if (!_sttInitialized) return false;

      final localeId = lang == AppLang.ru ? 'ru_RU' : lang == AppLang.en ? 'en_US' : 'uz_UZ';
      _isListening = true;
      await _stt.listen(
        localeId: localeId,
        listenMode: ListenMode.confirmation,
        partialResults: true,
        onResult: (res) {
          if (res.finalResult) {
            _isListening = false;
            onFinalResult(res.recognizedWords);
          } else {
            onPartialResult(res.recognizedWords);
          }
        },
      );
      return true;
    } catch (_) {
      _isListening = false;
      onStopped();
      return false;
    }
  }

  void unlockWebAudio() {
    if (kIsWeb) {
      _webRecorder.unlockAudioPlayback();
    }
  }

  void startWebAudioStream() {
    if (kIsWeb) {
      _isSpeaking = true;
      _webRecorder.startPcmStream();
    }
  }

  void enqueueWebAudioPcmChunk(Uint8List pcmBytes, double playbackRate) {
    if (kIsWeb) {
      _webRecorder.enqueuePcmChunk(pcmBytes, sampleRate: 24000, playbackRate: playbackRate);
    }
  }

  void finishWebAudioStream({
    required String textForRepeat,
    required AppLang lang,
    required VoidCallback onComplete,
  }) {
    _lastSpokenText = textForRepeat;
    _lastSpokenLang = lang;
    if (kIsWeb) {
      _webRecorder.finishPcmStream(onAllEnded: () {
        _isSpeaking = false;
        onComplete();
      });
    } else {
      _isSpeaking = false;
      onComplete();
    }
  }

  Future<RecordedAudioClip?> stopWebRecording() async {
    _isListening = false;
    if (_usingWebRecorder) {
      _usingWebRecorder = false;
      return _webRecorder.stop();
    }
    return null;
  }

  Future<String?> stopListeningAndTranscribe({
    required String geminiApiKey,
    required AppLang lang,
  }) async {
    _isListening = false;
    if (_usingWebRecorder) {
      _usingWebRecorder = false;
      final clip = await _webRecorder.stop();
      if (clip == null || geminiApiKey.trim().isEmpty) return null;
      return _transcribeClipWithGemini(clip, geminiApiKey.trim(), lang);
    }
    try {
      await _stt.stop();
    } catch (_) {}
    return null;
  }

  Future<String?> _transcribeClipWithGemini(RecordedAudioClip clip, String apiKey, AppLang lang) async {
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-lite:generateContent?key=$apiKey',
      );
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {
                      'text':
                          'Transcribe the exact spoken words in this audio (Uzbek, Russian, or English). Return ONLY the transcribed text, nothing else.',
                    },
                    {
                      'inlineData': {
                        'mimeType': clip.mimeType,
                        'data': base64Encode(clip.bytes),
                      },
                    },
                  ],
                }
              ],
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final parts = data['candidates']?.firstOrNull?['content']?['parts'] as List?;
      return parts?.firstOrNull?['text']?.toString().trim();
    } catch (_) {
      return null;
    }
  }

  Future<void> playAlarmChime() async {
    try {
      final wav = AlarmHelper.buildAlarmWav();
      if (kIsWeb) {
        final ok = await _webRecorder.playWavBytes(wav);
        if (ok) return;
      }
      await _player.play(BytesSource(wav, mimeType: 'audio/wav'));
    } catch (_) {}
  }

  Future<void> stopListening() async {
    _isListening = false;
    if (_usingWebRecorder) {
      _usingWebRecorder = false;
      await _webRecorder.stop();
      return;
    }
    try {
      await _stt.stop();
    } catch (_) {}
  }

  String _normalizeTextForTts(String text, AppLang lang) {
    var clean = text
        .replaceAll(RegExp(r'[‘’`´]'), "'")
        .replaceAll('•', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (lang == AppLang.uz) {
      clean = clean.replaceAll("so'm", 'sum');
    }
    return clean;
  }

  Uint8List _ensureWavIfPcm(Uint8List rawBytes, String mimeType) {
    final lower = mimeType.toLowerCase();
    // Already WAV or MP3
    if (lower.contains('wav') || lower.contains('mp3') || lower.contains('mpeg')) {
      if (rawBytes.length >= 4 && rawBytes[0] == 0x52 && rawBytes[1] == 0x49 && rawBytes[2] == 0x46 && rawBytes[3] == 0x46) {
        return rawBytes;
      }
    }
    // Wrap raw 16-bit PCM (Gemini default 24000 Hz mono) in a standard 44-byte RIFF/WAV header
    int sampleRate = 24000;
    final rateMatch = RegExp(r'rate=(\d+)').firstMatch(lower);
    if (rateMatch != null) {
      sampleRate = int.tryParse(rateMatch.group(1)!) ?? 24000;
    }
    const channels = 1;
    const bitsPerSample = 16;
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final dataLen = rawBytes.length;
    final header = ByteData(44);
    header.setUint32(0, 0x52494646, Endian.big); // "RIFF"
    header.setUint32(4, 36 + dataLen, Endian.little);
    header.setUint32(8, 0x57415645, Endian.big); // "WAVE"
    header.setUint32(12, 0x666D7420, Endian.big); // "fmt "
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, channels * (bitsPerSample ~/ 8), Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    header.setUint32(36, 0x64617461, Endian.big); // "data"
    header.setUint32(40, dataLen, Endian.little);

    final wav = Uint8List(44 + dataLen);
    wav.setAll(0, header.buffer.asUint8List());
    wav.setAll(44, rawBytes);
    return wav;
  }

  Future<CloudVoiceAudio?> _callAzureSardorTts({
    required String key,
    required String region,
    required String text,
    required AppLang lang,
    required String voiceStyle,
  }) async {
    try {
      final voiceName = lang == AppLang.ru
          ? (voiceStyle == 'male' ? 'ru-RU-DmitryNeural' : 'ru-RU-SvetlanaNeural')
          : lang == AppLang.en
              ? (voiceStyle == 'male' ? 'en-US-AndrewNeural' : 'en-US-AriaNeural')
              : (voiceStyle == 'male' ? 'uz-UZ-SardorNeural' : 'uz-UZ-MadinaNeural');
      final xmlLang = lang == AppLang.ru ? 'ru-RU' : lang == AppLang.en ? 'en-US' : 'uz-UZ';
      final escaped = text
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
      final ssml =
          "<speak version='1.0' xml:lang='$xmlLang'><voice xml:lang='$xmlLang' name='$voiceName'>$escaped</voice></speak>";

      final reg = region.trim().isEmpty ? 'eastus' : region.trim();
      final uri = Uri.parse('https://$reg.tts.speech.microsoft.com/cognitiveservices/v1');
      final resp = await http
          .post(
            uri,
            headers: {
              'Ocp-Apim-Subscription-Key': key.trim(),
              'Content-Type': 'application/ssml+xml',
              'X-Microsoft-OutputFormat': 'audio-24khz-48kbitrate-mono-mp3',
            },
            body: ssml,
          )
          .timeout(const Duration(seconds: 12));

      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return null;
      return CloudVoiceAudio(base64Encode(resp.bodyBytes), 'audio/mpeg');
    } catch (_) {
      return null;
    }
  }

  Future<CloudVoiceAudio?> _callDirectGeminiTts({
    required String apiKey,
    required String text,
    required AppLang lang,
    required String voiceStyle,
  }) async {
    try {
      final voiceName = voiceStyle == 'male' ? 'Orus' : 'Aoede';

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-tts:generateContent?key=$apiKey',
      );
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': text}
                  ],
                }
              ],
              'generationConfig': {
                'responseModalities': ['AUDIO'],
                'speechConfig': {
                  'voiceConfig': {
                    'prebuiltVoiceConfig': {'voiceName': voiceName},
                  },
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (resp.statusCode != 200) {
        final fallbackUri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-tts:generateContent?key=$apiKey',
        );
        final fbResp = await http
            .post(
              fallbackUri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': text}
                    ],
                  }
                ],
                'generationConfig': {
                  'responseModalities': ['AUDIO'],
                  'speechConfig': {
                    'voiceConfig': {
                      'prebuiltVoiceConfig': {'voiceName': voiceName},
                    },
                  },
                },
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (fbResp.statusCode != 200) return null;
        final fbData = jsonDecode(fbResp.body) as Map<String, dynamic>;
        final fbParts = fbData['candidates']?.firstOrNull?['content']?['parts'] as List?;
        final fbInline = fbParts?.firstOrNull?['inlineData'] as Map<String, dynamic>?;
        final fbB64 = fbInline?['data'] as String?;
        if (fbB64 == null || fbB64.isEmpty) return null;
        return CloudVoiceAudio(fbB64, (fbInline?['mimeType'] ?? 'audio/L16;codec=pcm;rate=24000').toString());
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final candidates = data['candidates'] as List?;
      final parts = candidates?.firstOrNull?['content']?['parts'] as List?;
      final inlineData = parts?.firstOrNull?['inlineData'] as Map<String, dynamic>?;
      final b64 = inlineData?['data'] as String?;
      if (b64 == null || b64.isEmpty) return null;
      final mime = (inlineData?['mimeType'] ?? 'audio/L16;codec=pcm;rate=24000').toString();
      return CloudVoiceAudio(b64, mime);
    } catch (_) {
      return null;
    }
  }

  Future<void> _selectBestDeviceVoice(AppLang lang, String voiceStyle) async {
    try {
      dynamic rawVoices = await _tts.getVoices;
      if (rawVoices is! List || rawVoices.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        rawVoices = await _tts.getVoices;
      }
      if (rawVoices is! List || rawVoices.isEmpty) return;

      final prefix = lang == AppLang.ru ? 'ru' : lang == AppLang.en ? 'en' : 'uz';
      final femaleHints = ['madina', 'aria', 'ava', 'jenny', 'svetlana', 'irina', 'female'];
      final maleHints = ['sardor', 'andrew', 'brian', 'dmitry', 'pavel', 'male'];
      final hints = voiceStyle == 'male' ? maleHints : femaleHints;

      Map<String, String>? bestVoice;
      int bestScore = -1;

      for (final item in rawVoices) {
        if (item is! Map) continue;
        final name = (item['name'] ?? '').toString();
        final locale = (item['locale'] ?? '').toString();
        if (!locale.toLowerCase().startsWith(prefix)) continue;

        int score = 1;
        final low = name.toLowerCase();
        if (low.contains('online') || low.contains('natural') || low.contains('neural')) score += 50;
        if (voiceStyle == 'male' && low.contains('sardor')) score += 100;
        if (voiceStyle == 'female' && low.contains('madina')) score += 100;
        if (hints.any((h) => low.contains(h))) score += 20;
        if (score > bestScore) {
          bestScore = score;
          bestVoice = {'name': name, 'locale': locale};
        }
      }

      if (bestVoice != null) {
        await _tts.setVoice(bestVoice);
      }
    } catch (_) {}
  }

  Future<void> playWavBytes({
    required Uint8List wavBytes,
    required String textForRepeat,
    required AppLang lang,
    required UserSettingsModel settings,
    required VoidCallback onStart,
    required VoidCallback onComplete,
  }) async {
    if (settings.muted) {
      onComplete();
      return;
    }
    await stopSpeaking();
    _lastSpokenText = textForRepeat;
    _lastSpokenLang = lang;
    _isSpeaking = true;
    onStart();
    try {
      if (kIsWeb) {
        final played = await _webRecorder.playWavBytes(
          wavBytes,
          playbackRate: settings.voiceSpeed,
          onEnded: () {
            _isSpeaking = false;
            onComplete();
          },
        );
        if (played) return;
      }
      final sub = _player.onPlayerComplete.listen((_) {});
      sub.onData((_) {
        sub.cancel();
        _isSpeaking = false;
        onComplete();
      });
      await _player.setPlaybackRate(settings.voiceSpeed);
      await _player.play(BytesSource(wavBytes, mimeType: 'audio/wav'));
    } catch (_) {
      _isSpeaking = false;
      onComplete();
    }
  }

  Future<void> speak({
    required String text,
    required AppLang lang,
    required UserSettingsModel settings,
    required VoidCallback onStart,
    required VoidCallback onComplete,
  }) async {
    if (settings.muted || text.trim().isEmpty) {
      onComplete();
      return;
    }

    await stopSpeaking();
    _lastSpokenText = text;
    _lastSpokenLang = lang;
    _isSpeaking = true;
    onStart();

    // 1) Official Azure Sardor/Madina Neural TTS (works identically on iPhone, Android & Chrome!)
    if (settings.azureSpeechKey.trim().isNotEmpty) {
      final azureAudio = await _callAzureSardorTts(
        key: settings.azureSpeechKey,
        region: settings.azureSpeechRegion,
        text: text,
        lang: lang,
        voiceStyle: settings.voiceStyle,
      );
      if (azureAudio != null) {
        try {
          final mp3Bytes = base64Decode(azureAudio.base64Audio);
          final sub = _player.onPlayerComplete.listen((_) {});
          sub.onData((_) {
            sub.cancel();
            _isSpeaking = false;
            onComplete();
          });
          await _player.setPlaybackRate(settings.voiceSpeed);
          await _player.play(BytesSource(mp3Bytes, mimeType: 'audio/mpeg'));
          return;
        } catch (_) {}
      }
    }

    // 2) Gemini 3.8 Neural TTS (via Firebase Cloud Function OR direct user Gemini API key)
    if (settings.preferNeuralVoice || settings.geminiApiKey.trim().isNotEmpty) {
      CloudVoiceAudio? cloudAudio;
      if (_firebase.isCloudEnabled) {
        cloudAudio = await _firebase.synthesizeSpeech(
          text: text,
          lang: lang,
          voiceStyle: settings.voiceStyle,
        );
      } else if (settings.geminiApiKey.trim().isNotEmpty) {
        cloudAudio = await _callDirectGeminiTts(
          apiKey: settings.geminiApiKey.trim(),
          text: text,
          lang: lang,
          voiceStyle: settings.voiceStyle,
        );
      }

      if (cloudAudio != null) {
        try {
          final wavBytes = _ensureWavIfPcm(base64Decode(cloudAudio.base64Audio), cloudAudio.mimeType);
          final sub = _player.onPlayerComplete.listen((_) {});
          sub.onData((_) {
            sub.cancel();
            _isSpeaking = false;
            onComplete();
          });
          await _player.setPlaybackRate(settings.voiceSpeed);
          await _player.play(BytesSource(wavBytes, mimeType: 'audio/wav'));
          return;
        } catch (_) {}
      }
    }

    // 2) Device / Browser Native TTS Fallback with explicit Uzbek voice selection
    try {
      final ttsLang = lang == AppLang.ru ? 'ru-RU' : lang == AppLang.en ? 'en-US' : 'uz-UZ';
      await _tts.setLanguage(ttsLang);
      await _selectBestDeviceVoice(lang, settings.voiceStyle);
      await _tts.setSpeechRate(kIsWeb ? settings.voiceSpeed : (settings.voiceSpeed * 0.5).clamp(0.25, 0.9));
      await _tts.setPitch(1.0);
      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        onComplete();
      });
      _tts.setErrorHandler((_) {
        _isSpeaking = false;
        onComplete();
      });
      await _tts.speak(_normalizeTextForTts(text, lang));
    } catch (_) {
      _isSpeaking = false;
      onComplete();
    }
  }

  Future<void> repeatLast({
    required UserSettingsModel settings,
    required VoidCallback onStart,
    required VoidCallback onComplete,
  }) async {
    if (_lastSpokenText.isEmpty) return;
    await speak(
      text: _lastSpokenText,
      lang: _lastSpokenLang,
      settings: settings,
      onStart: onStart,
      onComplete: onComplete,
    );
  }

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    if (kIsWeb) {
      _webRecorder.stopPlayback();
    }
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
