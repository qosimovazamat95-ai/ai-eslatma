import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/app_models.dart';
import 'firebase_service.dart';

class VoiceService {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  final FirebaseService _firebase;

  bool _sttInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  String _lastSpokenText = '';
  AppLang _lastSpokenLang = AppLang.uz;

  VoiceService(this._firebase);

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  String get lastSpokenText => _lastSpokenText;

  Future<void> initialize() async {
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

  Future<void> stopListening() async {
    _isListening = false;
    try {
      await _stt.stop();
    } catch (_) {}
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

    // 1) Hybrid Cloud Neural TTS (Uzbek/Russian/English) when Firebase is online
    if (settings.preferNeuralVoice && _firebase.isCloudEnabled) {
      final cloudAudio = await _firebase.synthesizeSpeech(
        text: text,
        lang: lang,
        voiceStyle: settings.voiceStyle,
      );
      if (cloudAudio != null) {
        try {
          final Uint8List bytes = base64Decode(cloudAudio.base64Audio);
          _player.onPlayerComplete.first.then((_) {
            _isSpeaking = false;
            onComplete();
          });
          await _player.setPlaybackRate(settings.voiceSpeed);
          await _player.play(BytesSource(bytes));
          return;
        } catch (_) {}
      }
    }

    // 2) Device Native TTS Fallback (flutter_tts)
    try {
      final ttsLang = lang == AppLang.ru ? 'ru-RU' : lang == AppLang.en ? 'en-US' : 'uz-UZ';
      await _tts.setLanguage(ttsLang);
      await _tts.setSpeechRate((settings.voiceSpeed * 0.5).clamp(0.25, 0.9));
      await _tts.setPitch(1.0);
      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        onComplete();
      });
      _tts.setErrorHandler((_) {
        _isSpeaking = false;
        onComplete();
      });
      await _tts.speak(text);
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
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
