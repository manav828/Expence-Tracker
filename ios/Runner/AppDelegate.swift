import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var checkInChannel: FlutterMethodChannel?
  private var pendingCheckIn = false
  private let checkInID = "expencircle-evening-check-in"
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = self
    if let controller = window?.rootViewController as? FlutterViewController {
      checkInChannel = FlutterMethodChannel(name: "com.manav.expense/daily_check_in", binaryMessenger: controller.binaryMessenger)
      checkInChannel?.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return }
        if call.method == "requestPermission" {
          UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge]) { granted, _ in
            DispatchQueue.main.async { result(granted) }
          }
        } else if call.method == "consumeLaunch" {
          result(self.pendingCheckIn)
          self.pendingCheckIn = false
        } else if call.method == "configure" {
          let args = call.arguments as? [String: Any] ?? [:]
          let enabled = args["enabled"] as? Bool ?? false
          let hour = args["hour"] as? Int ?? 19
          let minute = args["minute"] as? Int ?? 30
          guard (0...23).contains(hour), (0...59).contains(minute) else {
            result(FlutterError(code: "invalid_time", message: "Invalid check-in time.", details: nil)); return
          }
          let center = UNUserNotificationCenter.current()
          if !enabled {
            center.removePendingNotificationRequests(withIdentifiers: [self.checkInID])
            center.removeDeliveredNotifications(withIdentifiers: [self.checkInID])
            result(nil)
            return
          }
          center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
              DispatchQueue.main.async { result(FlutterError(code: "permission_denied", message: "Allow notifications in Settings.", details: nil)) }; return
            }
            let content = UNMutableNotificationContent()
            content.title = "A moment for your money"
            content.body = "Anything left to log today? Finish your expense log whenever you're ready."
            content.userInfo = ["dailyCheckIn": true]
            var time = DateComponents()
            time.hour = hour; time.minute = minute
            let request = UNNotificationRequest(identifier: self.checkInID, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
            center.add(request) { error in
              DispatchQueue.main.async {
                if error != nil { result(FlutterError(code: "schedule_failed", message: "Could not schedule the check-in.", details: nil)) }
                else { result(nil) }
              }
            }
          }
        } else { result(FlutterMethodNotImplemented) }
      }
    }
    return launched
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    if notification.request.identifier == checkInID { completionHandler([]) }
    else { super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler) }
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    if response.notification.request.identifier == checkInID {
      pendingCheckIn = true
      checkInChannel?.invokeMethod("openEntry", arguments: nil)
      completionHandler()
    } else { super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler) }
  }
}
