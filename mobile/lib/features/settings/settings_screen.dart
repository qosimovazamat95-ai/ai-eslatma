import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/app_models.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(appControllerProvider);
    final ctrl = ref.read(appControllerProvider.notifier);
    final set = st.settings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Til va Ko‘rinish', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 10),
                SegmentedButton<AppLang>(
                  segments: const [
                    ButtonSegment(value: AppLang.uz, label: Text("O'zbek")),
                    ButtonSegment(value: AppLang.ru, label: Text('Русский')),
                    ButtonSegment(value: AppLang.en, label: Text('English')),
                  ],
                  selected: {set.primaryLang},
                  onSelectionChanged: (v) => ctrl.updateSettings(set.copyWith(primaryLang: v.first)),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tungi rejim (Dark Mode)'),
                  value: set.darkMode,
                  onChanged: (v) => ctrl.updateSettings(set.copyWith(darkMode: v)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ovoz va AI Suhbat', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: set.voiceStyle,
                  decoration: const InputDecoration(labelText: 'Ovoz turi'),
                  items: const [
                    DropdownMenuItem(value: 'male', child: Text('Sardor Neural (uz-UZ) — Bepul')),
                    DropdownMenuItem(value: 'female', child: Text('Madina Neural (uz-UZ) — Bepul')),
                  ],
                  onChanged: (v) => ctrl.updateSettings(set.copyWith(voiceStyle: v ?? 'female')),
                ),
                const SizedBox(height: 10),
                Text('Gapirish tezligi: ${set.voiceSpeed.toStringAsFixed(2)}x'),
                Slider(
                  value: set.voiceSpeed,
                  min: 0.75,
                  max: 1.4,
                  divisions: 13,
                  onChanged: (v) => ctrl.updateSettings(set.copyWith(voiceSpeed: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gemini TTS ovozidan foydalanish (API kalit bilan)'),
                  subtitle: const Text('O‘chiq bo‘lsa bepul Edge Sardor/Madina Neural ishlaydi'),
                  value: set.preferNeuralVoice,
                  onChanged: (v) => ctrl.updateSettings(set.copyWith(preferNeuralVoice: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Uzluksiz suhbat (Auto-listen)'),
                  value: set.continuousListening,
                  onChanged: (v) => ctrl.updateSettings(set.copyWith(continuousListening: v)),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.key_rounded, size: 18),
                        label: Text(set.geminiApiKey.isEmpty ? 'Gemini Online kaliti' : 'Gemini Online ✓'),
                        onPressed: () => _openGeminiKeyDialog(context, ctrl, set),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.record_voice_over_outlined, size: 18),
                        label: Text(set.azureSpeechKey.isEmpty ? 'Sardor kaliti' : 'Sardor ✓'),
                        onPressed: () => _openAzureKeyDialog(context, ctrl, set),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Ovozni sinash'),
                    onPressed: () => ctrl.speakText(
                      "Assalomu alaykum! Men AI Eslatma yordamchingizman. Bugungi vazifalaringizni eslatib turaman.",
                      AppLang.uz,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kunlik Ertalabki Xulosa (Daily Briefing)', style: Theme.of(context).textTheme.titleSmall),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Briefing vaqti'),
                  subtitle: Text('${set.briefingHour.toString().padLeft(2, '0')}:${set.briefingMinute.toString().padLeft(2, '0')} (${set.timezone})'),
                  trailing: OutlinedButton(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: set.briefingHour, minute: set.briefingMinute),
                      );
                      if (picked != null) {
                        await ctrl.updateSettings(set.copyWith(briefingHour: picked.hour, briefingMinute: picked.minute));
                      }
                    },
                    child: const Text('O‘zgartirish'),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.wb_sunny_rounded),
                    label: const Text('Bugungi xulosani eshitish'),
                    onPressed: () {
                      final text = ctrl.buildLocalDailyBriefing();
                      ctrl.speakText(text, set.primaryLang);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Hisob, Bulut (Firebase) va Xavfsizlik', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                Text(
                  st.cloudConnected
                      ? 'Firebase ulangan • UID: ${ctrl.firebase.uid ?? '-'} (${ctrl.firebase.isAnonymous ? 'Guest' : ctrl.firebase.userEmail})'
                      : 'Lokal rejim faol. Firebase kalitlari ulanganda 24/7 APNs/FCM push xabarlar yoqiladi.',
                  style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                ),
                const SizedBox(height: 10),
                if (st.cloudConnected && ctrl.firebase.isAnonymous)
                  FilledButton.tonal(
                    onPressed: () => _openLinkEmailDialog(context, ctrl),
                    child: const Text('Email va Parol bilan hisobni saqlash'),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.roseAccent),
                  icon: const Icon(Icons.delete_forever_rounded),
                  label: const Text('Barcha lokal ma‘lumotlarni tozalash'),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Barcha ma‘lumotlarni o‘chirish?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bekor')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ha, o‘chirish')),
                        ],
                      ),
                    );
                    if (ok == true) await ctrl.clearAllLocalData();
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openAzureKeyDialog(BuildContext context, AppController ctrl, UserSettingsModel set) async {
    final keyCtrl = TextEditingController(text: set.azureSpeechKey);
    final regCtrl = TextEditingController(text: set.azureSpeechRegion);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Azure Sardor Neural (iPhone & Chrome)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Google Chrome va iPhone’da ham aynan uz-UZ-SardorNeural ovozini ishlatish uchun Microsoft Azure Speech bepul kalitini (oyiga 500 000 belgi bepul) kiriting:',
              style: TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: keyCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Azure Speech Key'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: regCtrl,
              decoration: const InputDecoration(labelText: 'Region (masalan: eastus)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Bekor')),
          FilledButton(
            onPressed: () async {
              await ctrl.updateSettings(set.copyWith(
                azureSpeechKey: keyCtrl.text.trim(),
                azureSpeechRegion: regCtrl.text.trim().isEmpty ? 'eastus' : regCtrl.text.trim(),
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Saqlash'),
          ),
        ],
      ),
    );
  }

  Future<void> _openGeminiKeyDialog(BuildContext context, AppController ctrl, UserSettingsModel set) async {
    final keyCtrl = TextEditingController(text: set.geminiApiKey);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gemini Online Rejimi (API Kalit)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'O‘zbek tilida xuddi Gemini Online rejimidek gaplashishi va ovoz chiqarishi uchun Google AI Studio kalitingizni (aistudio.google.com) kiriting:',
              style: TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: keyCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'AIza...'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Bekor')),
          FilledButton(
            onPressed: () async {
              final k = keyCtrl.text.trim();
              await ctrl.updateSettings(set.copyWith(
                geminiApiKey: k,
                preferNeuralVoice: k.isNotEmpty ? true : set.preferNeuralVoice,
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Saqlash'),
          ),
        ],
      ),
    );
  }

  Future<void> _openLinkEmailDialog(BuildContext context, AppController ctrl) async {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Email bilan bog‘lash'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 8),
            TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Parol')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Bekor')),
          FilledButton(
            onPressed: () async {
              final err = await ctrl.firebase.linkEmailPassword(emailCtrl.text, passCtrl.text);
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err ?? 'Hisob muvaffaqiyatli saqlandi!')),
                );
              }
            },
            child: const Text('Saqlash'),
          ),
        ],
      ),
    );
  }
}
