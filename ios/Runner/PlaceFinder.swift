import CoreLocation
import Flutter

/// Says where the device is, roughly, as `PlaceFinder.kt` does on Android.
///
/// Channel `yuvomi/place`: `locate` with `ask` answers `lat` and `lon`, or
/// fails with `denied`, `off` or `failed`. Without `ask` the person is not
/// asked for the permission.
final class PlaceFinder: NSObject, CLLocationManagerDelegate {
  /// How long a search may take, and how old a known place may be.
  private static let patience: TimeInterval = 15
  private static let fresh: TimeInterval = 600

  private lazy var manager: CLLocationManager = {
    let manager = CLLocationManager()
    manager.desiredAccuracy = kCLLocationAccuracyKilometer
    manager.delegate = self
    return manager
  }()
  private var pending: FlutterResult?
  private var asked = false
  private var timer: Timer?

  func attach(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "yuvomi/place", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        guard call.method == "locate" else { return result(FlutterMethodNotImplemented) }
        let ask = (call.arguments as? [String: Any])?["ask"] as? Bool ?? false
        self?.locate(ask: ask, result)
      }
  }

  private func locate(ask: Bool, _ result: @escaping FlutterResult) {
    guard pending == nil else { return result(Self.fault("failed")) }
    pending = result
    switch manager.authorizationStatus {
    case .notDetermined where ask:
      asked = true
      manager.requestWhenInUseAuthorization()
    case .authorizedAlways, .authorizedWhenInUse: search()
    default: refuse()
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard asked, manager.authorizationStatus != .notDetermined else { return }
    asked = false
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse: search()
    default: refuse()
    }
  }

  private func search() {
    if let known = manager.location, -known.timestamp.timeIntervalSinceNow < Self.fresh {
      return found(known)
    }
    timer = Timer.scheduledTimer(withTimeInterval: Self.patience, repeats: false) {
      [weak self] _ in self?.finish(Self.fault("failed"))
    }
    manager.requestLocation()
  }

  /// The system says "denied" too where all location services are off. That
  /// question may take a moment and does not belong on the main thread.
  private func refuse() {
    DispatchQueue.global(qos: .userInitiated).async {
      let on = CLLocationManager.locationServicesEnabled()
      DispatchQueue.main.async { self.finish(Self.fault(on ? "denied" : "off")) }
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations places: [CLLocation]) {
    if let place = places.last { found(place) }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    if (error as? CLError)?.code == .denied { refuse() } else { finish(Self.fault("failed")) }
  }

  private func found(_ place: CLLocation) {
    finish(["lat": place.coordinate.latitude, "lon": place.coordinate.longitude])
  }

  private func finish(_ answer: Any) {
    timer?.invalidate()
    timer = nil
    let result = pending
    pending = nil
    result?(answer)
  }

  private static func fault(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }
}
