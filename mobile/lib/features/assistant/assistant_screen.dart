import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';
import 'ai_orb.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _send(AppController ctrl) {
    final txt = _inputCtrl.text.trim();
    if (txt.isEmpty) return;
    _inputCtrl.clear();
    HapticFeedback.lightImpact();
    ctrl.sendUserMessage(txt, speakResponse: true);
    Future.delayed(const Duration(milliseconds: 120), () {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appControllerProvider);
    final ctrl = ref.read(appControllerProvider.notifier);
    final s = AppStrings(st.settings.primaryLang);

    final OrbPhase phase = st.isListening
        ? OrbPhase.listening
        : st.isSpeaking
            ? OrbPhase.speaking
            : st.isThinking
                ? OrbPhase.thinking
                : OrbPhase.idle;

    final statusLabel = st.isListening
        ? s.orbListening
        : st.isSpeaking
            ? s.orbSpeaking
            : st.isThinking
                ? s.orbThinking
                : s.orbIdle;

    final messages = st.activeSession.messages;

    return Column(
      children: [
        // Status & Controls Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              _StatusChip(
                icon: st.cloudConnected ? Icons.cloud_done_rounded : Icons.offline_bolt_rounded,
                label: st.cloudConnected ? s.cloudConnected : s.offlineMode,
                color: st.cloudConnected ? AppTheme.emeraldAccent : AppTheme.amberAccent,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Mute/Unmute',
                icon: Icon(st.settings.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                onPressed: () {
                  ctrl.updateSettings(st.settings.copyWith(muted: !st.settings.muted));
                },
              ),
              IconButton(
                tooltip: 'Repeat last',
                icon: const Icon(Icons.replay_rounded),
                onPressed: ctrl.repeatLastResponse,
              ),
              FilterChip(
                label: const Text('Auto'),
                selected: st.settings.continuousListening,
                onSelected: (v) {
                  ctrl.updateSettings(st.settings.copyWith(continuousListening: v));
                },
              ),
            ],
          ),
        ),

        // Sensitive Memory Consent Banner
        if (st.pendingSensitiveConsent != null)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.amberAccent.withOpacity(0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.amberAccent.withOpacity(0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.privacy_tip_rounded, color: AppTheme.amberAccent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '"${st.pendingSensitiveConsent!.content}" — xotiraga saqlansinmi?',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                TextButton(onPressed: () => ctrl.confirmPendingMemory(false), child: const Text('Yo‘q')),
                FilledButton(onPressed: () => ctrl.confirmPendingMemory(true), child: const Text('Ha')),
              ],
            ),
          ),

        // Animated Orb Stage
        AnimatedAiOrb(
          phase: phase,
          onTap: () {
            HapticFeedback.mediumImpact();
            if (st.isSpeaking) {
              ctrl.interruptSpeech();
            } else {
              ctrl.toggleListening();
            }
          },
        ),
        Text(statusLabel, style: Theme.of(context).textTheme.bodySmall),
        if (st.partialTranscript.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Text(
              st.partialTranscript,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.cyanAccent, fontWeight: FontWeight.w500),
            ),
          ),

        const SizedBox(height: 8),

        // Quick Action Chips
        SizedBox(
          height: 36,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            scrollDirection: Axis.horizontal,
            itemCount: s.quickPrompts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final p = s.quickPrompts[idx];
              return ActionChip(
                label: Text(p, style: const TextStyle(fontSize: 12)),
                onPressed: () => ctrl.sendUserMessage(p, speakResponse: true),
              );
            },
          ),
        ),

        const SizedBox(height: 8),

        // Chat Transcript
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            itemCount: messages.length,
            itemBuilder: (_, idx) {
              final m = messages[idx];
              final isUser = m.role == 'user';
              final dt = DateTime.fromMillisecondsSinceEpoch(m.createdAtMs, isUtc: true).toLocal();
              return Align(
                alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: isUser
                        ? const LinearGradient(colors: [AppTheme.indigoAccent, Color(0xFF2563EB)])
                        : null,
                    color: isUser ? null : Theme.of(context).cardTheme.color,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isUser ? 16 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 16),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.text,
                        style: TextStyle(color: isUser ? Colors.white : null, fontSize: 14.5),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${DateFormat('HH:mm').format(dt)} • ${m.lang.name.toUpperCase()}',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isUser ? Colors.white70 : Colors.grey,
                            ),
                          ),
                          if (!isUser) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => ctrl.speakText(m.text, m.lang),
                              child: const Icon(Icons.volume_up_rounded, size: 15, color: AppTheme.cyanAccent),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Bottom Input Bar
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              children: [
                IconButton.filledTonal(
                  onPressed: ctrl.toggleListening,
                  icon: Icon(st.isListening ? Icons.stop_rounded : Icons.mic_rounded),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(ctrl),
                    decoration: InputDecoration(
                      hintText: s.chatHint,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (st.isSpeaking)
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: AppTheme.roseAccent),
                    onPressed: ctrl.interruptSpeech,
                    icon: const Icon(Icons.stop_rounded),
                  )
                else
                  IconButton.filled(
                    onPressed: () => _send(ctrl),
                    icon: const Icon(Icons.send_rounded),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _StatusChip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}
