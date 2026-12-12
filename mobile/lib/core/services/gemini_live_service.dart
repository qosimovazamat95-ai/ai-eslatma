import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/app_models.dart';

class GeminiLiveTurnResult {
  final String text;
  final Uint8List? wavAudio;
  final String? userTranscript;
  final bool streamedPlaybackUsed;
  const GeminiLiveTurnResult({
    required this.text,
    this.wavAudio,
    this.userTranscript,
    this.streamedPlaybackUsed = false,
  });
}

class _WarmedLiveSession {
  final WebSocketChannel channel;
  final Stream<dynamic> stream;
  final Completer<void> setupReady;
  final String voiceStyle;
  final DateTime createdAt;

  _WarmedLiveSession({
    required this.channel,
    required this.stream,
    required this.setupReady,
    required this.voiceStyle,
  }) : createdAt = DateTime.now();

  void dispose() {
    try {
      channel.sink.close();
    } catch (_) {}
  }
}

class GeminiLiveService {
  static _WarmedLiveSession? _warmed;

  /// Pre-connects and completes `setup` while the user is still speaking,
  /// removing ~1 second of WebSocket handshake + setup latency at turn end.
  static void warmSession({
    required String apiKey,
    required String systemContext,
    required String voiceStyle,
  }) {
    final key = apiKey.trim();
    if (key.isEmpty) return;
    _warmed?.dispose();
    _warmed = null;

    try {
      final uri = Uri.parse(
        'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=$key',
      );
      final channel = WebSocketChannel.connect(uri);
      final stream = channel.stream.asBroadcastStream();
      final setupReady = Completer<void>();
      final session = _WarmedLiveSession(
        channel: channel,
        stream: stream,
        setupReady: setupReady,
        voiceStyle: voiceStyle,
      );
      _warmed = session;

      late final StreamSubscription sub;
      sub = stream.listen(
        (raw) {
          try {
            final jsonStr = raw is String ? raw : (raw is List<int> ? utf8.decode(raw) : '');
            if (jsonStr.isEmpty) return;
            final msg = jsonDecode(jsonStr) as Map<String, dynamic>;
            if (msg['setupComplete'] != null && !setupReady.isCompleted) {
              setupReady.complete();
              sub.cancel();
            }
          } catch (_) {}
        },
        onError: (_) {
          if (!setupReady.isCompleted) setupReady.completeError('ws_err');
          sub.cancel();
        },
        onDone: () {
          if (!setupReady.isCompleted) setupReady.completeError('ws_done');
          sub.cancel();
        },
      );

      channel.ready.then((_) {
        if (!identical(_warmed, session)) return;
        final voiceName = voiceStyle == 'male' ? 'Orus' : 'Aoede';
        channel.sink.add(jsonEncode({
          'setup': {
            'model': 'models/gemini-3.8-live',
            'generationConfig': {
              'responseModalities': ['AUDIO'],
              'speechConfig': {
                'voiceConfig': {
                  'prebuiltVoiceConfig': {'voiceName': voiceName},
                },
              },
            },
            'inputAudioTranscription': {},
            'outputAudioTranscription': {},
            'systemInstruction': {
              'parts': [
                {'text': systemContext}
              ],
            },
          },
        }));
      }).catchError((_) {
        if (!setupReady.isCompleted) setupReady.completeError('ready_err');
      });
    } catch (_) {}
  }

  static Future<GeminiLiveTurnResult?> runLiveTurn({
    required String apiKey,
    required String userText,
    required String systemContext,
    required AppLang lang,
    required String voiceStyle,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
  }) {
    return _runSocketTurn(
      apiKey: apiKey,
      parts: [
        {'text': userText},
      ],
      systemContext: systemContext,
      voiceStyle: voiceStyle,
      onPcmChunk: onPcmChunk,
    );
  }

  static Future<GeminiLiveTurnResult?> runLiveAudioTurn({
    required String apiKey,
    required Uint8List pcm16kBytes,
    required String systemContext,
    required AppLang lang,
    required String voiceStyle,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
  }) {
    return _runSocketTurn(
      apiKey: apiKey,
      parts: [
        {
          'inlineData': {
            'mimeType': 'audio/pcm;rate=16000',
            'data': base64Encode(pcm16kBytes),
          },
        },
      ],
      systemContext: systemContext,
      voiceStyle: voiceStyle,
      onPcmChunk: onPcmChunk,
    );
  }

  static Future<GeminiLiveTurnResult?> _runSocketTurn({
    required String apiKey,
    required List<Map<String, dynamic>> parts,
    required String systemContext,
    required String voiceStyle,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
  }) async {
    WebSocketChannel? channel;
    StreamSubscription? sub;
    final completer = Completer<GeminiLiveTurnResult?>();

    try {
      final warmed = _warmed;
      _warmed = null;
      final canReuseWarmed = warmed != null &&
          warmed.voiceStyle == voiceStyle &&
          DateTime.now().difference(warmed.createdAt).inSeconds < 25;

      late final Stream<dynamic> stream;
      bool alreadySetup = false;

      if (canReuseWarmed) {
        channel = warmed.channel;
        stream = warmed.stream;
        try {
          await warmed.setupReady.future.timeout(const Duration(seconds: 4));
          alreadySetup = true;
        } catch (_) {
          warmed.dispose();
          channel = null;
        }
      } else {
        warmed?.dispose();
      }

      if (channel == null) {
        final uri = Uri.parse(
          'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=${apiKey.trim()}',
        );
        channel = WebSocketChannel.connect(uri);
        await channel.ready;
        stream = channel.stream;
      }

      final activeChannel = channel;
      final voiceName = voiceStyle == 'male' ? 'Orus' : 'Aoede';
      final pcmChunks = <int>[];
      final textBuf = StringBuffer();
      final inTextBuf = StringBuffer();
      bool streamedAny = false;

      void sendTurn() {
        activeChannel.sink.add(jsonEncode({
          'clientContent': {
            'turns': [
              {
                'role': 'user',
                'parts': parts,
              }
            ],
            'turnComplete': true,
          },
        }));
      }

      void finish() {
        if (completer.isCompleted) return;
        final txt = textBuf.toString().trim();
        final inTxt = inTextBuf.toString().trim();
        Uint8List? wav;
        if (!streamedAny && pcmChunks.isNotEmpty) {
          wav = _wrapPcmAsWav(Uint8List.fromList(pcmChunks), sampleRate: 24000);
        }
        if (txt.isEmpty && wav == null && !streamedAny) {
          completer.complete(null);
        } else {
          completer.complete(GeminiLiveTurnResult(
            text: txt,
            wavAudio: wav,
            userTranscript: inTxt.isEmpty ? null : inTxt,
            streamedPlaybackUsed: streamedAny,
          ));
        }
      }

      sub = stream.listen(
        (raw) {
          try {
            String jsonStr;
            if (raw is String) {
              jsonStr = raw;
            } else if (raw is List<int>) {
              jsonStr = utf8.decode(raw);
            } else {
              return;
            }
            final msg = jsonDecode(jsonStr) as Map<String, dynamic>;

            if (msg['setupComplete'] != null && !alreadySetup) {
              alreadySetup = true;
              sendTurn();
            }

            final sc = msg['serverContent'] as Map<String, dynamic>?;
            if (sc != null) {
              final modelTurn = sc['modelTurn'] as Map<String, dynamic>?;
              final mParts = (modelTurn?['parts'] as List?) ?? [];
              for (final p in mParts) {
                if (p is! Map) continue;
                if (p['text'] != null) {
                  textBuf.write(p['text'].toString());
                }
                final inline = p['inlineData'] as Map?;
                if (inline != null && inline['data'] != null) {
                  final decoded = base64Decode(inline['data'].toString());
                  if (onPcmChunk != null && decoded.isNotEmpty) {
                    streamedAny = true;
                    onPcmChunk(decoded);
                  } else {
                    pcmChunks.addAll(decoded);
                  }
                }
              }

              final inTr = sc['inputTranscription'] as Map?;
              if (inTr != null && inTr['text'] != null) {
                inTextBuf.write(inTr['text'].toString());
              }

              final outTr = sc['outputTranscription'] as Map?;
              if (outTr != null && outTr['text'] != null) {
                textBuf.write(outTr['text'].toString());
              }

              if (sc['turnComplete'] == true) {
                finish();
              }
            }
          } catch (_) {}
        },
        onError: (_) => finish(),
        onDone: () => finish(),
      );

      if (alreadySetup) {
        sendTurn();
      } else {
        activeChannel.sink.add(jsonEncode({
          'setup': {
            'model': 'models/gemini-3.8-live',
            'generationConfig': {
              'responseModalities': ['AUDIO'],
              'speechConfig': {
                'voiceConfig': {
                  'prebuiltVoiceConfig': {'voiceName': voiceName},
                },
              },
            },
            'inputAudioTranscription': {},
            'outputAudioTranscription': {},
            'systemInstruction': {
              'parts': [
                {'text': systemContext}
              ],
            },
          },
        }));
      }

      return await completer.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () {
          finish();
          return completer.isCompleted ? completer.future : Future.value(null);
        },
      );
    } catch (_) {
      return null;
    } finally {
      await sub?.cancel();
      await channel?.sink.close();
    }
  }

  static Uint8List _wrapPcmAsWav(Uint8List pcmBytes, {int sampleRate = 24000}) {
    const channels = 1;
    const bitsPerSample = 16;
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final dataLen = pcmBytes.length;
    final header = ByteData(44);
    header.setUint32(0, 0x52494646, Endian.big); // RIFF
    header.setUint32(4, 36 + dataLen, Endian.little);
    header.setUint32(8, 0x57415645, Endian.big); // WAVE
    header.setUint32(12, 0x666D7420, Endian.big); // fmt
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, channels * (bitsPerSample ~/ 8), Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    header.setUint32(36, 0x64617461, Endian.big); // data
    header.setUint32(40, dataLen, Endian.little);

    final wav = Uint8List(44 + dataLen);
    wav.setAll(0, header.buffer.asUint8List());
    wav.setAll(44, pcmBytes);
    return wav;
  }
}
