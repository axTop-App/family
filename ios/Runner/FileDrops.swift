import Foundation
import UIKit
import UniformTypeIdentifiers

/// The largest file the app takes.
private let maxBytes = 30 * 1024 * 1024

private func cache(_ name: String) throws -> URL {
  let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    .appendingPathComponent(name, isDirectory: true)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}

private func size(of file: URL) -> Int? {
  try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
}

private func mime(of name: String) -> String {
  UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType ?? ""
}

/// Puts files down in the cache, in the folder `share`: a description as
/// `<id>.json` and beside it the files. `SharedContent` in Dart reads them by
/// the id, as it reads those of `ShareDrop.kt`.
enum ShareDrop {
  /// Clears what has lain there for a day and names what comes next. What is
  /// younger may still belong to an open form.
  private static func fresh() throws -> (URL, String) {
    let folder = try cache("share")
    let old = Date().addingTimeInterval(-24 * 60 * 60)
    let lying = try? FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
    for file in lying ?? [] {
      let changed = try? file.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate
      if let changed, changed < old { try? FileManager.default.removeItem(at: file) }
    }
    return (folder, UUID().uuidString.lowercased())
  }

  /// Puts down the `files`, each with its name, at most `most` of them; the
  /// id. The description counts what is missing: larger than the app takes,
  /// not readable (with `lost`, that never came), more than `most`.
  static func putAll(_ files: [(URL, String)], most: Int, lost: Int = 0) throws -> String {
    let (folder, id) = try fresh()
    var described: [[String: Any]] = []
    var tooLarge = 0
    var unreadable = lost
    for (index, (file, name)) in files.prefix(most).enumerated() {
      let copy = folder.appendingPathComponent("\(id)-\(index).bin")
      if let bytes = size(of: file), bytes > maxBytes {
        tooLarge += 1
      } else if (try? FileManager.default.copyItem(at: file, to: copy)) != nil {
        // The copy keeps the age of the file; the next clearing up would take it.
        try? FileManager.default.setAttributes(
          [.modificationDate: Date()], ofItemAtPath: copy.path)
        described.append(["path": copy.path, "name": name, "mime": mime(of: name)])
      } else {
        unreadable += 1
      }
    }
    try write(
      [
        "text": "", "subject": "", "files": described, "too_large": tooLarge,
        "unreadable": unreadable, "left_out": max(0, files.count - most),
      ], to: folder, id)
    return id
  }

  /// Puts `data` down as one file; the id.
  static func put(_ data: Data, name: String, mime: String) throws -> String {
    let (folder, id) = try fresh()
    let file = folder.appendingPathComponent("\(id).bin")
    try data.write(to: file)
    try write(
      ["text": "", "subject": "", "file": ["path": file.path, "name": name, "mime": mime]],
      to: folder, id)
    return id
  }

  private static func write(_ note: [String: Any], to folder: URL, _ id: String) throws {
    try JSONSerialization.data(withJSONObject: note)
      .write(to: folder.appendingPathComponent("\(id).json"))
  }
}

/// Copies of photos from the library, which hands each over only for a
/// moment.
enum PhotoCopies {
  /// Answers on the main thread with the copies and their names in the order
  /// chosen, and how many could not be had.
  static func make(
    of photos: [NSItemProvider], _ done: @escaping ([(URL, String)], Int) -> Void
  ) {
    var copies = [Int: (URL, String)]()
    let all = DispatchGroup()
    let guarded = DispatchQueue(label: "app.axtop.family.photos")
    for (index, photo) in photos.enumerated() {
      let offered = photo.registeredTypeIdentifiers.compactMap { UTType($0) }
      let wanted =
        [UTType.jpeg, .png, .gif, .webP].first(where: offered.contains)
        ?? offered.first { $0.conforms(to: .image) }
      guard let wanted else { continue }
      all.enter()
      photo.loadFileRepresentation(forTypeIdentifier: wanted.identifier) { file, _ in
        defer { all.leave() }
        guard let file, let copy = keep(file, wanted, named: photo.suggestedName) else { return }
        guarded.sync { copies[index] = copy }
      }
    }
    all.notify(queue: .main) {
      let kept = guarded.sync { copies }
      done(photos.indices.compactMap { kept[$0] }, photos.count - kept.count)
    }
  }

  private static func keep(_ file: URL, _ type: UTType, named: String?) -> (URL, String)? {
    let base = (named?.isEmpty == false ? named! : file.deletingPathExtension().lastPathComponent)
    guard let folder = try? cache("library") else { return nil }
    let copy = folder.appendingPathComponent(UUID().uuidString)
    // HEIC and the like: written anew as a JPEG.
    if ![UTType.jpeg, .png, .gif, .webP].contains(type) {
      guard let written = UIImage(contentsOfFile: file.path)?.jpegData(compressionQuality: 0.9),
        (try? written.write(to: copy)) != nil
      else { return nil }
      return (copy, "\(base).jpg")
    }
    guard (try? FileManager.default.copyItem(at: file, to: copy)) != nil else { return nil }
    return (copy, "\(base).\(type.preferredFilenameExtension ?? "jpg")")
  }
}

/// Reads a folder the person chose: which files lie in it and under it, and
/// one of them at a time into the cache (`tree/<id>.bin`).
enum FolderReader {
  /// How many folders are read at most, so that no tree takes forever.
  private static let maxFolders = 500

  /// The files under `root`, at most `most`, as JSON: the `name` of the
  /// folder, `files` with `path` (the folder first), `uri`, `mime` and
  /// `size`, and `more` where it holds more than that.
  static func list(_ root: URL, most: Int) throws -> String {
    try? FileManager.default.removeItem(at: try cache("tree"))
    var files: [[String: Any]] = []
    var more = false
    // The top of a storage has an inner name; the person knows it by another.
    let shown = try? root.resourceValues(forKeys: [.localizedNameKey]).localizedName
    let rootName = shown.map(partOfPath) ?? named(root)
    var waiting = [(root, rootName)]
    var read = 0
    let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
    // The chosen folder itself has to be readable; one below it is passed over.
    _ = try FileManager.default.contentsOfDirectory(atPath: root.path)
    while !waiting.isEmpty, !more {
      let (folder, path) = waiting.removeFirst()
      read += 1
      if read > maxFolders {
        more = true
        break
      }
      let lying = try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)
      for file in (lying ?? []).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
        let facts = try? file.resourceValues(forKeys: Set(keys))
        let filePath = path + "/" + named(file)
        if facts?.isDirectory == true {
          waiting.append((file, filePath))
          continue
        }
        if files.count >= most {
          more = true
          break
        }
        var described: [String: Any] = [
          "path": filePath, "uri": file.absoluteString, "mime": mime(of: file.lastPathComponent),
        ]
        if let bytes = facts?.fileSize { described["size"] = bytes }
        files.append(described)
      }
    }
    let note: [String: Any] = ["name": rootName, "files": files, "more": more]
    return String(decoding: try JSONSerialization.data(withJSONObject: note), as: UTF8.self)
  }

  /// Copies `file` into the cache; its path, or `nil` when it is larger than
  /// the app takes. The coordinator fetches what still lies in iCloud.
  static func fetch(_ file: URL) throws -> String? {
    let copy = try cache("tree").appendingPathComponent(UUID().uuidString + ".bin")
    var refused: NSError?
    var outcome: Result<Bool, Error> = .failure(CocoaError(.fileReadUnknown))
    NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &refused) { ready in
      outcome = Result {
        if let bytes = size(of: ready), bytes > maxBytes { return false }
        try FileManager.default.copyItem(at: ready, to: copy)
        return true
      }
    }
    if let refused { throw refused }
    return try outcome.get() ? copy.path : nil
  }

  /// A name as one part of a path, written the one way the server compares.
  private static func partOfPath(_ name: String) -> String {
    name.precomposedStringWithCanonicalMapping.replacingOccurrences(of: "/", with: "_")
  }

  private static func named(_ file: URL) -> String { partOfPath(file.lastPathComponent) }
}
