import Flutter
import LocalAuthentication
import Security

/// Keeps the sign-in of the administration in the keychain of the device,
/// the same as `AdminVault.kt` does on Android.
///
/// The entry never leaves this device, needs a passcode on it, and the
/// system gives it back only after Face ID, Touch ID or the passcode. An
/// entry that also takes the passcode survives a newly enrolled face or
/// finger. So the state of the enrolment is kept beside it: when that
/// changed, the entry is removed and the Dart side asks for the password.
///
/// Channel `yuvomi/vault`: `ready` answers `ok`, `no_lock` or `unsupported`,
/// `holds` whether a secret is kept, `seal` keeps one in place of the last,
/// `open` gives it back, `forget` removes it. `seal` and `open` ask the
/// person first and fail with `canceled`, `lockout`, `unavailable`,
/// `invalidated` or `none`. `confirm` only asks and fails like them.
/// `biometric` answers whether a face or finger is enrolled.
///
/// With `biometricOnly` the question takes no passcode.
final class AdminVault {
  private static let service = "app.axtop.family.vault"
  private static let secretAccount = "admin"
  private static let watchAccount = "admin_watch"

  /// One question to the person at a time.
  private var asking = false

  func attach(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "yuvomi/vault", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let given = call.arguments as? [String: Any] ?? [:]
    let title = given["title"] as? String ?? ""
    let subtitle = given["subtitle"] as? String ?? ""
    let strict = given["biometricOnly"] as? Bool ?? false
    let reason = subtitle.isEmpty ? title : "\(title)\n\(subtitle)"
    switch call.method {
    case "ready": result(hasPasscode() ? "ok" : "no_lock")
    case "holds": result(holds())
    case "biometric": result(enrolment() != nil)
    case "forget":
      forget()
      result(nil)
    case "confirm":
      ask(reason, strict, result) { _ in result(true) }
    case "seal":
      forget()
      let secret = given["secret"] as? String ?? ""
      ask(reason, strict, result) { [weak self] _ in
        guard let self else { return }
        if self.seal(secret) {
          result(nil)
        } else {
          self.forget()
          result(Self.fault("unavailable"))
        }
      }
    case "open":
      guard holds() else { return result(Self.fault("none")) }
      guard unchanged() else {
        forget()
        return result(Self.fault("invalidated"))
      }
      ask(reason, strict, result) { [weak self] context in self?.open(context, result) }
    default: result(FlutterMethodNotImplemented)
    }
  }

  private static func fault(_ code: String, _ message: String? = nil) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }

  private func hasPasscode() -> Bool {
    LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
  }

  /// The state of the enrolled faces and fingers, `nil` where none is. While
  /// the system locks them after too many tries, they are still enrolled.
  private func enrolment() -> Data? {
    let context = LAContext()
    var problem: NSError?
    let usable = context.canEvaluatePolicy(
      .deviceOwnerAuthenticationWithBiometrics, error: &problem)
    guard usable || problem?.code == LAError.biometryLockout.rawValue else { return nil }
    return context.evaluatedPolicyDomainState ?? Data()
  }

  // MARK: - Asking

  /// Shows the question of the system. `done` gets the answered context,
  /// with which the entry can be read without asking again.
  private func ask(
    _ reason: String, _ strict: Bool, _ result: @escaping FlutterResult,
    _ done: @escaping (LAContext) -> Void
  ) {
    guard !asking else { return result(Self.fault("unavailable")) }
    let context = LAContext()
    // Without a text there is no "Enter Password" that would lead nowhere.
    if strict { context.localizedFallbackTitle = "" }
    asking = true
    context.evaluatePolicy(
      strict ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication,
      localizedReason: reason.isEmpty ? "Yuvomi" : reason
    ) { [weak self] passed, problem in
      DispatchQueue.main.async {
        self?.asking = false
        if passed { return done(context) }
        let code: String
        switch (problem as? LAError)?.code {
        case .userCancel, .appCancel, .systemCancel, .userFallback: code = "canceled"
        case .authenticationFailed: code = "canceled"
        case .biometryLockout: code = "lockout"
        default: code = "unavailable"
        }
        result(Self.fault(code, problem?.localizedDescription))
      }
    }
  }

  // MARK: - Keychain

  private func entry(_ account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.service,
      kSecAttrAccount as String: account,
    ]
  }

  private func seal(_ secret: String) -> Bool {
    guard
      let access = SecAccessControlCreateWithFlags(
        nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil)
    else { return false }
    var kept = entry(Self.secretAccount)
    kept[kSecAttrAccessControl as String] = access
    kept[kSecValueData as String] = Data(secret.utf8)
    guard SecItemAdd(kept as CFDictionary, nil) == errSecSuccess else { return false }
    var watch = entry(Self.watchAccount)
    watch[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
    watch[kSecValueData as String] = enrolmentMark()
    return SecItemAdd(watch as CFDictionary, nil) == errSecSuccess
  }

  /// One byte says whether anything is enrolled, then comes the state.
  private func enrolmentMark() -> Data {
    guard let state = enrolment() else { return Data([0]) }
    return Data([1]) + state
  }

  /// Whether faces and fingers are those of when the secret was sealed.
  private func unchanged() -> Bool {
    var query = entry(Self.watchAccount)
    query[kSecReturnData as String] = true
    var found: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess else { return false }
    return found as? Data == enrolmentMark()
  }

  /// Whether a secret is kept; asks nobody.
  private func holds() -> Bool {
    let silent = LAContext()
    silent.interactionNotAllowed = true
    var query = entry(Self.secretAccount)
    query[kSecUseAuthenticationContext as String] = silent
    let status = SecItemCopyMatching(query as CFDictionary, nil)
    return status == errSecSuccess || status == errSecInteractionNotAllowed
  }

  private func open(_ context: LAContext, _ result: @escaping FlutterResult) {
    var query = entry(Self.secretAccount)
    query[kSecReturnData as String] = true
    query[kSecUseAuthenticationContext as String] = context
    // Reading may ask the system again and must not hold up the screen.
    DispatchQueue.global(qos: .userInitiated).async {
      var found: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &found)
      let secret = (found as? Data).flatMap { String(data: $0, encoding: .utf8) }
      DispatchQueue.main.async {
        switch status {
        case errSecSuccess where secret != nil: result(secret)
        case errSecItemNotFound: result(Self.fault("invalidated"))
        case errSecUserCanceled, errSecAuthFailed: result(Self.fault("canceled"))
        default: result(Self.fault("unavailable", "\(status)"))
        }
      }
    }
  }

  private func forget() {
    for account in [Self.secretAccount, Self.watchAccount] {
      SecItemDelete(entry(account) as CFDictionary)
    }
  }
}
