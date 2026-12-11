import '../models/app_models.dart';

class AppStrings {
  final AppLang lang;
  const AppStrings(this.lang);

  String get appTitle => 'AI Eslatma';

  String get navAssistant => lang == AppLang.ru ? 'Ассистент' : lang == AppLang.en ? 'Assistant' : 'Yordamchi';
  String get navReminders => lang == AppLang.ru ? 'Задачи' : lang == AppLang.en ? 'Reminders' : 'Eslatmalar';
  String get navCalendar => lang == AppLang.ru ? 'Календарь' : lang == AppLang.en ? 'Calendar' : 'Kalendar';
  String get navFinance => lang == AppLang.ru ? 'Финансы' : lang == AppLang.en ? 'Finance' : 'Moliya';
  String get navMemory => lang == AppLang.ru ? 'Память' : lang == AppLang.en ? 'Memory' : 'Xotira';
  String get navHistory => lang == AppLang.ru ? 'История' : lang == AppLang.en ? 'History' : 'Tarix';
  String get navSettings => lang == AppLang.ru ? 'Настройки' : lang == AppLang.en ? 'Settings' : 'Sozlamalar';

  String get orbIdle => lang == AppLang.ru
      ? 'Нажмите микрофон или напишите сообщение'
      : lang == AppLang.en
          ? 'Tap the microphone or type below'
          : 'Mikrofonni bosing yoki pastga yozing';
  String get orbListening => lang == AppLang.ru ? 'Слушаю... Говорите' : lang == AppLang.en ? 'Listening... Speak now' : 'Tinglayapman... Gapiring';
  String get orbSpeaking => lang == AppLang.ru ? 'Говорю...' : lang == AppLang.en ? 'Speaking...' : 'Gapirmoqdaman...';
  String get orbThinking => lang == AppLang.ru ? 'Думаю...' : lang == AppLang.en ? 'Thinking...' : 'O‘ylayapman...';

  String get chatHint => lang == AppLang.ru
      ? 'Например: Напомни завтра в 9 совещание...'
      : lang == AppLang.en
          ? 'E.g. Remind me tomorrow at 9 AM...'
          : 'Masalan: Ertaga soat 9 da uchrashuvni eslat...';

  String get cloudConnected => lang == AppLang.ru ? 'Облачный AI' : lang == AppLang.en ? 'Cloud AI' : 'Online Cloud AI';
  String get offlineMode => lang == AppLang.ru ? 'Локальный режим' : lang == AppLang.en ? 'Local Mode' : 'Lokal rejim';

  String get welcomeMsg => lang == AppLang.ru
      ? 'Здравствуйте! Я AI Eslatma — ваш умный голосовой помощник на узбекском, русском и английском. Расскажите о задачах, финансах или личных заметках!'
      : lang == AppLang.en
          ? 'Hello! I am AI Eslatma, your personal voice assistant in Uzbek, Russian, and English. Tell me your reminders, expenses, or notes!'
          : 'Assalomu alaykum! Men AI Eslatma — sizning o‘zbek, rus va ingliz tillaridagi aqlli shaxsiy yordamchingizman. Eslatma, moliya yoki shaxsiy rejalaringizni bemalol ayting!';

  List<String> get quickPrompts => lang == AppLang.ru
      ? [
          'Напомни завтра в 09:00 о встрече',
          'Потратил 150 тысяч сум на еду',
          'Какие у меня дела сегодня?',
          'Кто мне должен деньги?',
        ]
      : lang == AppLang.en
          ? [
              'Remind me tomorrow at 9 AM about meeting',
              'Spent 150 thousand soums on food',
              'What is my schedule today?',
              'Who owes me money?',
            ]
          : [
              'Ertaga soat 9 da direktor bilan uchrashuvim bor',
              'Bugun 150 ming so\'m oziq-ovqatga sarfladim',
              'Bugun nima ishlarim bor?',
              'Kimlardan pul olishim kerak?',
            ];

  String categoryLabel(ReminderCategory cat) {
    switch (cat) {
      case ReminderCategory.work:
        return lang == AppLang.ru ? 'Работа' : lang == AppLang.en ? 'Work' : 'Ish';
      case ReminderCategory.family:
        return lang == AppLang.ru ? 'Семья' : lang == AppLang.en ? 'Family' : 'Oila';
      case ReminderCategory.health:
        return lang == AppLang.ru ? 'Здоровье' : lang == AppLang.en ? 'Health' : 'Salomatlik';
      case ReminderCategory.education:
        return lang == AppLang.ru ? 'Учёба' : lang == AppLang.en ? 'Education' : 'Ta‘lim';
      case ReminderCategory.finance:
        return lang == AppLang.ru ? 'Финансы' : lang == AppLang.en ? 'Finance' : 'Moliya';
      case ReminderCategory.personal:
        return lang == AppLang.ru ? 'Личное' : lang == AppLang.en ? 'Personal' : 'Shaxsiy';
      case ReminderCategory.other:
        return lang == AppLang.ru ? 'Другое' : lang == AppLang.en ? 'Other' : 'Boshqa';
    }
  }

  String repeatLabel(RepeatRule r) {
    switch (r) {
      case RepeatRule.none:
        return lang == AppLang.ru ? 'Один раз' : lang == AppLang.en ? 'Once' : 'Bir marta';
      case RepeatRule.daily:
        return lang == AppLang.ru ? 'Ежедневно' : lang == AppLang.en ? 'Daily' : 'Har kuni';
      case RepeatRule.weekly:
        return lang == AppLang.ru ? 'Еженедельно' : lang == AppLang.en ? 'Weekly' : 'Har hafta';
      case RepeatRule.monthly:
        return lang == AppLang.ru ? 'Ежемесячно' : lang == AppLang.en ? 'Monthly' : 'Har oy';
      case RepeatRule.yearly:
        return lang == AppLang.ru ? 'Ежегодно' : lang == AppLang.en ? 'Yearly' : 'Har yili';
      case RepeatRule.custom:
        return lang == AppLang.ru ? 'Свой интервал' : lang == AppLang.en ? 'Custom' : 'Maxsus';
    }
  }

  String memoryCategoryLabel(MemoryCategory c) {
    switch (c) {
      case MemoryCategory.profile:
        return lang == AppLang.ru ? 'Профиль' : lang == AppLang.en ? 'Profile' : 'Profil';
      case MemoryCategory.work:
        return lang == AppLang.ru ? 'Работа' : lang == AppLang.en ? 'Work' : 'Ish';
      case MemoryCategory.family:
        return lang == AppLang.ru ? 'Семья' : lang == AppLang.en ? 'Family' : 'Oila';
      case MemoryCategory.dates:
        return lang == AppLang.ru ? 'Даты' : lang == AppLang.en ? 'Dates' : 'Muhim sanalar';
      case MemoryCategory.preferences:
        return lang == AppLang.ru ? 'Предпочтения' : lang == AppLang.en ? 'Preferences' : 'Afzalliklar';
      case MemoryCategory.schedule:
        return lang == AppLang.ru ? 'Распорядок' : lang == AppLang.en ? 'Schedule' : 'Kun tartibi';
      case MemoryCategory.plans:
        return lang == AppLang.ru ? 'Планы' : lang == AppLang.en ? 'Plans' : 'Rejalar';
    }
  }
}
