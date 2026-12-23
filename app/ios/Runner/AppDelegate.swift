import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let push = PushBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = push
    return launched
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SauvBusardPush") {
      push.attach(registrar)
    }
  }
}

final class PushBridge: NSObject, FlutterPlugin, UNUserNotificationCenterDelegate {
  private var channel: FlutterMethodChannel?
  private var pendingRoute: String?
  private var dartReady = false

  static func register(with registrar: FlutterPluginRegistrar) {}

  func attach(_ registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "org.sauvbusard.app/push", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(self, channel: channel)
    registrar.addApplicationDelegate(self)
    self.channel = channel
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "permission":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let state: String
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: state = "granted"
        case .denied: state = "denied"
        default: state = "unknown"
        }
        DispatchQueue.main.async { result(state) }
      }
    case "requestPermission":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
        DispatchQueue.main.async { result(granted ? "granted" : "denied") }
      }
    case "register":
      UIApplication.shared.registerForRemoteNotifications()
      result(nil)
    case "initialRoute":
      dartReady = true
      result(pendingRoute)
      pendingRoute = nil
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    channel?.invokeMethod("onToken", arguments: deviceToken.map { String(format: "%02x", $0) }.joined())
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    channel?.invokeMethod("onTokenError", arguments: error.localizedDescription)
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let route = response.notification.request.content.userInfo["route"] as? String {
      if dartReady, let channel = channel {
        channel.invokeMethod("onTap", arguments: route)
      } else {
        pendingRoute = route
      }
    }
    completionHandler()
  }
}
