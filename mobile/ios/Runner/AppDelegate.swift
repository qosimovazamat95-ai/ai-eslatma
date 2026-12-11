import Flutter
import UIKit
import UserNotifications
#if canImport(AppIntents)
import AppIntents
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var siriChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "ai.eslatma/siri",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    self.siriChannel = channel

    SiriShortcutDispatcher.shared.onCommand = { text in
      channel.invokeMethod("onSiriQuickReminder", arguments: text)
    }
    if let pending = SiriShortcutDispatcher.shared.consumePending() {
      channel.invokeMethod("onSiriQuickReminder", arguments: pending)
    }
  }
}

final class SiriShortcutDispatcher {
  static let shared = SiriShortcutDispatcher()
  var onCommand: ((String) -> Void)?
  private var pendingCommand: String?

  func dispatchReminder(_ text: String) {
    if let cb = onCommand {
      cb(text)
    } else {
      pendingCommand = text
    }
  }

  func consumePending() -> String? {
    let val = pendingCommand
    pendingCommand = nil
    return val
  }
}

#if canImport(AppIntents)
@available(iOS 16.0, *)
struct CreateAiEslatmaReminderIntent: AppIntent {
  static var title: LocalizedStringResource = "AI Eslatmaga vazifa yozish"
  static var description = IntentDescription("Siri orqali AI Eslatmaga yangi eslatma yoki vazifa qo'shish.")
  static var openAppWhenRun: Bool = true

  @Parameter(title: "Vazifa matni")
  var taskText: String

  static var parameterSummary: some ParameterSummary {
    Summary("AI Eslatmaga \(\.$taskText) yoz")
  }

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    SiriShortcutDispatcher.shared.dispatchReminder(taskText)
    return .result(dialog: "Tushundim. '\(taskText)' AI Eslatmaga yuborildi.")
  }
}

@available(iOS 16.0, *)
struct AiEslatmaShortcutsProvider: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: CreateAiEslatmaReminderIntent(),
      phrases: [
        "\(.applicationName)ga vazifamni yoz",
        "\(.applicationName)da eslatma yarat",
        "Add reminder in \(.applicationName)"
      ],
      shortTitle: "Vazifa qo'shish",
      systemImageName: "bell.badge.fill"
    )
  }
}
#endif
