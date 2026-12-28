import AVFoundation
import Flutter
import PDFKit
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import WebKit

/// Files, photos, the share sheet, printing, and what the wall display asks
/// of the device: the same as `MainActivity.kt` does on Android.
///
/// Channel `yuvomi/files`. The app holds no right to read files or photos:
/// the pickers of the system hand over what was chosen.
final class DeviceFiles: NSObject {
  /// The longer edge of a photo taken in the app.
  private static let maxEdge: CGFloat = 2400

  private var pending: FlutterResult?
  private var pickMax = 1
  private var treeMax = 1

  /// The folder chosen last; the app may read it until the next one.
  private var folder: URL?

  /// The page given to the print dialog last, which reads it while open.
  private var sheet: PrintSheet?
  private var bell: AVAudioPlayer?

  func attach(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "yuvomi/files", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let given = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "pick":
      pick(given["types"] as? [String] ?? [], max(1, given["max"] as? Int ?? 1), result)
    case "photo": photo(result)
    case "tree":
      treeMax = max(1, given["max"] as? Int ?? 1)
      ask(result) { documents([.folder], several: false, copy: false) }
    case "fetch": fetch(given["uri"] as? String ?? "", result)
    case "send":
      guard let path = given["path"] as? String, FileManager.default.fileExists(atPath: path)
      else { return result(Self.fault("unreadable")) }
      share([URL(fileURLWithPath: path)], result)
    case "text":
      guard let text = given["text"] as? String, !text.isEmpty
      else { return result(Self.fault("unreadable")) }
      share([SharedText(text, subject: given["subject"] as? String ?? "")], result)
    case "print": printPage(given["html"] as? String ?? "", given["name"] as? String ?? "", result)
    case "jpeg":
      jpeg(
        (given["pixels"] as? FlutterStandardTypedData)?.data, given["width"] as? Int ?? 0,
        given["height"] as? Int ?? 0, given["quality"] as? Int ?? 88, result)
    case "pdfPage":
      pdfPage(
        given["path"] as? String ?? "", given["page"] as? Int ?? 0, given["width"] as? Int ?? 0,
        result)
    case "keepScreenOn":
      UIApplication.shared.isIdleTimerDisabled = given["on"] as? Bool ?? false
      result(nil)
    case "chime":
      chime()
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  fileprivate static func fault(_ code: String, _ message: String? = nil) -> FlutterError {
    FlutterError(code: code, message: message, details: nil)
  }

  /// Does `work` off the main thread and answers there.
  private func inBackground(
    _ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let answer: Any?
      do { answer = try work() } catch {
        answer = Self.fault("unreadable", error.localizedDescription)
      }
      DispatchQueue.main.async { result(answer) }
    }
  }

  // MARK: - Choosing

  private func ask(_ result: @escaping FlutterResult, _ page: () -> UIViewController) {
    guard pending == nil else { return result(Self.fault("busy")) }
    guard let below = pageOnTop() else { return result(Self.fault("no_app")) }
    pending = result
    below.present(page(), animated: true)
  }

  private func answer(_ value: Any?) {
    let result = pending
    pending = nil
    result?(value)
  }

  /// Photos lie in the photo library here and not among the files. Where a
  /// picture will do, the person says which of the two to open.
  private func pick(_ mimes: [String], _ most: Int, _ result: @escaping FlutterResult) {
    pickMax = most
    let types = mimes.compactMap(Self.type)
    let pictures = types.isEmpty || types.contains { $0.conforms(to: .image) }
    let files = { [self] in
      documents(types.isEmpty ? [.item] : types, several: most > 1, copy: true)
    }
    guard pictures else { return ask(result, files) }
    ask(result) {
      let choice = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
      let open = { [weak self] (page: UIViewController) in
        guard let below = pageOnTop() else { self?.answer(Self.fault("no_app")); return }
        below.present(page, animated: true)
      }
      choice.addAction(
        UIAlertAction(title: NSLocalizedString("source.photos", comment: ""), style: .default) {
          [weak self] _ in if let self { open(self.library()) }
        })
      choice.addAction(
        UIAlertAction(title: NSLocalizedString("source.files", comment: ""), style: .default) {
          _ in open(files())
        })
      choice.addAction(
        UIAlertAction(title: NSLocalizedString("source.cancel", comment: ""), style: .cancel) {
          [weak self] _ in self?.answer(nil)
        })
      Self.anchor(choice)
      return choice
    }
  }

  private static func type(_ mime: String) -> UTType? {
    switch mime {
    case "image/*": return .image
    case "text/*": return .text
    case "*/*": return .item
    default: return UTType(mimeType: mime)
    }
  }

  /// On an iPad such a page needs a place to point at: the middle.
  private static func anchor(_ page: UIViewController) {
    guard let bubble = page.popoverPresentationController, let view = pageOnTop()?.view
    else { return }
    bubble.sourceView = view
    bubble.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
    bubble.permittedArrowDirections = []
  }

  private func documents(_ types: [UTType], several: Bool, copy: Bool) -> UIViewController {
    let page = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: copy)
    page.allowsMultipleSelection = several
    page.delegate = self
    return page
  }

  private func library() -> UIViewController {
    var wish = PHPickerConfiguration()
    wish.filter = .images
    wish.selectionLimit = pickMax
    // A JPEG instead of the HEIC of the camera, which no server here takes.
    wish.preferredAssetRepresentationMode = .compatible
    let page = PHPickerViewController(configuration: wish)
    page.delegate = self
    page.presentationController?.delegate = self
    return page
  }

  // MARK: - Camera

  private func photo(_ result: @escaping FlutterResult) {
    guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
      return result(Self.fault("no_app"))
    }
    AVCaptureDevice.requestAccess(for: .video) { allowed in
      DispatchQueue.main.async {
        guard allowed else { return result(Self.fault("denied")) }
        self.ask(result) {
          let page = UIImagePickerController()
          page.sourceType = .camera
          page.delegate = self
          return page
        }
      }
    }
  }

  /// Upright and with its longer edge at most `maxEdge` points, so that it
  /// stays under what a server takes as one document.
  private static func shrunk(_ photo: UIImage) -> Data? {
    let size = CGSize(width: photo.size.width * photo.scale, height: photo.size.height * photo.scale)
    let scale = min(1, maxEdge / max(size.width, size.height, 1))
    let target = CGSize(
      width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: target, format: format).jpegData(
      withCompressionQuality: 0.85
    ) { _ in photo.draw(in: CGRect(origin: .zero, size: target)) }
  }

  private static func photoName() -> String {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyyMMdd_HHmmss"
    return "IMG_\(format.string(from: Date())).jpg"
  }

  // MARK: - A folder

  private func open(_ chosen: URL) {
    folder?.stopAccessingSecurityScopedResource()
    folder = chosen.startAccessingSecurityScopedResource() ? chosen : nil
    let result = pending
    pending = nil
    let most = treeMax
    inBackground({ result?($0) }) { try FolderReader.list(chosen, most: most) }
  }

  private func fetch(_ uri: String, _ result: @escaping FlutterResult) {
    // Only what lies in the folder the person chose.
    guard let folder, let file = URL(string: uri), file.isFileURL,
      file.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/")
    else { return result(Self.fault("unreadable")) }
    inBackground(result) {
      try FolderReader.fetch(file) ?? Self.fault("too_large")
    }
  }

  // MARK: - Handing over

  private func share(_ items: [Any], _ result: @escaping FlutterResult) {
    guard let below = pageOnTop() else { return result(Self.fault("no_app")) }
    let page = UIActivityViewController(activityItems: items, applicationActivities: nil)
    Self.anchor(page)
    below.present(page, animated: true) { result(true) }
  }

  private func printPage(_ html: String, _ name: String, _ result: @escaping FlutterResult) {
    guard !html.isEmpty else { return result(Self.fault("unreadable")) }
    guard UIPrintInteractionController.isPrintingAvailable else {
      return result(Self.fault("no_app"))
    }
    sheet = PrintSheet(html, name.isEmpty ? "Yuvomi" : name, result)
  }

  // MARK: - Pictures

  /// The picture in `pixels` (four bytes a pixel: red, green, blue, alpha,
  /// row by row) as a JPEG.
  private func jpeg(
    _ pixels: Data?, _ width: Int, _ height: Int, _ quality: Int, _ result: @escaping FlutterResult
  ) {
    guard let pixels, width > 0, height > 0, pixels.count == width * height * 4 else {
      return result(Self.fault("unreadable"))
    }
    inBackground(result) {
      guard let source = CGDataProvider(data: pixels as CFData),
        let picture = CGImage(
          width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
          bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
          provider: source, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
        let written = UIImage(cgImage: picture).jpegData(
          compressionQuality: CGFloat(min(max(quality, 1), 100)) / 100)
      else { throw CocoaError(.fileWriteUnknown) }
      return FlutterStandardTypedData(bytes: written)
    }
  }

  /// The page `page` (from 0) of the PDF at `path` as a PNG `width` pixels
  /// wide on white, with how many pages the PDF has.
  private func pdfPage(
    _ path: String, _ page: Int, _ width: Int, _ result: @escaping FlutterResult
  ) {
    guard !path.isEmpty, page >= 0, width > 0 else { return result(Self.fault("unreadable")) }
    inBackground(result) {
      guard let pdf = PDFDocument(url: URL(fileURLWithPath: path)), !pdf.isLocked,
        page < pdf.pageCount, let drawn = pdf.page(at: page)
      else { throw CocoaError(.fileReadCorruptFile) }
      let box = drawn.bounds(for: .cropBox)
      let lying = drawn.rotation % 180 != 0
      let across = max(1, lying ? box.height : box.width)
      let along = max(1, lying ? box.width : box.height)
      let w = min(width, 2400)
      let h = min(max(Int(CGFloat(w) * along / across), 1), 6000)
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      let png = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
        .pngData { drawing in
          let context = drawing.cgContext
          UIColor.white.setFill()
          context.fill(CGRect(x: 0, y: 0, width: w, height: h))
          // A PDF counts from the bottom up.
          context.translateBy(x: 0, y: CGFloat(h))
          context.scaleBy(x: CGFloat(w) / across, y: -CGFloat(h) / along)
          drawn.draw(with: .cropBox, to: context)
        }
      return [
        "png": FlutterStandardTypedData(bytes: png), "pages": pdf.pageCount, "width": w,
        "height": h,
      ]
    }
  }

  // MARK: - The wall display

  /// Three short beeps, 0.45 s apart, as the web app's wall plays them. They
  /// sound with the mute switch on as well, so that nobody misses the timer.
  /// No tone is better than an error on the wall.
  private func chime() {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, options: [.duckOthers])
    try? session.setActive(true)
    bell = try? AVAudioPlayer(data: Self.beeps())
    bell?.delegate = self
    bell?.play()
  }

  private static func beeps() -> Data {
    let rate = 22_050
    var samples = [Int16](repeating: 0, count: rate * 135 / 100)
    let length = rate * 32 / 100
    let fade = Double(rate) / 200
    for beep in 0..<3 {
      let start = beep * rate * 45 / 100
      for i in 0..<length where start + i < samples.count {
        let edge = min(1, Double(min(i, length - i)) / fade)
        let wave = sin(2 * .pi * 880 * Double(i) / Double(rate))
        samples[start + i] = Int16(wave * edge * 0.6 * Double(Int16.max))
      }
    }
    let body = samples.withUnsafeBytes { Data($0) }
    func number<T: FixedWidthInteger>(_ value: T) -> Data {
      withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }
    var file = Data("RIFF".utf8) + number(UInt32(36 + body.count)) + Data("WAVEfmt ".utf8)
    file += number(UInt32(16)) + number(UInt16(1)) + number(UInt16(1))
    file += number(UInt32(rate)) + number(UInt32(rate * 2)) + number(UInt16(2)) + number(UInt16(16))
    return file + Data("data".utf8) + number(UInt32(body.count)) + body
  }
}

// MARK: - What the pickers answer

extension DeviceFiles: UIDocumentPickerDelegate {
  func documentPicker(_ page: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    if let first = urls.first, first.hasDirectoryPath { return open(first) }
    let result = pending
    pending = nil
    let most = pickMax
    inBackground({ result?($0) }) {
      guard !urls.isEmpty else { throw CocoaError(.fileReadUnknown) }
      let id = try ShareDrop.putAll(urls.map { ($0, $0.lastPathComponent) }, most: most)
      // The picker made copies for this app; they have done their part.
      for url in urls { try? FileManager.default.removeItem(at: url) }
      return id
    }
  }

  func documentPickerWasCancelled(_ page: UIDocumentPickerViewController) { answer(nil) }
}

extension DeviceFiles: PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
  func picker(_ page: PHPickerViewController, didFinishPicking chosen: [PHPickerResult]) {
    page.dismiss(animated: true)
    let result = pending
    pending = nil
    guard !chosen.isEmpty else { result?(nil); return }
    let most = pickMax
    PhotoCopies.make(of: chosen.map(\.itemProvider)) { [weak self] copies, lost in
      self?.inBackground({ result?($0) }) {
        defer { for copy in copies { try? FileManager.default.removeItem(at: copy.0) } }
        return try ShareDrop.putAll(copies, most: most, lost: lost)
      }
    }
  }

  /// Swiped away instead of closed with its button.
  func presentationControllerDidDismiss(_ controller: UIPresentationController) { answer(nil) }
}

extension DeviceFiles: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  func imagePickerController(
    _ page: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    page.dismiss(animated: true)
    let result = pending
    pending = nil
    let photo = info[.originalImage] as? UIImage
    inBackground({ result?($0) }) {
      guard let photo, let data = Self.shrunk(photo) else { throw CocoaError(.fileReadUnknown) }
      return try ShareDrop.put(data, name: Self.photoName(), mime: "image/jpeg")
    }
  }

  func imagePickerControllerDidCancel(_ page: UIImagePickerController) {
    page.dismiss(animated: true)
    answer(nil)
  }
}

extension DeviceFiles: AVAudioPlayerDelegate {
  /// Music that was turned down goes on as before.
  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    bell = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }
}

// MARK: - Helpers

/// Text for the share sheet, with a subject for apps that have such a line.
private final class SharedText: NSObject, UIActivityItemSource {
  private let text: String
  private let subject: String

  init(_ text: String, subject: String) {
    self.text = text
    self.subject = subject
  }

  func activityViewControllerPlaceholderItem(_ page: UIActivityViewController) -> Any { text }

  func activityViewController(
    _ page: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?
  ) -> Any? { text }

  func activityViewController(
    _ page: UIActivityViewController, subjectForActivityType type: UIActivity.ActivityType?
  ) -> String { subject }
}

/// Lays an HTML page out and opens the print dialog with it. The page runs
/// no script and loads nothing from the network: it brings all it needs.
private final class PrintSheet: NSObject, WKNavigationDelegate {
  /// One rule for each kind of address: WebKit knows no "or" in them.
  private static let block =
    "["
    + ["https?", "wss?", "ftp"].map {
      #"{"trigger":{"url-filter":"^\#($0)://"},"action":{"type":"block"}}"#
    }.joined(separator: ",") + "]"

  private let name: String
  private var result: FlutterResult?
  private var page: WKWebView?

  init(_ html: String, _ name: String, _ result: @escaping FlutterResult) {
    self.name = name
    self.result = result
    super.init()
    WKContentRuleListStore.default().compileContentRuleList(
      forIdentifier: "print", encodedContentRuleList: Self.block
    ) { [weak self] rules, _ in
      guard let self else { return }
      guard let rules else { return self.finish(DeviceFiles.fault("no_app")) }
      let setup = WKWebViewConfiguration()
      setup.defaultWebpagePreferences.allowsContentJavaScript = false
      setup.userContentController.add(rules)
      // The size of an A4 sheet, at 72 points an inch.
      let page = WKWebView(
        frame: CGRect(x: 0, y: 0, width: 595, height: 842), configuration: setup)
      page.navigationDelegate = self
      self.page = page
      page.loadHTMLString(html, baseURL: nil)
    }
  }

  func webView(_ page: WKWebView, didFinish navigation: WKNavigation!) {
    let job = UIPrintInfo(dictionary: nil)
    job.jobName = name
    job.outputType = .general
    let dialog = UIPrintInteractionController.shared
    dialog.printInfo = job
    let layout = page.viewPrintFormatter()
    layout.perPageContentInsets = UIEdgeInsets(top: 36, left: 36, bottom: 36, right: 36)
    dialog.printFormatter = layout
    let shown: Bool
    if UIDevice.current.userInterfaceIdiom == .pad, let view = pageOnTop()?.view {
      let middle = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
      shown = dialog.present(from: middle, in: view, animated: true)
    } else {
      shown = dialog.present(animated: true)
    }
    finish(shown ? true : DeviceFiles.fault("no_app"))
  }

  func webView(_ page: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    finish(DeviceFiles.fault("unreadable", error.localizedDescription))
  }

  func webViewWebContentProcessDidTerminate(_ page: WKWebView) {
    finish(DeviceFiles.fault("unreadable"))
  }

  private func finish(_ answer: Any) {
    result?(answer)
    result = nil
  }
}
