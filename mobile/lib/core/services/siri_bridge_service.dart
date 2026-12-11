import 'package:flutter/services.dart';

class SiriBridgeService {
  static const MethodChannel _channel = MethodChannel('ai.eslatma/siri');

  void listenForSiriCommands(void Function(String commandText) onCommand) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSiriQuickReminder') {
        final text = (call.arguments ?? '').toString().trim();
        if (text.isNotEmpty) {
          onCommand(text);
        }
      }
    });
  }

  Future<void> donateShortcutHint(String phrase) async {
    try {
      await _channel.invokeMethod('donateShortcut', {'phrase': phrase});
    } catch (_) {}
  }
}
