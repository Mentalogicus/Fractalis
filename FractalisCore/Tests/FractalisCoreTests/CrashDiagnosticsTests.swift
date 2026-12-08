import Foundation
import Testing

@testable import FractalisCore

@Suite("Crash reporting & diagnostics")
struct CrashDiagnosticsTests {
  @Test("Activation policy validates DSN, user toggle, and Debug vs TestFlight/Production rules")
  func activationPolicyMatrix() {
    let validDSN = "https://public@o12345.ingest.sentry.io/67890"

    #expect(CrashReportingActivationPolicy.normalizedDSN(nil) == nil)
    #expect(CrashReportingActivationPolicy.normalizedDSN("") == nil)
    #expect(CrashReportingActivationPolicy.normalizedDSN("   ") == nil)
    #expect(CrashReportingActivationPolicy.normalizedDSN("not-a-dsn") == nil)
    #expect(CrashReportingActivationPolicy.normalizedDSN("  \(validDSN)\n") == validDSN)

    // TestFlight and Production activate when DSN + user enabled
    #expect(
      CrashReportingActivationPolicy.shouldEnable(
        rawDSN: validDSN,
        isUserEnabled: true,
        environment: .testflight
      )
    )
    #expect(
      CrashReportingActivationPolicy.shouldEnable(
        rawDSN: validDSN,
        isUserEnabled: true,
        environment: .production
      )
    )

    // Respects user opt-out and missing DSN
    #expect(
      !CrashReportingActivationPolicy.shouldEnable(
        rawDSN: validDSN,
        isUserEnabled: false,
        environment: .testflight
      )
    )
    #expect(
      !CrashReportingActivationPolicy.shouldEnable(
        rawDSN: "",
        isUserEnabled: true,
        environment: .production
      )
    )

    // Debug stays inactive by default unless explicitly overridden
    #expect(
      !CrashReportingActivationPolicy.shouldEnable(
        rawDSN: validDSN,
        isUserEnabled: true,
        environment: .debug
      )
    )
    #expect(
      CrashReportingActivationPolicy.shouldEnable(
        rawDSN: validDSN,
        isUserEnabled: true,
        environment: .debug,
        debugOverrideEnabled: true
      )
    )

    #expect(CrashEnvironment.debug.displayBadge == "Local Debug")
    #expect(CrashEnvironment.testflight.displayBadge == "TestFlight")
    #expect(CrashEnvironment.production.displayBadge == nil)
    #expect(CrashEnvironment.debug.showsTestEventControl)
    #expect(CrashEnvironment.testflight.showsTestEventControl)
    #expect(!CrashEnvironment.production.showsTestEventControl)
  }

  @Test("CrashDiagnosticsContext maps anonymized fractal state tags and coarse zoom buckets")
  func diagnosticsContextAndZoomBuckets() {
    #expect(CrashDiagnosticsContext.zoomBucket(forLog10Zoom: -0.5) == "1x")
    #expect(CrashDiagnosticsContext.zoomBucket(forLog10Zoom: 0.4) == "1x")
    #expect(CrashDiagnosticsContext.zoomBucket(forLog10Zoom: 3.9) == "10^3x")
    #expect(CrashDiagnosticsContext.zoomBucket(forLog10Zoom: 17.2) == "10^15x")
    #expect(CrashDiagnosticsContext.zoomBucket(forLog10Zoom: 142.8) == "10^100x")
    #expect(CrashDiagnosticsContext.zoomBucket(forLog10Zoom: .nan) == "1x")

    var state = ExplorerState.default
    let mandelContext = CrashDiagnosticsContext(state: state)
    #expect(mandelContext.tags["fractal.kind"] == "mandelbrot")
    #expect(mandelContext.tags["fractal.zoom_bucket"] == "1x")
    #expect(mandelContext.tags["fractal.linked_julia"] == "false")
    #expect(mandelContext.tags["chaos.preset"] == nil)

    state.activeFractal = .chaos
    state.chaos.presetID = .customSandbox
    state.isEditingChaosFrames = true
    let chaosContext = CrashDiagnosticsContext(state: state)
    #expect(chaosContext.tags["fractal.kind"] == "chaos")
    #expect(chaosContext.tags["chaos.preset"] == "customSandbox")
    #expect(chaosContext.tags["chaos.rules_count"] == "\(state.chaos.transforms.count)")
    #expect(chaosContext.tags["chaos.editing_frames"] == "true")

    let crumb = CrashBreadcrumb(message: "Randomize Chaos", data: ["rules": "4"])
    #expect(crumb.category == "explorer")
    #expect(crumb.message == "Randomize Chaos")
    #expect(crumb.data["rules"] == "4")
  }

  @Test("ExplorerEngine toggles crash reporting preference and persists backward-compatibly")
  func engineToggleAndPersistence() throws {
    var engine = ExplorerEngine()
    #expect(engine.state.isCrashReportingEnabled)

    // No-op when setting same value
    #expect(!engine.setCrashReportingEnabled(true).didChangePersistedState)
    #expect(engine.setCrashReportingEnabled(false).didChangePersistedState)
    #expect(!engine.state.isCrashReportingEnabled)

    let encoded = try JSONEncoder().encode(engine.state)
    let decoded = try JSONDecoder().decode(ExplorerState.self, from: encoded)
    #expect(!decoded.isCrashReportingEnabled)

    // Legacy saves without isCrashReportingEnabled default to true
    let legacyJSON = """
      {
        "activeFractal": "mandelbrot",
        "mandelbrotView": { "centerRealDecimal": "-0.5", "centerImagDecimal": "0", "log10Zoom": 0.0 },
        "juliaView": { "centerRealDecimal": "0", "centerImagDecimal": "0", "log10Zoom": 0.0 },
        "mandelbrotHistory": [],
        "juliaHistory": [],
        "iterationMode": "auto",
        "manualIterations": 250,
        "juliaReal": -0.8,
        "juliaImag": 0.156,
        "isControlsOpen": false
      }
      """
    let legacy = try JSONDecoder().decode(ExplorerState.self, from: Data(legacyJSON.utf8))
    #expect(legacy.isCrashReportingEnabled)
  }
}
