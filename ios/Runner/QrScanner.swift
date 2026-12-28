import AVFoundation
import Flutter
import UIKit

/// Reads a QR code with the camera, as `ScanActivity.kt` does on Android.
///
/// Channel `yuvomi/scan`: `scan` with `hint` and `cancel` answers the text of
/// the code, `nil` when the person gave up, or fails with `denied`,
/// `no_camera` or `failed`.
final class QrScanner {
  private var open = false

  func attach(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "yuvomi/scan", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        guard call.method == "scan" else { return result(FlutterMethodNotImplemented) }
        let given = call.arguments as? [String: Any] ?? [:]
        self?.scan(given["hint"] as? String ?? "", given["cancel"] as? String ?? "", result)
      }
  }

  private func scan(_ hint: String, _ cancel: String, _ result: @escaping FlutterResult) {
    guard !open else { return result(Self.fault("failed")) }
    guard let camera = AVCaptureDevice.default(for: .video) else {
      return result(Self.fault("no_camera"))
    }
    open = true
    AVCaptureDevice.requestAccess(for: .video) { allowed in
      DispatchQueue.main.async {
        guard allowed else { return self.finish(result, Self.fault("denied")) }
        guard let page = ScanPage(camera: camera, hint: hint, cancel: cancel),
          let below = pageOnTop()
        else { return self.finish(result, Self.fault("failed")) }
        page.done = { [weak self] text in self?.finish(result, text) }
        page.modalPresentationStyle = .fullScreen
        below.present(page, animated: true)
      }
    }
  }

  private func finish(_ result: FlutterResult, _ answer: Any?) {
    open = false
    result(answer)
  }

  private static func fault(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }
}

/// The picture of the camera, with a hint and a way back.
private final class ScanPage: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  var done: ((String?) -> Void)?

  private let session = AVCaptureSession()
  private let queue = DispatchQueue(label: "app.axtop.family.scan")
  private let preview: AVCaptureVideoPreviewLayer
  private let hint: String
  private let cancel: String
  private var answered = false

  init?(camera: AVCaptureDevice, hint: String, cancel: String) {
    self.hint = hint
    self.cancel = cancel
    preview = AVCaptureVideoPreviewLayer(session: session)
    super.init(nibName: nil, bundle: nil)
    let output = AVCaptureMetadataOutput()
    guard let input = try? AVCaptureDeviceInput(device: camera),
      session.canAddInput(input), session.canAddOutput(output)
    else { return nil }
    session.addInput(input)
    session.addOutput(output)
    guard output.availableMetadataObjectTypes.contains(.qr) else { return nil }
    output.setMetadataObjectsDelegate(self, queue: .main)
    output.metadataObjectTypes = [.qr]
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    preview.videoGravity = .resizeAspectFill
    view.layer.addSublayer(preview)

    let text = UILabel()
    text.text = hint
    text.textColor = .white
    text.numberOfLines = 0
    text.textAlignment = .center
    text.font = .preferredFont(forTextStyle: .body)
    text.adjustsFontForContentSizeCategory = true

    var look = UIButton.Configuration.filled()
    look.title = cancel
    look.baseBackgroundColor = .white
    look.baseForegroundColor = .black
    look.cornerStyle = .capsule
    let back = UIButton(
      configuration: look, primaryAction: UIAction { [weak self] _ in self?.finish(nil) })

    let column = UIStackView(arrangedSubviews: [text, back])
    column.axis = .vertical
    column.alignment = .center
    column.spacing = 16
    column.isLayoutMarginsRelativeArrangement = true
    column.layoutMargins = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
    column.backgroundColor = UIColor.black.withAlphaComponent(0.6)
    column.layer.cornerRadius = 20
    column.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(column)
    let safe = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      column.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
      column.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -24),
      column.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: 24),
      column.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
      back.heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
    ])
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview.frame = view.bounds
    guard let turn = view.window?.windowScene?.interfaceOrientation,
      let connection = preview.connection, connection.isVideoOrientationSupported
    else { return }
    switch turn {
    case .landscapeLeft: connection.videoOrientation = .landscapeLeft
    case .landscapeRight: connection.videoOrientation = .landscapeRight
    case .portraitUpsideDown: connection.videoOrientation = .portraitUpsideDown
    default: connection.videoOrientation = .portrait
    }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    queue.async { [session] in session.startRunning() }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    queue.async { [session] in session.stopRunning() }
  }

  func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput codes: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    let text = codes.lazy.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
      .first { !$0.isEmpty }
    if let text { finish(text) }
  }

  private func finish(_ text: String?) {
    guard !answered else { return }
    answered = true
    dismiss(animated: true) { [done] in done?(text) }
  }
}
