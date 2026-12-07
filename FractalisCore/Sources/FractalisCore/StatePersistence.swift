import Foundation

/// Persists `ExplorerState` as plain JSON (`Codable`) inside Application Support
/// (see decision 0005). Missing or corrupted files fall back silently to `.default`.
public struct ExplorerStateStore: Sendable {
  public let fileURL: URL

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  public static func defaultFileURL(fileManager: FileManager = .default) -> URL {
    let baseDir =
      fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? fileManager.temporaryDirectory
    return
      baseDir
      .appendingPathComponent("Fractalis", isDirectory: true)
      .appendingPathComponent("explorer-state.json", isDirectory: false)
  }

  public func load() -> ExplorerState {
    guard let data = try? Data(contentsOf: fileURL) else {
      return .default
    }
    let decoder = JSONDecoder()
    guard let decoded = try? decoder.decode(ExplorerState.self, from: data) else {
      return .default
    }
    return decoded
  }

  public func save(_ state: ExplorerState) throws {
    let directory = fileURL.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(state)
    try data.write(to: fileURL, options: [.atomic])
  }
}
