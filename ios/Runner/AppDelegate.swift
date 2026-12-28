import Flutter
import Network
import UIKit
import flutter_local_notifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let network = NetworkWatch()
  private let vault = AdminVault()
  private let scanner = QrScanner()
  private let places = PlaceFinder()
  private let files = DeviceFiles()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    forgetEarlierInstall()
    keepOutOfBackup()
    // "Done" and "Later" on a reminder are answered while the app is shut.
    UNUserNotificationCenter.current().delegate = self
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // The sync in the background; when it runs is up to the system.
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "app.axtop.family.sync", earliestBeginInSeconds: NSNumber(value: 6 * 60 * 60))
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// The keychain outlives an app that was removed. Whoever installs it anew
  /// starts signed out, as on Android. Before the device was unlocked the
  /// settings cannot be read and say nothing about an earlier start.
  private func forgetEarlierInstall() {
    let settings = UserDefaults.standard
    guard UIApplication.shared.isProtectedDataAvailable, !settings.bool(forKey: "started")
    else { return }
    SecItemDelete([kSecClass: kSecClassGenericPassword] as CFDictionary)
    settings.set(true, forKey: "started")
  }

  /// Nothing goes into a backup: the app reads everything again from the
  /// household's server after signing in.
  private func keepOutOfBackup() {
    let files = FileManager.default
    for place in [FileManager.SearchPathDirectory.documentDirectory, .applicationSupportDirectory] {
      guard var folder = files.urls(for: place, in: .userDomainMask).first else { continue }
      try? files.createDirectory(at: folder, withIntermediateDirectories: true)
      var kept = URLResourceValues()
      kept.isExcludedFromBackup = true
      try? folder.setResourceValues(kept)
    }
  }

  /// "Done" or "Later" on a reminder is carried out by code of the app that
  /// starts without its screen. The system puts the app to sleep as soon as
  /// this is over, so it asks for the time the answer needs.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.actionIdentifier != UNNotificationDefaultActionIdentifier { stayAwake(for: 25) }
    super.userNotificationCenter(
      center, didReceive: response, withCompletionHandler: completionHandler)
  }

  func stayAwake(for seconds: TimeInterval) {
    var task = UIBackgroundTaskIdentifier.invalid
    let end = {
      guard task != .invalid else { return }
      UIApplication.shared.endBackgroundTask(task)
      task = .invalid
    }
    task = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: end)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    network.attach(messenger)
    vault.attach(messenger)
    scanner.attach(messenger)
    places.attach(messenger)
    files.attach(messenger)
  }
}

/// Whether there is any network: a request without one is not even tried.
/// Channel `yuvomi/network`.
final class NetworkWatch {
  private let monitor = NWPathMonitor()

  /// Until the system has spoken, a request is tried.
  private var any = true

  func attach(_ messenger: FlutterBinaryMessenger) {
    monitor.pathUpdateHandler = { [weak self] path in self?.any = path.status != .unsatisfied }
    monitor.start(queue: .main)
    FlutterMethodChannel(name: "yuvomi/network", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        if call.method == "any" {
          result(self?.any ?? true)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
  }
}

/// The page on top, over which the system shows its own.
func pageOnTop() -> UIViewController? {
  let windows = UIApplication.shared.connectedScenes
    .compactMap { $0 as? UIWindowScene }
    .flatMap { $0.windows }
  var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
  while let above = top?.presentedViewController, !above.isBeingDismissed { top = above }
  return top
}
