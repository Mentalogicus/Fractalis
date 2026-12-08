import Foundation

public enum CrashEnvironment: String, Equatable, Hashable, Sendable {
  case debug
  case testflight
  case production

  public var displayBadge: String? {
    switch self {
    case .debug: "Local Debug"
    case .testflight: "TestFlight"
    case .production: nil
    }
  }

  public var showsTestEventControl: Bool {
    self != .production
  }
}

/// Pure, testable activation rules deciding whether Sentry should run for a given build and user preference.
public enum CrashReportingActivationPolicy {
  public static func normalizedDSN(_ rawDSN: String?) -> String? {
    guard let trimmed = rawDSN?.trimmingCharacters(in: .whitespacesAndNewlines),
      !trimmed.isEmpty,
      trimmed.hasPrefix("https://"),
      trimmed.contains("@")
    else {
      return nil
    }
    return trimmed
  }

  public static func shouldEnable(
    rawDSN: String?,
    isUserEnabled: Bool,
    environment: CrashEnvironment,
    debugOverrideEnabled: Bool = false
  ) -> Bool {
    guard isUserEnabled, normalizedDSN(rawDSN) != nil else {
      return false
    }
    if environment == .debug {
      return debugOverrideEnabled
    }
    return true
  }
}

/// Anonymized diagnostic state snapshot attached as Sentry tags (never contains PII or exact coordinates).
public struct CrashDiagnosticsContext: Equatable, Sendable {
  public let tags: [String: String]

  public init(state: ExplorerState) {
    var result: [String: String] = [
      "fractal.kind": state.activeFractal.rawValue,
      "fractal.zoom_bucket": Self.zoomBucket(forLog10Zoom: state.activeViewport.log10Zoom),
      "fractal.palette": state.palette.paletteID.rawValue,
      "fractal.coloring": state.palette.coloringMode.rawValue,
      "fractal.linked_julia": state.isMandelbrotToJuliaActive ? "true" : "false",
    ]
    if state.activeFractal == .chaos {
      result["chaos.preset"] = state.chaos.presetID.rawValue
      result["chaos.rules_count"] = "\(state.chaos.transforms.count)"
      result["chaos.editing_frames"] = state.isEditingChaosFrames ? "true" : "false"
    }
    self.tags = result
  }

  /// Coarsens arbitrary zoom depths into privacy-safe orders of magnitude (`1x`, `10^2x`, `10^15x`, ...).
  public static func zoomBucket(forLog10Zoom log10Zoom: Double) -> String {
    guard log10Zoom.isFinite else { return "1x" }
    let exp = Int(floor(max(0.0, log10Zoom)))
    if exp <= 0 {
      return "1x"
    }
    if exp < 10 {
      return "10^\(exp)x"
    }
    if exp < 100 {
      let bucket = (exp / 5) * 5
      return "10^\(bucket)x"
    }
    let bucket = (exp / 50) * 50
    return "10^\(bucket)x"
  }
}

/// Anonymized user action breadcrumb recorded on discrete UI transitions.
public struct CrashBreadcrumb: Equatable, Sendable {
  public let category: String
  public let message: String
  public let data: [String: String]

  public init(category: String = "explorer", message: String, data: [String: String] = [:]) {
    self.category = category
    self.message = message
    self.data = data
  }
}
