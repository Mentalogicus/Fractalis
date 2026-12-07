import Foundation
import Testing

@testable import FractalisCore

@Suite("ExplorerStateStore persistence")
struct StatePersistenceTests {
  @Test("Round-trips all persisted fields and resets session-only isPureCanvas to false")
  func saveAndRestoreState() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("fractalis-tests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let store = ExplorerStateStore(fileURL: tempDir.appendingPathComponent("explorer-state.json"))
    let savedState = ExplorerState(
      activeFractal: .julia,
      mandelbrotView: ViewportState(
        centerReal: DoubleFloat(-0.7436438),
        centerImag: DoubleFloat(0.1318259),
        zoom: 4_280.0
      ),
      juliaView: ViewportState(centerReal: DoubleFloat(0.1), centerImag: DoubleFloat(-0.2), zoom: 3.5),
      mandelbrotHistory: [.defaultMandelbrot],
      juliaHistory: [.defaultJulia],
      iterationMode: .manual,
      manualIterations: 640,
      juliaReal: -0.123,
      juliaImag: 0.745,
      isControlsOpen: true,
      isPureCanvas: true
    )

    try store.save(savedState)
    let restored = store.load()

    #expect(restored.activeFractal == .julia)
    #expect(restored.mandelbrotView == savedState.mandelbrotView)
    #expect(restored.juliaView == savedState.juliaView)
    #expect(restored.mandelbrotHistory == savedState.mandelbrotHistory)
    #expect(restored.juliaHistory == savedState.juliaHistory)
    #expect(restored.iterationMode == .manual)
    #expect(restored.manualIterations == 640)
    #expect(restored.juliaReal == -0.123)
    #expect(restored.juliaImag == 0.745)
    #expect(restored.isControlsOpen == true)
    // Session-only field always resets to false on cold launch
    #expect(restored.isPureCanvas == false)
  }

  @Test("Missing or corrupted state file falls back silently to default Mandelbrot state")
  func missingAndCorruptedFallback() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("fractalis-corrupt-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let url = tempDir.appendingPathComponent("explorer-state.json")
    let store = ExplorerStateStore(fileURL: url)

    // Missing file
    #expect(store.load() == .default)

    // Corrupted JSON
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    try Data("{ not valid json !!!".utf8).write(to: url)
    #expect(store.load() == .default)
  }

  @Test("Default file URL points inside Fractalis directory")
  func defaultFileURL() {
    let url = ExplorerStateStore.defaultFileURL()
    #expect(url.lastPathComponent == "explorer-state.json")
    #expect(url.deletingLastPathComponent().lastPathComponent == "Fractalis")
  }
}
