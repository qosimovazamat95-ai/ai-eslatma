enum AppLang { uz, ru, en }

enum ReminderCategory { work, family, health, education, finance, personal, other }

enum RepeatRule { none, daily, weekly, monthly, yearly, custom }

enum ReminderPriority { normal, important, urgent }

enum ReminderStatus { active, notified, completed, snoozed }

enum FinanceType { income, expense, lent, borrowed, repayment, payable }

enum MemoryCategory { profile, work, family, dates, preferences, schedule, plans }

class ReminderModel {
  final String id;
  final String title;
  final String notes;
  final int dueAtUtcMs;
  final String timezone;
  final RepeatRule repeat;
  final int? customIntervalMinutes;
  final int? monthlyDay;
  final ReminderPriority priority;
  final ReminderCategory category;
  final ReminderStatus status;
  final AppLang lang;
  final int createdAtMs;
  final int updatedAtMs;

  const ReminderModel({
    required this.id,
    required this.title,
    this.notes = '',
    required this.dueAtUtcMs,
    this.timezone = 'Asia/Tashkent',
    this.repeat = RepeatRule.none,
    this.customIntervalMinutes,
    this.monthlyDay,
    this.priority = ReminderPriority.normal,
    this.category = ReminderCategory.personal,
    this.status = ReminderStatus.active,
    this.lang = AppLang.uz,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  ReminderModel copyWith({
    String? title,
    String? notes,
    int? dueAtUtcMs,
    String? timezone,
    RepeatRule? repeat,
    int? customIntervalMinutes,
    int? monthlyDay,
    ReminderPriority? priority,
    ReminderCategory? category,
    ReminderStatus? status,
    AppLang? lang,
    int? updatedAtMs,
  }) {
    return ReminderModel(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueAtUtcMs: dueAtUtcMs ?? this.dueAtUtcMs,
      timezone: timezone ?? this.timezone,
      repeat: repeat ?? this.repeat,
      customIntervalMinutes: customIntervalMinutes ?? this.customIntervalMinutes,
      monthlyDay: monthlyDay ?? this.monthlyDay,
      priority: priority ?? this.priority,
      category: category ?? this.category,
      status: status ?? this.status,
      lang: lang ?? this.lang,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'dueAtUtcMs': dueAtUtcMs,
        'timezone': timezone,
        'repeat': repeat.name,
        'customIntervalMinutes': customIntervalMinutes,
        'monthlyDay': monthlyDay,
        'priority': priority.name,
        'category': category.name,
        'status': status.name,
        'lang': lang.name,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
      };

  factory ReminderModel.fromJson(Map<String, dynamic> json) {
    return ReminderModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      notes: (json['notes'] ?? '').toString(),
      dueAtUtcMs: (json['dueAtUtcMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      timezone: (json['timezone'] ?? 'Asia/Tashkent').toString(),
      repeat: RepeatRule.values.firstWhere((e) => e.name == json['repeat'], orElse: () => RepeatRule.none),
      customIntervalMinutes: (json['customIntervalMinutes'] as num?)?.toInt(),
      monthlyDay: (json['monthlyDay'] as num?)?.toInt(),
      priority: ReminderPriority.values.firstWhere((e) => e.name == json['priority'], orElse: () => ReminderPriority.normal),
      category: ReminderCategory.values.firstWhere((e) => e.name == json['category'], orElse: () => ReminderCategory.other),
      status: ReminderStatus.values.firstWhere((e) => e.name == json['status'], orElse: () => ReminderStatus.active),
      lang: AppLang.values.firstWhere((e) => e.name == json['lang'], orElse: () => AppLang.uz),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }
}

class FinanceModel {
  final String id;
  final FinanceType type;
  final double amount;
  final String currency;
  final String? counterparty;
  final String category;
  final String description;
  final int? dueDateMs;
  final bool settled;
  final int occurredAtMs;

  const FinanceModel({
    required this.id,
    required this.type,
    required this.amount,
    this.currency = 'UZS',
    this.counterparty,
    this.category = 'general',
    required this.description,
    this.dueDateMs,
    this.settled = false,
    required this.occurredAtMs,
  });

  FinanceModel copyWith({bool? settled, double? amount, String? description}) {
    return FinanceModel(
      id: id,
      type: type,
      amount: amount ?? this.amount,
      currency: currency,
      counterparty: counterparty,
      category: category,
      description: description ?? this.description,
      dueDateMs: dueDateMs,
      settled: settled ?? this.settled,
      occurredAtMs: occurredAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'currency': currency,
        'counterparty': counterparty,
        'category': category,
        'description': description,
        'dueDateMs': dueDateMs,
        'settled': settled,
        'occurredAtMs': occurredAtMs,
      };

  factory FinanceModel.fromJson(Map<String, dynamic> json) {
    return FinanceModel(
      id: (json['id'] ?? '').toString(),
      type: FinanceType.values.firstWhere((e) => e.name == json['type'], orElse: () => FinanceType.expense),
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      currency: (json['currency'] ?? 'UZS').toString(),
      counterparty: json['counterparty'] as String?,
      category: (json['category'] ?? 'general').toString(),
      description: (json['description'] ?? '').toString(),
      dueDateMs: (json['dueDateMs'] as num?)?.toInt(),
      settled: json['settled'] == true,
      occurredAtMs: (json['occurredAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }
}

class MemoryModel {
  final String id;
  final MemoryCategory category;
  final String content;
  final bool consented;
  final bool sensitive;
  final int createdAtMs;
  final int updatedAtMs;

  const MemoryModel({
    required this.id,
    required this.category,
    required this.content,
    this.consented = true,
    this.sensitive = false,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  MemoryModel copyWith({MemoryCategory? category, String? content, int? updatedAtMs}) {
    return MemoryModel(
      id: id,
      category: category ?? this.category,
      content: content ?? this.content,
      consented: consented,
      sensitive: sensitive,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.name,
        'content': content,
        'consented': consented,
        'sensitive': sensitive,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
      };

  factory MemoryModel.fromJson(Map<String, dynamic> json) {
    return MemoryModel(
      id: (json['id'] ?? '').toString(),
      category: MemoryCategory.values.firstWhere((e) => e.name == json['category'], orElse: () => MemoryCategory.profile),
      content: (json['content'] ?? '').toString(),
      consented: json['consented'] != false,
      sensitive: json['sensitive'] == true,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }
}

class ChatMessageModel {
  final String id;
  final String role; // 'user' | 'assistant'
  final String text;
  final AppLang lang;
  final int createdAtMs;

  const ChatMessageModel({
    required this.id,
    required this.role,
    required this.text,
    required this.lang,
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'text': text,
        'lang': lang.name,
        'createdAtMs': createdAtMs,
      };

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: (json['id'] ?? '').toString(),
      role: (json['role'] ?? 'assistant').toString(),
      text: (json['text'] ?? '').toString(),
      lang: AppLang.values.firstWhere((e) => e.name == json['lang'], orElse: () => AppLang.uz),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }
}

class ChatSessionModel {
  final String id;
  final String title;
  final int updatedAtMs;
  final List<ChatMessageModel> messages;

  const ChatSessionModel({
    required this.id,
    required this.title,
    required this.updatedAtMs,
    required this.messages,
  });

  ChatSessionModel copyWith({String? title, int? updatedAtMs, List<ChatMessageModel>? messages}) {
    return ChatSessionModel(
      id: id,
      title: title ?? this.title,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      messages: messages ?? this.messages,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'updatedAtMs': updatedAtMs,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSessionModel.fromJson(Map<String, dynamic> json) {
    final rawMsgs = (json['messages'] as List?) ?? [];
    return ChatSessionModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      messages: rawMsgs.map((e) => ChatMessageModel.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }
}

const String kDefaultGeminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

class UserSettingsModel {
  final AppLang primaryLang;
  final bool darkMode;
  final double voiceSpeed;
  final String voiceStyle; // 'female' | 'male'
  final bool continuousListening;
  final bool muted;
  final bool preferNeuralVoice;
  final int briefingHour;
  final int briefingMinute;
  final String timezone;
  final String geminiApiKey;
  final String azureSpeechKey;
  final String azureSpeechRegion;

  const UserSettingsModel({
    this.primaryLang = AppLang.uz,
    this.darkMode = true,
    this.voiceSpeed = 1.0,
    this.voiceStyle = 'male',
    this.continuousListening = false,
    this.muted = false,
    this.preferNeuralVoice = true,
    this.briefingHour = 8,
    this.briefingMinute = 0,
    this.timezone = 'Asia/Tashkent',
    this.geminiApiKey = kDefaultGeminiApiKey,
    this.azureSpeechKey = '',
    this.azureSpeechRegion = 'eastus',
  });

  UserSettingsModel copyWith({
    AppLang? primaryLang,
    bool? darkMode,
    double? voiceSpeed,
    String? voiceStyle,
    bool? continuousListening,
    bool? muted,
    bool? preferNeuralVoice,
    int? briefingHour,
    int? briefingMinute,
    String? timezone,
    String? geminiApiKey,
    String? azureSpeechKey,
    String? azureSpeechRegion,
  }) {
    return UserSettingsModel(
      primaryLang: primaryLang ?? this.primaryLang,
      darkMode: darkMode ?? this.darkMode,
      voiceSpeed: voiceSpeed ?? this.voiceSpeed,
      voiceStyle: voiceStyle ?? this.voiceStyle,
      continuousListening: continuousListening ?? this.continuousListening,
      muted: muted ?? this.muted,
      preferNeuralVoice: preferNeuralVoice ?? this.preferNeuralVoice,
      briefingHour: briefingHour ?? this.briefingHour,
      briefingMinute: briefingMinute ?? this.briefingMinute,
      timezone: timezone ?? this.timezone,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      azureSpeechKey: azureSpeechKey ?? this.azureSpeechKey,
      azureSpeechRegion: azureSpeechRegion ?? this.azureSpeechRegion,
    );
  }

  Map<String, dynamic> toJson() => {
        'primaryLang': primaryLang.name,
        'darkMode': darkMode,
        'voiceSpeed': voiceSpeed,
        'voiceStyle': voiceStyle,
        'continuousListening': continuousListening,
        'muted': muted,
        'preferNeuralVoice': preferNeuralVoice,
        'briefingHour': briefingHour,
        'briefingMinute': briefingMinute,
        'timezone': timezone,
        'geminiApiKey': geminiApiKey,
        'azureSpeechKey': azureSpeechKey,
        'azureSpeechRegion': azureSpeechRegion,
      };

  factory UserSettingsModel.fromJson(Map<String, dynamic> json) {
    return UserSettingsModel(
      primaryLang: AppLang.values.firstWhere((e) => e.name == json['primaryLang'], orElse: () => AppLang.uz),
      darkMode: json['darkMode'] != false,
      voiceSpeed: (json['voiceSpeed'] as num?)?.toDouble() ?? 1.0,
      voiceStyle: (json['voiceStyle'] ?? 'female').toString(),
      continuousListening: json['continuousListening'] == true,
      muted: json['muted'] == true,
      preferNeuralVoice: json['preferNeuralVoice'] != false,
      briefingHour: (json['briefingHour'] as num?)?.toInt() ?? 8,
      briefingMinute: (json['briefingMinute'] as num?)?.toInt() ?? 0,
      timezone: (json['timezone'] ?? 'Asia/Tashkent').toString(),
      geminiApiKey: (json['geminiApiKey'] ?? '').toString().trim().isEmpty
          ? kDefaultGeminiApiKey
          : json['geminiApiKey'].toString(),
      azureSpeechKey: (json['azureSpeechKey'] ?? '').toString(),
      azureSpeechRegion: (json['azureSpeechRegion'] ?? 'eastus').toString(),
    );
  }
}

class FinanceSummaryModel {
  final double totalIncome;
  final double totalExpenses;
  final double availableBalance;
  final double totalLent;
  final double totalBorrowed;
  final double outstandingLent;
  final double outstandingBorrowed;
  final Map<String, double> byDebtor;
  final Map<String, double> byCreditor;
  final List<FinanceModel> upcomingPayments;
  final Map<String, double> monthlyExpenses;

  const FinanceSummaryModel({
    required this.totalIncome,
    required this.totalExpenses,
    required this.availableBalance,
    required this.totalLent,
    required this.totalBorrowed,
    required this.outstandingLent,
    required this.outstandingBorrowed,
    required this.byDebtor,
    required this.byCreditor,
    required this.upcomingPayments,
    required this.monthlyExpenses,
  });
}
