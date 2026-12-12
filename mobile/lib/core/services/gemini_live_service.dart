import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/app_models.dart';

typedef LiveToolCallHandler = Future<Map<String, dynamic>> Function(
  String name,
  Map<String, dynamic> args,
);

class GeminiLiveTurnResult {
  final String text;
  final Uint8List? wavAudio;
  final String? userTranscript;
  final bool streamedPlaybackUsed;
  final List<String> toolSummaries;
  const GeminiLiveTurnResult({
    required this.text,
    this.wavAudio,
    this.userTranscript,
    this.streamedPlaybackUsed = false,
    this.toolSummaries = const [],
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

  static final List<Map<String, dynamic>> _toolDeclarations = [
    {
      'name': 'create_reminder',
      'description':
          'Save a reminder or calendar event/meeting/deadline when the user mentions a task, appointment, alarm, or date/time.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'title': {'type': 'STRING', 'description': 'Short reminder or event title'},
          'dueIso': {
            'type': 'STRING',
            'description': 'Local ISO-8601 datetime YYYY-MM-DDTHH:MM:00 calculated from current local time',
          },
          'category': {
            'type': 'STRING',
            'enum': ['work', 'family', 'health', 'education', 'finance', 'personal', 'other'],
          },
          'recurrence': {
            'type': 'STRING',
            'enum': ['none', 'daily', 'weekly', 'monthly', 'yearly'],
          },
          'notes': {'type': 'STRING'},
        },
        'required': ['title', 'dueIso'],
      },
    },
    {
      'name': 'manage_reminder',
      'description': 'Complete, delete, or postpone an existing reminder or calendar event.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'action': {
            'type': 'STRING',
            'enum': ['complete', 'delete', 'postpone'],
          },
          'titleQuery': {'type': 'STRING', 'description': 'Keywords matching the reminder title'},
          'postponeMinutes': {'type': 'INTEGER', 'description': 'Minutes to postpone (for postpone action)'},
        },
        'required': ['action', 'titleQuery'],
      },
    },
    {
      'name': 'add_finance_record',
      'description':
          'Save income, expense, borrowed money, lent money, debt, or repayment mentioned by the user.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'type': {
            'type': 'STRING',
            'enum': ['income', 'expense', 'borrowed', 'lent', 'debt', 'repayment'],
          },
          'amount': {'type': 'NUMBER', 'description': 'Amount in UZS (e.g. 200 ming = 200000)'},
          'title': {'type': 'STRING', 'description': 'Short description'},
          'person': {'type': 'STRING', 'description': 'Person name if debt/lent/borrowed'},
        },
        'required': ['type', 'amount', 'title'],
      },
    },
    {
      'name': 'delete_finance_record',
      'description': 'Delete a finance record matching title or person name.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'query': {'type': 'STRING'},
        },
        'required': ['query'],
      },
    },
    {
      'name': 'save_memory',
      'description':
          'Save personal long-term memory (facts, work info, family birthdays, preferences, regular schedules).',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'content': {'type': 'STRING', 'description': 'Clear summary of what to remember'},
          'category': {
            'type': 'STRING',
            'enum': ['personal', 'work', 'family', 'dates', 'preferences', 'other'],
          },
        },
        'required': ['content'],
      },
    },
    {
      'name': 'delete_memory',
      'description': 'Delete a saved personal memory matching keywords.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'query': {'type': 'STRING'},
        },
        'required': ['query'],
      },
    },
  ];

  static Map<String, dynamic> _buildSetupPayload({
    required String systemContext,
    required String voiceStyle,
  }) {
    final voiceName = voiceStyle == 'male' ? 'Orus' : 'Aoede';
    return {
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
        'tools': [
          {'functionDeclarations': _toolDeclarations},
        ],
      },
    };
  }

  /// Pre-connects and completes `setup` while the user is still speaking.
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
        channel.sink.add(jsonEncode(_buildSetupPayload(
          systemContext: systemContext,
          voiceStyle: voiceStyle,
        )));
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
    LiveToolCallHandler? onToolCall,
  }) {
    return _runSocketTurn(
      apiKey: apiKey,
      parts: [
        {'text': userText},
      ],
      systemContext: systemContext,
      voiceStyle: voiceStyle,
      onPcmChunk: onPcmChunk,
      onToolCall: onToolCall,
    );
  }

  static Future<GeminiLiveTurnResult?> runLiveAudioTurn({
    required String apiKey,
    required Uint8List pcm16kBytes,
    required String systemContext,
    required AppLang lang,
    required String voiceStyle,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
    LiveToolCallHandler? onToolCall,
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
      onToolCall: onToolCall,
    );
  }

  static Future<GeminiLiveTurnResult?> _runSocketTurn({
    required String apiKey,
    required List<Map<String, dynamic>> parts,
    required String systemContext,
    required String voiceStyle,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
    LiveToolCallHandler? onToolCall,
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
      final pcmChunks = <int>[];
      final textBuf = StringBuffer();
      final inTextBuf = StringBuffer();
      final toolSummaries = <String>[];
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
        if (txt.isEmpty && wav == null && !streamedAny && toolSummaries.isEmpty) {
          completer.complete(null);
        } else {
          completer.complete(GeminiLiveTurnResult(
            text: txt,
            wavAudio: wav,
            userTranscript: inTxt.isEmpty ? null : inTxt,
            streamedPlaybackUsed: streamedAny,
            toolSummaries: List.unmodifiable(toolSummaries),
          ));
        }
      }

      sub = stream.listen(
        (raw) async {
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

            final toolCall = msg['toolCall'] as Map<String, dynamic>?;
            if (toolCall != null) {
              final calls = (toolCall['functionCalls'] as List?) ?? [];
              final responses = <Map<String, dynamic>>[];
              for (final fc in calls) {
                if (fc is! Map) continue;
                final id = fc['id']?.toString() ?? '';
                final name = fc['name']?.toString() ?? '';
                final args = (fc['args'] is Map)
                    ? Map<String, dynamic>.from(fc['args'] as Map)
                    : <String, dynamic>{};
                Map<String, dynamic> res = {'ok': true};
                if (onToolCall != null) {
                  res = await onToolCall(name, args);
                  final summary = res['summary']?.toString() ?? '';
                  if (summary.isNotEmpty) toolSummaries.add(summary);
                }
                responses.add({'id': id, 'name': name, 'response': res});
              }
              if (responses.isNotEmpty) {
                activeChannel.sink.add(jsonEncode({
                  'toolResponse': {'functionResponses': responses},
                }));
              }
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
        activeChannel.sink.add(jsonEncode(_buildSetupPayload(
          systemContext: systemContext,
          voiceStyle: voiceStyle,
        )));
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
