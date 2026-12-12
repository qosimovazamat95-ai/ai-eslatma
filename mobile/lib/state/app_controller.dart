import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../core/localization/app_strings.dart';
import '../core/models/app_models.dart';
import '../core/nlp/local_assistant_engine.dart';
import '../core/services/calendar_service.dart';
import '../core/services/firebase_service.dart';
import '../core/services/gemini_live_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/siri_bridge_service.dart';
import '../core/services/voice_service.dart';

class AppState {
  final bool initialized;
  final bool cloudConnected;
  final bool isListening;
  final bool isSpeaking;
  final bool isThinking;
  final String partialTranscript;
  final UserSettingsModel settings;
  final List<ReminderModel> reminders;
  final List<FinanceModel> financeRecords;
  final List<MemoryModel> memories;
  final List<ChatSessionModel> sessions;
  final String activeSessionId;
  final MemoryModel? pendingSensitiveConsent;
  final ReminderModel? dueAlertReminder;

  const AppState({
    this.initialized = false,
    this.cloudConnected = false,
    this.isListening = false,
    this.isSpeaking = false,
    this.isThinking = false,
    this.partialTranscript = '',
    this.settings = const UserSettingsModel(),
    this.reminders = const [],
    this.financeRecords = const [],
    this.memories = const [],
    this.sessions = const [],
    this.activeSessionId = 'default',
    this.pendingSensitiveConsent,
    this.dueAlertReminder,
  });

  ChatSessionModel get activeSession {
    return sessions.firstWhere(
      (s) => s.id == activeSessionId,
      orElse: () => ChatSessionModel(
        id: activeSessionId,
        title: 'AI Eslatma',
        updatedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
        messages: const [],
      ),
    );
  }

  AppState copyWith({
    bool? initialized,
    bool? cloudConnected,
    bool? isListening,
    bool? isSpeaking,
    bool? isThinking,
    String? partialTranscript,
    UserSettingsModel? settings,
    List<ReminderModel>? reminders,
    List<FinanceModel>? financeRecords,
    List<MemoryModel>? memories,
    List<ChatSessionModel>? sessions,
    String? activeSessionId,
    MemoryModel? pendingSensitiveConsent,
    bool clearPendingConsent = false,
    ReminderModel? dueAlertReminder,
    bool clearDueAlert = false,
  }) {
    return AppState(
      initialized: initialized ?? this.initialized,
      cloudConnected: cloudConnected ?? this.cloudConnected,
      isListening: isListening ?? this.isListening,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      isThinking: isThinking ?? this.isThinking,
      partialTranscript: partialTranscript ?? this.partialTranscript,
      settings: settings ?? this.settings,
      reminders: reminders ?? this.reminders,
      financeRecords: financeRecords ?? this.financeRecords,
      memories: memories ?? this.memories,
      sessions: sessions ?? this.sessions,
      activeSessionId: activeSessionId ?? this.activeSessionId,
      pendingSensitiveConsent: clearPendingConsent ? null : (pendingSensitiveConsent ?? this.pendingSensitiveConsent),
      dueAlertReminder: clearDueAlert ? null : (dueAlertReminder ?? this.dueAlertReminder),
    );
  }
}

class AppController extends StateNotifier<AppState> {
  static const _storageKey = 'ai_eslatma_local_store_v1';
  static const _uuid = Uuid();

  final FirebaseService firebase;
  final NotificationService notifications;
  final VoiceService voice;
  final CalendarSyncService calendar;
  final SiriBridgeService siri;
  Timer? _alarmTimer;

  AppController({
    required this.firebase,
    required this.notifications,
    required this.voice,
    required this.calendar,
    required this.siri,
  }) : super(const AppState());

  @override
  void dispose() {
    _alarmTimer?.cancel();
    super.dispose();
  }

  Future<void> bootstrap() async {
    await _loadLocal();
    await notifications.initialize();
    await voice.initialize();
    final cloudOk = await firebase.initialize();

    siri.listenForSiriCommands((cmd) {
      sendUserMessage(cmd, speakResponse: true);
    });

    if (state.sessions.isEmpty) {
      final welcome = ChatMessageModel(
        id: _uuid.v4(),
        role: 'assistant',
        text: AppStrings(state.settings.primaryLang).welcomeMsg,
        lang: state.settings.primaryLang,
        createdAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      final defaultSess = ChatSessionModel(
        id: 'default',
        title: 'AI Eslatma',
        updatedAtMs: welcome.createdAtMs,
        messages: [welcome],
      );
      state = state.copyWith(sessions: [defaultSess], activeSessionId: 'default');
    }

    if (cloudOk) {
      try {
        final cloudReminders = await firebase.fetchReminders();
        if (cloudReminders.isNotEmpty) {
          state = state.copyWith(reminders: cloudReminders);
        }
      } catch (_) {}
    }

    state = state.copyWith(initialized: true, cloudConnected: cloudOk);
    await notifications.scheduleDailyBriefing(
      hour: state.settings.briefingHour,
      minute: state.settings.briefingMinute,
      lang: state.settings.primaryLang,
    );
    await _saveLocal();
    _alarmTimer?.cancel();
    _alarmTimer = Timer.periodic(const Duration(seconds: 1), (_) => _checkDueReminders());
  }

  void _checkDueReminders() {
    if (!state.initialized) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    ReminderModel? triggered;
    final updatedList = state.reminders.map((r) {
      if (triggered == null && r.status == ReminderStatus.active && r.dueAtUtcMs <= nowMs) {
        final next = r.copyWith(status: ReminderStatus.notified);
        triggered = next;
        return next;
      }
      return r;
    }).toList();

    if (triggered != null) {
      state = state.copyWith(reminders: updatedList, dueAlertReminder: triggered);
      _saveLocal();
      voice.playAlarmChime();
      final msg = triggered!.lang == AppLang.ru
          ? 'Внимание! Время напоминания: ${triggered!.title}'
          : triggered!.lang == AppLang.en
              ? 'Attention! Reminder time: ${triggered!.title}'
              : 'Diqqat! Eslatma vaqti bo‘ldi: ${triggered!.title}';
      Future.delayed(const Duration(milliseconds: 1200), () {
        speakText(msg, triggered!.lang);
      });
    }
  }

  Future<void> dismissDueAlert() async {
    final cur = state.dueAlertReminder;
    await voice.stopSpeaking();
    state = state.copyWith(clearDueAlert: true);
    if (cur != null) {
      await completeReminder(cur.id);
    }
  }

  Future<void> snoozeDueAlert(Duration delta) async {
    final cur = state.dueAlertReminder;
    await voice.stopSpeaking();
    state = state.copyWith(clearDueAlert: true);
    if (cur != null) {
      await postponeReminder(cur.id, delta);
    }
  }

  Future<void> _loadLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final settings = map['settings'] != null
          ? UserSettingsModel.fromJson(Map<String, dynamic>.from(map['settings'] as Map))
          : const UserSettingsModel();
      final reminders = ((map['reminders'] as List?) ?? [])
          .map((e) => ReminderModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final finance = ((map['finance'] as List?) ?? [])
          .map((e) => FinanceModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final memories = ((map['memories'] as List?) ?? [])
          .map((e) => MemoryModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final sessions = ((map['sessions'] as List?) ?? [])
          .map((e) => ChatSessionModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();

      state = state.copyWith(
        settings: settings,
        reminders: reminders,
        financeRecords: finance,
        memories: memories,
        sessions: sessions,
        activeSessionId: (map['activeSessionId'] ?? 'default').toString(),
      );
    } catch (_) {}
  }

  Future<void> _saveLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode({
          'settings': state.settings.toJson(),
          'reminders': state.reminders.map((e) => e.toJson()).toList(),
          'finance': state.financeRecords.map((e) => e.toJson()).toList(),
          'memories': state.memories.map((e) => e.toJson()).toList(),
          'sessions': state.sessions.map((e) => e.toJson()).toList(),
          'activeSessionId': state.activeSessionId,
        }),
      );
    } catch (_) {}
  }

  // ===================== VOICE CONTROLS =====================
  Future<void> toggleListening() async {
    if (state.isListening) {
      if (voice.isUsingWebRecorder) {
        state = state.copyWith(isListening: false, isThinking: true, partialTranscript: '');
        final clip = await voice.stopWebRecording();
        final apiKey = state.settings.geminiApiKey.trim();
        if (clip == null || apiKey.isEmpty) {
          state = state.copyWith(isThinking: false);
          return;
        }
        final lang = state.settings.primaryLang;
        final canStreamAudio = kIsWeb && !state.settings.muted;
        if (canStreamAudio) {
          voice.startWebAudioStream();
        }
        bool firstChunkMarkedSpeaking = false;
        final liveResult = await _callGeminiLiveAudioTurn(
          apiKey: apiKey,
          pcm16kBytes: clip.bytes,
          lang: lang,
          onPcmChunk: canStreamAudio
              ? (pcm) {
                  if (!firstChunkMarkedSpeaking) {
                    firstChunkMarkedSpeaking = true;
                    state = state.copyWith(isThinking: false, isSpeaking: true);
                  }
                  voice.enqueueWebAudioPcmChunk(pcm, state.settings.voiceSpeed);
                }
              : null,
        );
        state = state.copyWith(isThinking: false);
        if (liveResult != null) {
          final spokenUser = (liveResult.userTranscript ?? '').trim();
          final msgLang = spokenUser.isNotEmpty
              ? LocalAssistantEngine.detectLanguage(spokenUser, fallback: lang)
              : lang;
          final now = DateTime.now().toUtc().millisecondsSinceEpoch;
          _appendMessage(ChatMessageModel(
            id: _uuid.v4(),
            role: 'user',
            text: spokenUser.isNotEmpty ? spokenUser : (lang == AppLang.ru ? '🎙️ Голосовое сообщение' : lang == AppLang.en ? '🎙️ Voice message' : '🎙️ Ovozli xabar'),
            lang: msgLang,
            createdAtMs: now,
          ));
          if (spokenUser.isNotEmpty) {
            await _handleLocally(spokenUser, msgLang, conversationalFallback: false);
          }
          final replyText = liveResult.text.trim();
          if (replyText.isNotEmpty) {
            _appendMessage(ChatMessageModel(
              id: _uuid.v4(),
              role: 'assistant',
              text: replyText,
              lang: msgLang,
              createdAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
            ));
          } else if (liveResult.toolSummaries.isNotEmpty) {
            final confirmText = liveResult.toolSummaries.join('. ');
            final confirmRes = await _callGeminiLiveTurn(
              apiKey: apiKey,
              userText:
                  'Quyidagi amal bajarildi: $confirmText. Foydalanuvchiga 1 ta qisqa chiroyli gap bilan ovozda tasdiqla.',
              lang: msgLang,
              onPcmChunk: canStreamAudio
                  ? (pcm) => voice.enqueueWebAudioPcmChunk(pcm, state.settings.voiceSpeed)
                  : null,
            );
            final finalConfirm = (confirmRes?.text ?? '').trim().isNotEmpty
                ? confirmRes!.text.trim()
                : confirmText;
            _appendMessage(ChatMessageModel(
              id: _uuid.v4(),
              role: 'assistant',
              text: finalConfirm,
              lang: msgLang,
              createdAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
            ));
            await _saveLocal();
            if (confirmRes != null && confirmRes.streamedPlaybackUsed) {
              voice.finishWebAudioStream(
                textForRepeat: finalConfirm,
                lang: msgLang,
                onComplete: () => state = state.copyWith(isSpeaking: false),
              );
              return;
            } else if (confirmRes?.wavAudio != null) {
              await voice.playWavBytes(
                wavBytes: confirmRes!.wavAudio!,
                textForRepeat: finalConfirm,
                lang: msgLang,
                settings: state.settings,
                onStart: () => state = state.copyWith(isSpeaking: true),
                onComplete: () => state = state.copyWith(isSpeaking: false),
              );
              return;
            }
          }
          await _saveLocal();
          if (liveResult.streamedPlaybackUsed) {
            voice.finishWebAudioStream(
              textForRepeat: replyText,
              lang: msgLang,
              onComplete: () {
                state = state.copyWith(isSpeaking: false);
                if (state.settings.continuousListening && !state.isListening) {
                  toggleListening();
                }
              },
            );
          } else if (liveResult.wavAudio != null && liveResult.wavAudio!.isNotEmpty) {
            await voice.playWavBytes(
              wavBytes: liveResult.wavAudio!,
              textForRepeat: replyText,
              lang: msgLang,
              settings: state.settings,
              onStart: () => state = state.copyWith(isSpeaking: true),
              onComplete: () {
                state = state.copyWith(isSpeaking: false);
                if (state.settings.continuousListening && !state.isListening) {
                  toggleListening();
                }
              },
            );
          } else if (replyText.isNotEmpty) {
            await speakText(replyText, msgLang);
          }
        } else if (canStreamAudio) {
          voice.finishWebAudioStream(textForRepeat: '', lang: lang, onComplete: () {
            state = state.copyWith(isSpeaking: false);
          });
        }
        return;
      }
      await voice.stopListening();
      state = state.copyWith(isListening: false, partialTranscript: '');
      return;
    }

    if (state.isSpeaking) {
      await interruptSpeech();
    }

    state = state.copyWith(isListening: true, partialTranscript: '');
    if (kIsWeb && state.settings.geminiApiKey.trim().isNotEmpty) {
      GeminiLiveService.warmSession(
        apiKey: state.settings.geminiApiKey.trim(),
        systemContext: _buildLiveSystemPrompt(state.settings.primaryLang),
        voiceStyle: state.settings.voiceStyle,
      );
    }
    final ok = await voice.startListening(
      lang: state.settings.primaryLang,
      onPartialResult: (partial) {
        state = state.copyWith(partialTranscript: partial);
      },
      onFinalResult: (finalText) {
        state = state.copyWith(isListening: false, partialTranscript: '');
        if (finalText.trim().isNotEmpty) {
          sendUserMessage(finalText.trim(), speakResponse: true);
        }
      },
      onStopped: () {
        state = state.copyWith(isListening: false);
      },
    );
    if (!ok) {
      state = state.copyWith(isListening: false);
    }
  }

  Future<void> interruptSpeech() async {
    await voice.stopSpeaking();
    state = state.copyWith(isSpeaking: false);
  }

  Future<void> repeatLastResponse() async {
    await voice.repeatLast(
      settings: state.settings,
      onStart: () => state = state.copyWith(isSpeaking: true),
      onComplete: () => state = state.copyWith(isSpeaking: false),
    );
  }

  Future<void> speakText(String text, AppLang lang) async {
    await voice.speak(
      text: text,
      lang: lang,
      settings: state.settings,
      onStart: () => state = state.copyWith(isSpeaking: true),
      onComplete: () {
        state = state.copyWith(isSpeaking: false);
        if (state.settings.continuousListening && !state.isListening) {
          toggleListening();
        }
      },
    );
  }

  // ===================== CONVERSATION & AI =====================
  Future<void> sendUserMessage(String rawText, {bool speakResponse = true}) async {
    final text = rawText.trim();
    if (text.isEmpty) return;
    voice.unlockWebAudio();

    final msgLang = LocalAssistantEngine.detectLanguage(text, fallback: state.settings.primaryLang);
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final userMsg = ChatMessageModel(
      id: _uuid.v4(),
      role: 'user',
      text: text,
      lang: msgLang,
      createdAtMs: now,
    );
    _appendMessage(userMsg);

    state = state.copyWith(isThinking: true);

    String replyText = '';
    AppLang replyLang = msgLang;
    Uint8List? preSynthesizedWav;

    // Try Cloud Gemini Backend first if configured
    if (state.cloudConnected) {
      final cloudRes = await firebase.chatWithAssistant(
        text: text,
        timezone: state.settings.timezone,
        sessionId: state.activeSessionId,
      );
      if (cloudRes != null && cloudRes.reply.isNotEmpty) {
        replyText = cloudRes.reply;
        replyLang = cloudRes.lang;
        try {
          final cloudReminders = await firebase.fetchReminders();
          state = state.copyWith(reminders: cloudReminders);
          for (final r in cloudReminders) {
            await notifications.scheduleReminderBackup(r);
          }
        } catch (_) {}
      }
    }

    // Try Gemini 3.8 Live (models/gemini-3.8-live) when API Key is entered
    if (replyText.isEmpty && state.settings.geminiApiKey.trim().isNotEmpty) {
      // Execute deterministic local reminder/finance/memory action silently so DB stays accurate
      final localActionRes = await _handleLocally(text, msgLang, conversationalFallback: false);
      final canStreamAudio = speakResponse && kIsWeb && !state.settings.muted;
      if (canStreamAudio) {
        voice.startWebAudioStream();
      }
      bool streamedSpeakingStarted = false;
      final liveRes = await _callGeminiLiveTurn(
        apiKey: state.settings.geminiApiKey.trim(),
        userText: localActionRes.isNotEmpty
            ? '$text\n[System note: action already saved in database: $localActionRes. Confirm this naturally to the user.]'
            : text,
        lang: msgLang,
        onPcmChunk: canStreamAudio
            ? (pcm) {
                if (!streamedSpeakingStarted) {
                  streamedSpeakingStarted = true;
                  state = state.copyWith(isThinking: false, isSpeaking: true);
                }
                voice.enqueueWebAudioPcmChunk(pcm, state.settings.voiceSpeed);
              }
            : null,
      );
      if (liveRes != null && (liveRes.text.isNotEmpty || liveRes.streamedPlaybackUsed)) {
        replyText = liveRes.text;
        preSynthesizedWav = liveRes.wavAudio;
        if (liveRes.streamedPlaybackUsed) {
          voice.finishWebAudioStream(
            textForRepeat: replyText,
            lang: msgLang,
            onComplete: () {
              state = state.copyWith(isSpeaking: false);
              if (state.settings.continuousListening && !state.isListening) {
                toggleListening();
              }
            },
          );
          speakResponse = false;
        }
      } else {
        if (canStreamAudio) {
          voice.finishWebAudioStream(textForRepeat: '', lang: msgLang, onComplete: () {});
        }
        if (localActionRes.isNotEmpty) {
          replyText = localActionRes;
        } else {
          final geminiReply = await _callDirectGeminiChat(
            apiKey: state.settings.geminiApiKey.trim(),
            userText: text,
            lang: msgLang,
          );
          if (geminiReply != null && geminiReply.isNotEmpty) {
            replyText = geminiReply;
          }
        }
      }
    }

    // Deterministic Local Engine (Offline / No-Firebase fallback)
    if (replyText.isEmpty) {
      final localRes = await _handleLocally(text, msgLang);
      replyText = localRes;
    }

    final botMsg = ChatMessageModel(
      id: _uuid.v4(),
      role: 'assistant',
      text: replyText,
      lang: replyLang,
      createdAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    _appendMessage(botMsg);
    state = state.copyWith(isThinking: false);
    await _saveLocal();

    if (speakResponse) {
      if (preSynthesizedWav != null) {
        await voice.playWavBytes(
          wavBytes: preSynthesizedWav,
          textForRepeat: replyText,
          lang: replyLang,
          settings: state.settings,
          onStart: () => state = state.copyWith(isSpeaking: true),
          onComplete: () {
            state = state.copyWith(isSpeaking: false);
            if (state.settings.continuousListening && !state.isListening) {
              toggleListening();
            }
          },
        );
      } else {
        await speakText(replyText, replyLang);
      }
    }
  }

  void _appendMessage(ChatMessageModel msg) {
    final sessions = [...state.sessions];
    final idx = sessions.indexWhere((s) => s.id == state.activeSessionId);
    if (idx == -1) {
      sessions.insert(
        0,
        ChatSessionModel(
          id: state.activeSessionId,
          title: msg.text.length > 40 ? '${msg.text.substring(0, 40)}...' : msg.text,
          updatedAtMs: msg.createdAtMs,
          messages: [msg],
        ),
      );
    } else {
      final cur = sessions[idx];
      final newTitle = cur.messages.length <= 1 && msg.role == 'user'
          ? (msg.text.length > 40 ? '${msg.text.substring(0, 40)}...' : msg.text)
          : cur.title;
      sessions[idx] = cur.copyWith(
        title: newTitle,
        updatedAtMs: msg.createdAtMs,
        messages: [...cur.messages, msg],
      );
    }
    state = state.copyWith(sessions: sessions);
  }

  String _buildLiveSystemPrompt(AppLang lang) {
    final summary = LocalAssistantEngine.computeSummary(state.financeRecords);
    final activeRems = state.reminders
        .where((r) => r.status != ReminderStatus.completed)
        .take(8)
        .map((r) => '${r.title} (${DateFormat('dd.MM HH:mm').format(DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal())})')
        .join('; ');
    final mems = state.memories.take(6).map((m) => m.content).join('; ');
    final nowLocal = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    return 'You are AI Eslatma, an intelligent, eloquent personal AI assistant. '
        'Current local time: $nowLocal (${state.settings.timezone}). '
        'Speak and reason in Uzbek like a seasoned journalist and charismatic orator (notiq va jurnalist): clear, confident, rich literary Uzbek, expressive, yet warm. '
        'Be brisk and concise: reply in 1-2 crisp sentences unless detailed explanation is asked. '
        'Whenever the user asks to save, complete, postpone, or delete a reminder, calendar event, finance transaction (income/expense/debt/lent/borrowed), or personal memory, ALWAYS call the matching tool (create_reminder, manage_reminder, add_finance_record, delete_finance_record, save_memory, delete_memory). '
        'Always reply in ${lang == AppLang.ru ? 'Russian' : lang == AppLang.en ? 'English' : 'Uzbek'}. '
        'Never invent saved items. Actual stored reminders: [${activeRems.isEmpty ? 'none' : activeRems}]. '
        'Balance: ${LocalAssistantEngine.formatMoney(summary.availableBalance)}. '
        'Saved memories: [${mems.isEmpty ? 'none' : mems}].';
  }

  Future<Map<String, dynamic>> _executeAssistantTool(
    String name,
    Map<String, dynamic> args,
    AppLang lang,
  ) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    try {
      switch (name) {
        case 'create_reminder':
          final title = (args['title']?.toString() ?? '').trim();
          final dueIso = (args['dueIso']?.toString() ?? '').trim();
          if (title.isEmpty) return {'ok': false, 'error': 'empty title'};
          final parsedLocal = DateTime.tryParse(dueIso) ?? DateTime.now().add(const Duration(minutes: 15));
          final dueUtcMs = parsedLocal.toUtc().millisecondsSinceEpoch;
          final catStr = (args['category']?.toString() ?? 'personal').toLowerCase();
          final repStr = (args['recurrence']?.toString() ?? 'none').toLowerCase();
          final cat = ReminderCategory.values.firstWhere(
            (e) => e.name == catStr,
            orElse: () => ReminderCategory.personal,
          );
          final rep = RepeatRule.values.firstWhere(
            (e) => e.name == repStr,
            orElse: () => RepeatRule.none,
          );
          final rem = ReminderModel(
            id: _uuid.v4(),
            title: title,
            notes: args['notes']?.toString() ?? '',
            dueAtUtcMs: dueUtcMs,
            timezone: state.settings.timezone,
            repeat: rep,
            category: cat,
            lang: lang,
            createdAtMs: nowMs,
            updatedAtMs: nowMs,
          );
          await addReminder(rem);
          final formatted = DateFormat('dd.MM HH:mm').format(parsedLocal);
          return {'ok': true, 'summary': '$formatted ga "$title" eslatmasi saqlandi'};

        case 'manage_reminder':
          final action = (args['action']?.toString() ?? '').toLowerCase();
          final query = (args['titleQuery']?.toString() ?? '').toLowerCase().trim();
          final match = state.reminders.where((r) => r.title.toLowerCase().contains(query)).firstOrNull ??
              state.reminders.where((r) => r.status != ReminderStatus.completed).firstOrNull;
          if (match == null) return {'ok': false, 'summary': 'Mos eslatma topilmadi'};
          if (action == 'delete') {
            await deleteReminder(match.id);
            return {'ok': true, 'summary': '"${match.title}" eslatmasi o‘chirildi'};
          } else if (action == 'postpone') {
            final mins = (args['postponeMinutes'] as num?)?.toInt() ?? 15;
            await postponeReminder(match.id, Duration(minutes: mins));
            return {'ok': true, 'summary': '"${match.title}" $mins daqiqaga kechiktirildi'};
          } else {
            await completeReminder(match.id);
            return {'ok': true, 'summary': '"${match.title}" bajarildi deb belgilandi'};
          }

        case 'add_finance_record':
          final typeStr = (args['type']?.toString() ?? 'expense').toLowerCase();
          final amount = (args['amount'] as num?)?.toDouble() ?? 0;
          final title = (args['title']?.toString() ?? 'Moliya').trim();
          final person = args['person']?.toString();
          if (amount <= 0) return {'ok': false, 'error': 'invalid amount'};
          final fType = switch (typeStr) {
            'income' => FinanceType.income,
            'lent' => FinanceType.lent,
            'borrowed' => FinanceType.borrowed,
            'debt' => FinanceType.payable,
            'repayment' => FinanceType.repayment,
            _ => FinanceType.expense,
          };
          final rec = FinanceModel(
            id: _uuid.v4(),
            type: fType,
            amount: amount,
            counterparty: person,
            description: title,
            occurredAtMs: nowMs,
          );
          await addFinanceRecord(rec);
          return {'ok': true, 'summary': '${LocalAssistantEngine.formatMoney(amount)} ($title) moliya bo‘limiga saqlandi'};

        case 'delete_finance_record':
          final query = (args['query']?.toString() ?? '').toLowerCase().trim();
          final match = state.financeRecords
              .where((f) =>
                  f.description.toLowerCase().contains(query) ||
                  (f.counterparty ?? '').toLowerCase().contains(query))
              .firstOrNull;
          if (match == null) return {'ok': false, 'summary': 'Moliya yozuvi topilmadi'};
          await deleteFinanceRecord(match.id);
          return {'ok': true, 'summary': '"${match.description}" moliya yozuvi o‘chirildi'};

        case 'save_memory':
          final content = (args['content']?.toString() ?? '').trim();
          if (content.isEmpty) return {'ok': false, 'error': 'empty memory'};
          final catStr = (args['category']?.toString() ?? 'preferences').toLowerCase();
          final mCat = MemoryCategory.values.firstWhere(
            (e) => e.name == catStr,
            orElse: () => MemoryCategory.preferences,
          );
          final mem = MemoryModel(
            id: _uuid.v4(),
            category: mCat,
            content: content,
            createdAtMs: nowMs,
            updatedAtMs: nowMs,
          );
          await addMemory(mem);
          return {'ok': true, 'summary': '"$content" xotiraga saqlandi'};

        case 'delete_memory':
          final query = (args['query']?.toString() ?? '').toLowerCase().trim();
          final match = state.memories.where((m) => m.content.toLowerCase().contains(query)).firstOrNull;
          if (match == null) return {'ok': false, 'summary': 'Xotira yozuvi topilmadi'};
          await deleteMemory(match.id);
          return {'ok': true, 'summary': 'Xotira yozuvi o‘chirildi'};
      }
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
    return {'ok': false, 'error': 'unknown tool'};
  }

  Future<GeminiLiveTurnResult?> _callGeminiLiveAudioTurn({
    required String apiKey,
    required Uint8List pcm16kBytes,
    required AppLang lang,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
  }) async {
    return GeminiLiveService.runLiveAudioTurn(
      apiKey: apiKey,
      pcm16kBytes: pcm16kBytes,
      systemContext: _buildLiveSystemPrompt(lang),
      lang: lang,
      voiceStyle: state.settings.voiceStyle,
      onPcmChunk: onPcmChunk,
      onToolCall: (name, args) => _executeAssistantTool(name, args, lang),
    );
  }

  Future<GeminiLiveTurnResult?> _callGeminiLiveTurn({
    required String apiKey,
    required String userText,
    required AppLang lang,
    void Function(Uint8List pcm24kChunk)? onPcmChunk,
  }) async {
    return GeminiLiveService.runLiveTurn(
      apiKey: apiKey,
      userText: userText,
      systemContext: _buildLiveSystemPrompt(lang),
      lang: lang,
      voiceStyle: state.settings.voiceStyle,
      onPcmChunk: onPcmChunk,
      onToolCall: (name, args) => _executeAssistantTool(name, args, lang),
    );
  }

  Future<String?> _callDirectGeminiChat({
    required String apiKey,
    required String userText,
    required AppLang lang,
  }) async {
    try {
      final summary = LocalAssistantEngine.computeSummary(state.financeRecords);
      final activeRems = state.reminders
          .where((r) => r.status != ReminderStatus.completed)
          .take(8)
          .map((r) => '${r.title} (${DateFormat('dd.MM HH:mm').format(DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal())})')
          .join('; ');
      final mems = state.memories.take(6).map((m) => m.content).join('; ');

      final sysPrompt = 'You are AI Eslatma, an intelligent, eloquent personal AI assistant. '
          'In Uzbek, speak and reason like a refined journalist and skilled orator (notiq va jurnalist): clear, confident, expressive, structured, yet warm and concise for voice. '
          'Reply in ${lang == AppLang.ru ? 'Russian' : lang == AppLang.en ? 'English' : 'Uzbek'}. '
          'Never invent saved items. Actual stored reminders: [${activeRems.isEmpty ? 'none' : activeRems}]. '
          'Balance: ${LocalAssistantEngine.formatMoney(summary.availableBalance)}. '
          'Saved memories: [${mems.isEmpty ? 'none' : mems}].';

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent?key=$apiKey',
      );
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': {
                'parts': [
                  {'text': sysPrompt}
                ],
              },
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': userText}
                  ],
                }
              ],
              'generationConfig': {
                'thinkingConfig': {'thinkingBudget': 0},
              },
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final parts = data['candidates']?.firstOrNull?['content']?['parts'] as List?;
      return parts?.firstOrNull?['text']?.toString().trim();
    } catch (_) {
      return null;
    }
  }

  Future<String> _handleLocally(String text, AppLang lang, {bool conversationalFallback = true}) async {
    final low = text.toLowerCase();

    // 1) Past discussion query
    if (RegExp(r'(kecha nima|qanday vazifa topshirgan|gaplashgandik|previous conversation|что мы обсуждали)').hasMatch(low)) {
      final prev = state.sessions
          .expand((s) => s.messages)
          .where((m) => m.role == 'user' && m.text != text)
          .toList();
      if (prev.isEmpty) {
        if (!conversationalFallback) return '';

    return lang == AppLang.ru
            ? 'У нас пока нет прошлых сохранённых бесед.'
            : lang == AppLang.en
                ? 'We do not have earlier saved conversations yet.'
                : 'Hozircha oldingi saqlangan suhbatlar topilmadi.';
      }
      final recent = prev.reversed.take(3).map((m) => '• ${m.text}').join('\n');
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Ваши недавние запросы:\n$recent'
          : lang == AppLang.en
              ? 'Here are your recent requests:\n$recent'
              : 'So‘nggi murojaatlaringiz:\n$recent';
    }

    // 2) Financial query
    if (RegExp(r'(qancha pul|qancha qarz|kimlardan|xarajatlarim|oxirgi maosh|spent|owes me|последняя зарплата|сколько потратил)').hasMatch(low)) {
      return LocalAssistantEngine.answerFinanceQuestion(state.financeRecords, text, lang);
    }

    // 3) Financial record
    final fin = LocalAssistantEngine.parseFinance(text);
    if (fin.isFinance) {
      final rec = FinanceModel(
        id: _uuid.v4(),
        type: fin.type,
        amount: fin.amount,
        currency: fin.currency,
        counterparty: fin.counterparty,
        category: fin.category,
        description: fin.description,
        dueDateMs: fin.dueDateMs,
        occurredAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      await addFinanceRecord(rec);
      final amt = LocalAssistantEngine.formatMoney(rec.amount, rec.currency);
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Записал (${rec.type.name}): $amt.'
          : lang == AppLang.en
              ? 'Recorded (${rec.type.name}): $amt.'
              : 'Moliyaviy yozuv saqlandi: $amt (${rec.description}).';
    }

    // 4) Memory query
    if (RegExp(r'(qayerda ishlayman|onamning tug|men haqimda nima bilasan|what do you remember|что ты помнишь)').hasMatch(low)) {
      if (state.memories.isEmpty) {
        if (!conversationalFallback) return '';

    return lang == AppLang.ru
            ? 'В памяти пока ничего не сохранено.'
            : lang == AppLang.en
                ? 'Nothing is saved in personal memory yet.'
                : 'Shaxsiy xotirada hozircha ma‘lumot saqlanmagan.';
      }
      final list = state.memories.take(5).map((m) => '• ${m.content}').join('\n');
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Вот что я помню:\n$list'
          : lang == AppLang.en
              ? 'Here is what I remember:\n$list'
              : 'Xotiramda saqlangan ma‘lumotlar:\n$list';
    }

    // 5) Memory save (with sensitive consent check)
    if (RegExp(r"(eslab qol|men haqimda|onamning|otamning|ishlayman|remember that|запомни)").hasMatch(low)) {
      final isSensitive = RegExp(r'(parol|karta|pin|passport|pasport|kasallik|password|card|пароль|карта)').hasMatch(low);
      final cleanContent = text
          .replaceFirst(RegExp(r"^(men haqimda eslab qol:|eslab qol:|remember that:?|запомни:?)\s*", caseSensitive: false), '')
          .trim();
      final mem = MemoryModel(
        id: _uuid.v4(),
        category: RegExp(r'(ish|maktab|work|работ)').hasMatch(low)
            ? MemoryCategory.work
            : RegExp(r"(ona|ota|oila|tug'ilgan|family|birthday|мама)").hasMatch(low)
                ? MemoryCategory.family
                : MemoryCategory.profile,
        content: cleanContent,
        consented: !isSensitive,
        sensitive: isSensitive,
        createdAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
        updatedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
      );

      if (isSensitive) {
        state = state.copyWith(pendingSensitiveConsent: mem);
        if (!conversationalFallback) return '';

    return lang == AppLang.ru
            ? 'Это конфиденциальная информация. Подтвердите сохранение в диалоге на экране.'
            : lang == AppLang.en
                ? 'This looks sensitive. Please confirm in the prompt before I save it.'
                : 'Bu maxfiy/shaxsiy ma‘lumotga o‘xshaydi. Saqlashdan oldin ekrandagi oynada tasdiqlang.';
      }
      await addMemory(mem);
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Запомнил: «${mem.content}».'
          : lang == AppLang.en
              ? 'Saved to memory: "${mem.content}".'
              : 'Xotiraga saqladim: "${mem.content}".';
    }

    // 6) Schedule / Reminders list
    if (RegExp(r"(nima ishlar|rejam qanday|uchrashuvlarim|bo'sh kunim|vazifalar|my reminders|my schedule|мои задачи|планы)").hasMatch(low)) {
      final active = state.reminders.where((r) => r.status != ReminderStatus.completed).toList()
        ..sort((a, b) => a.dueAtUtcMs.compareTo(b.dueAtUtcMs));
      if (active.isEmpty) {
        if (!conversationalFallback) return '';

    return lang == AppLang.ru
            ? 'У вас пока нет активных задач.'
            : lang == AppLang.en
                ? 'You have no active tasks scheduled.'
                : 'Hozircha rejalashtirilgan faol vazifalaringiz yo‘q.';
      }
      final lines = active.take(6).map((r) {
        final dt = DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal();
        return '• ${r.title} (${DateFormat('dd.MM HH:mm').format(dt)})';
      }).join('\n');
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Ваши задачи (${active.length}):\n$lines'
          : lang == AppLang.en
              ? 'Your tasks (${active.length}):\n$lines'
              : 'Rejalaringiz (${active.length} ta):\n$lines';
    }

    // 7) Create reminder
    final parsed = LocalAssistantEngine.parseReminder(text);
    if (parsed.hasTime || RegExp(r"(eslat|uyg'ot|kerak|uchrashuv|majlis|topshirish|remind|напомни)").hasMatch(low)) {
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      final rem = ReminderModel(
        id: _uuid.v4(),
        title: parsed.title,
        dueAtUtcMs: parsed.dueAtUtcMs,
        timezone: state.settings.timezone,
        repeat: parsed.repeat,
        customIntervalMinutes: parsed.customIntervalMinutes,
        monthlyDay: parsed.monthlyDay,
        priority: parsed.priority,
        category: parsed.category,
        status: ReminderStatus.active,
        lang: lang,
        createdAtMs: nowMs,
        updatedAtMs: nowMs,
      );
      await addReminder(rem);
      final dt = DateTime.fromMillisecondsSinceEpoch(rem.dueAtUtcMs, isUtc: true).toLocal();
      final when = DateFormat('dd.MM.yyyy HH:mm').format(dt);
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Понял. Напомню «${rem.title}» ($when).'
          : lang == AppLang.en
              ? 'Got it. I will remind you about "${rem.title}" on $when.'
              : 'Tushundim. "$when" da "${rem.title}" ni eslataman.';
    }

    // 8) Greetings / general conversation
    if (RegExp(r'^(salom|assalomu|hello|hi|привет|здравствуйте)', caseSensitive: false).hasMatch(low)) {
      if (!conversationalFallback) return '';

    return lang == AppLang.ru
          ? 'Здравствуйте! Чем могу помочь сегодня?'
          : lang == AppLang.en
              ? 'Hello! How can I help you today?'
              : 'Va alaykum assalom! Bugun qanday vazifa yoki eslatmani rejalashtiramiz?';
    }

    if (!conversationalFallback) return '';

    return lang == AppLang.ru
        ? 'Я вас слушаю! Назовите задачу со временем, финансовую запись или вопрос о вашем расписании.'
        : lang == AppLang.en
            ? 'I am ready! Tell me a reminder with a time, an expense, or ask about your calendar.'
            : 'Tushundim! Menga eslatma vaqtini, xarajat/qarzni yoki kunlik rejangiz haqidagi savolingizni ayting.';
  }

  // ===================== CRUD ACTIONS =====================
  Future<void> addReminder(ReminderModel rem) async {
    final list = [...state.reminders, rem]..sort((a, b) => a.dueAtUtcMs.compareTo(b.dueAtUtcMs));
    state = state.copyWith(reminders: list);
    await _saveLocal();
    await notifications.scheduleReminderBackup(rem);
    await firebase.syncReminder(rem);
    await siri.donateShortcutHint(rem.title);
  }

  Future<void> updateReminder(ReminderModel updated) async {
    final list = state.reminders.map((r) => r.id == updated.id ? updated : r).toList()
      ..sort((a, b) => a.dueAtUtcMs.compareTo(b.dueAtUtcMs));
    state = state.copyWith(reminders: list);
    await _saveLocal();
    await notifications.scheduleReminderBackup(updated);
    await firebase.syncReminder(updated);
  }

  Future<void> completeReminder(String id) async {
    final idx = state.reminders.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    final updated = state.reminders[idx].copyWith(status: ReminderStatus.completed);
    await updateReminder(updated);
    await notifications.cancelReminderBackup(id);
  }

  Future<void> postponeReminder(String id, Duration delta) async {
    final idx = state.reminders.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    final newDue = DateTime.now().toUtc().add(delta).millisecondsSinceEpoch;
    final updated = state.reminders[idx].copyWith(dueAtUtcMs: newDue, status: ReminderStatus.active);
    await updateReminder(updated);
  }

  Future<void> deleteReminder(String id) async {
    final list = state.reminders.where((r) => r.id != id).toList();
    state = state.copyWith(reminders: list);
    await _saveLocal();
    await notifications.cancelReminderBackup(id);
    await firebase.deleteReminder(id);
  }

  Future<void> addFinanceRecord(FinanceModel rec) async {
    final list = [rec, ...state.financeRecords];
    state = state.copyWith(financeRecords: list);
    await _saveLocal();
    await firebase.syncFinance(rec);
  }

  Future<void> settleFinanceRecord(String id) async {
    final list = state.financeRecords.map((f) => f.id == id ? f.copyWith(settled: !f.settled) : f).toList();
    state = state.copyWith(financeRecords: list);
    await _saveLocal();
    final updated = list.firstWhere((f) => f.id == id);
    await firebase.syncFinance(updated);
  }

  Future<void> deleteFinanceRecord(String id) async {
    state = state.copyWith(financeRecords: state.financeRecords.where((f) => f.id != id).toList());
    await _saveLocal();
    await firebase.deleteFinance(id);
  }

  Future<void> addMemory(MemoryModel mem) async {
    final list = [mem, ...state.memories];
    state = state.copyWith(memories: list);
    await _saveLocal();
    await firebase.syncMemory(mem);
  }

  Future<void> confirmPendingMemory(bool allow) async {
    final pending = state.pendingSensitiveConsent;
    state = state.copyWith(clearPendingConsent: true);
    if (allow && pending != null) {
      await addMemory(pending);
    }
  }

  Future<void> updateMemory(MemoryModel mem) async {
    final list = state.memories.map((m) => m.id == mem.id ? mem : m).toList();
    state = state.copyWith(memories: list);
    await _saveLocal();
    await firebase.syncMemory(mem);
  }

  Future<void> deleteMemory(String id) async {
    state = state.copyWith(memories: state.memories.where((m) => m.id != id).toList());
    await _saveLocal();
    await firebase.deleteMemory(id);
  }

  Future<void> deleteAllMemories() async {
    for (final m in state.memories) {
      await firebase.deleteMemory(m.id);
    }
    state = state.copyWith(memories: []);
    await _saveLocal();
  }

  Future<void> startNewSession() async {
    final id = _uuid.v4();
    final welcome = ChatMessageModel(
      id: _uuid.v4(),
      role: 'assistant',
      text: AppStrings(state.settings.primaryLang).welcomeMsg,
      lang: state.settings.primaryLang,
      createdAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    final sess = ChatSessionModel(
      id: id,
      title: 'Yangi suhbat',
      updatedAtMs: welcome.createdAtMs,
      messages: [welcome],
    );
    state = state.copyWith(sessions: [sess, ...state.sessions], activeSessionId: id);
    await _saveLocal();
  }

  void switchSession(String id) {
    state = state.copyWith(activeSessionId: id);
    _saveLocal();
  }

  Future<void> deleteSession(String id) async {
    final remaining = state.sessions.where((s) => s.id != id).toList();
    final nextId = remaining.isNotEmpty ? remaining.first.id : 'default';
    state = state.copyWith(sessions: remaining, activeSessionId: nextId);
    await _saveLocal();
  }

  Future<void> updateSettings(UserSettingsModel updated) async {
    state = state.copyWith(settings: updated);
    await _saveLocal();
    await notifications.scheduleDailyBriefing(
      hour: updated.briefingHour,
      minute: updated.briefingMinute,
      lang: updated.primaryLang,
    );
  }

  String buildLocalDailyBriefing() {
    final lang = state.settings.primaryLang;
    final now = DateTime.now();
    final todayTasks = state.reminders.where((r) {
      if (r.status == ReminderStatus.completed) return false;
      final d = DateTime.fromMillisecondsSinceEpoch(r.dueAtUtcMs, isUtc: true).toLocal();
      return (d.year == now.year && d.month == now.month && d.day == now.day) || d.isBefore(now);
    }).toList();

    final summary = LocalAssistantEngine.computeSummary(state.financeRecords);
    final pendingPay = summary.upcomingPayments.length;

    if (lang == AppLang.ru) {
      return 'Доброе утро! Сегодня у вас ${todayTasks.length} задач(и) и $pendingPay предстоящих платежей.';
    }
    if (lang == AppLang.en) {
      return 'Good morning! You have ${todayTasks.length} task(s) today and $pendingPay pending payment(s).';
    }
    return 'Xayrli tong! Bugun sizda ${todayTasks.length} ta muhim vazifa va $pendingPay ta kutilayotgan to‘lov bor.';
  }

  Future<void> clearAllLocalData() async {
    state = state.copyWith(reminders: [], financeRecords: [], memories: [], sessions: []);
    await _saveLocal();
  }
}

final appControllerProvider = StateNotifierProvider<AppController, AppState>((ref) {
  final firebase = FirebaseService();
  return AppController(
    firebase: firebase,
    notifications: NotificationService(),
    voice: VoiceService(firebase),
    calendar: CalendarSyncService(),
    siri: SiriBridgeService(),
  );
});
