import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/localization/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'features/assistant/assistant_screen.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/finance/finance_screen.dart';
import 'features/history/history_screen.dart';
import 'features/memory/memory_screen.dart';
import 'features/reminders/reminders_screen.dart';
import 'features/settings/settings_screen.dart';
import 'state/app_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: AiEslatmaApp()));
}

class AiEslatmaApp extends ConsumerStatefulWidget {
  const AiEslatmaApp({super.key});

  @override
  ConsumerState<AiEslatmaApp> createState() => _AiEslatmaAppState();
}

class _AiEslatmaAppState extends ConsumerState<AiEslatmaApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(appControllerProvider.notifier).bootstrap());
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appControllerProvider.select((s) => s.settings));
    return MaterialApp(
      title: 'AI Eslatma',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: settings.darkMode ? ThemeMode.dark : ThemeMode.light,
      home: const MainShell(),
    );
  }
}

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appControllerProvider);
    final s = AppStrings(st.settings.primaryLang);

    final titles = [
      s.navAssistant,
      s.navReminders,
      s.navCalendar,
      s.navFinance,
      s.navMemory,
      s.navHistory,
      s.navSettings,
    ];

    final pages = [
      const AssistantScreen(),
      const RemindersScreen(),
      const CalendarScreen(),
      const FinanceScreen(),
      const MemoryScreen(),
      HistoryScreen(onJumpToAssistant: () => setState(() => _index = 0)),
      const SettingsScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: const LinearGradient(colors: [AppTheme.cyanAccent, AppTheme.indigoAccent]),
              ),
              child: const Icon(Icons.notifications_active_rounded, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Text(titles[_index], style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: s.navHistory,
            icon: const Icon(Icons.history_rounded),
            onPressed: () => setState(() => _index = 5),
          ),
          IconButton(
            tooltip: s.navSettings,
            icon: const Icon(Icons.settings_rounded),
            onPressed: () => setState(() => _index = 6),
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index < 5 ? _index : 0,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.auto_awesome_rounded), label: s.navAssistant),
          NavigationDestination(icon: const Icon(Icons.checklist_rounded), label: s.navReminders),
          NavigationDestination(icon: const Icon(Icons.calendar_month_rounded), label: s.navCalendar),
          NavigationDestination(icon: const Icon(Icons.account_balance_wallet_rounded), label: s.navFinance),
          NavigationDestination(icon: const Icon(Icons.psychology_rounded), label: s.navMemory),
        ],
      ),
    );
  }
}
