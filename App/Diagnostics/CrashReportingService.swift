import Foundation
import FractalisCore
import Observation
import Sentry
import StoreKit

/// Thin `@MainActor` wrapper around `SentrySDK` enforcing Fractalis's zero-PII,
/// build-time DSN, and user opt-out rules across iOS and macOS.
@MainActor
@Observable
final class CrashReportingService {
  private(set) var environment: CrashEnvironment
  private let rawDSN: String?
  private let debugOverrideEnabled: Bool
  private(set) var isRunning = false
  private var lastSyncedTags: [String: String] = [:]
  private var hasRefreshedAppTransaction = false

  init(
    bundle: Bundle = .main,
    processInfo: ProcessInfo = .processInfo
  ) {
    self.environment = Self.detectEnvironment(bundle: bundle)
    self.rawDSN = bundle.object(forInfoDictionaryKey: "FractalisSentryDSN") as? String
    self.debugOverrideEnabled = processInfo.environment["FRACTALIS_ENABLE_SENTRY_IN_DEBUG"] == "1"
  }

  var isConfigured: Bool {
    CrashReportingActivationPolicy.normalizedDSN(rawDSN) != nil
  }

  var showsTestEventControl: Bool {
    environment.showsTestEventControl
  }

  func apply(state: ExplorerState) {
    let shouldRun = CrashReportingActivationPolicy.shouldEnable(
      rawDSN: rawDSN,
      isUserEnabled: state.isCrashReportingEnabled,
      environment: environment,
      debugOverrideEnabled: debugOverrideEnabled
    )

    if shouldRun && !isRunning {
      startSDK()
    } else if !shouldRun && isRunning {
      stopSDK()
    }

    if isRunning {
      syncTags(from: state)
    }

    refreshStoreKitEnvironmentIfNeeded(for: state)
  }

  private func refreshStoreKitEnvironmentIfNeeded(for state: ExplorerState) {
    #if !DEBUG
      guard !hasRefreshedAppTransaction, environment != .testflight else { return }
      hasRefreshedAppTransaction = true
      Task { @MainActor [weak self] in
        guard let self else { return }
        guard let verification = try? await AppTransaction.shared else { return }
        let appEnv = verification.unsafePayloadValue.environment
        let detected: CrashEnvironment = appEnv == .production ? .production : .testflight
        guard detected != self.environment else { return }
        self.environment = detected
        if self.isRunning {
          self.stopSDK()
          self.apply(state: state)
        }
      }
    #endif
  }

  func recordBreadcrumb(_ breadcrumb: CrashBreadcrumb) {
    guard isRunning else { return }
    let crumb = Breadcrumb(level: .info, category: breadcrumb.category)
    crumb.message = breadcrumb.message
    for (key, value) in breadcrumb.data {
      crumb.setData(value: value, key: key)
    }
    SentrySDK.addBreadcrumb(crumb)
  }

  @discardableResult
  func sendTestEvent(for state: ExplorerState) -> Bool {
    guard isRunning else { return false }
    syncTags(from: state)
    recordBreadcrumb(CrashBreadcrumb(message: "Send test diagnostic event"))
    SentrySDK.capture(message: "Fractalis test diagnostic event")
    Task.detached(priority: .utility) {
      SentrySDK.flush(timeout: 2.0)
    }
    return true
  }

  private func startSDK() {
    guard let dsn = CrashReportingActivationPolicy.normalizedDSN(rawDSN) else { return }
    let envName = environment.rawValue
    SentrySDK.start { options in
      options.dsn = dsn
      options.environment = envName
      options.sendDefaultPii = false
      options.tracesSampleRate = nil
      options.enableAppHangTracking = true
      options.appHangTimeoutInterval = 2.0
      options.enableWatchdogTerminationTracking = true
      options.enableAutoBreadcrumbTracking = false
      options.maxBreadcrumbs = 50
    }
    isRunning = true
    lastSyncedTags = [:]
  }

  private func stopSDK() {
    SentrySDK.close()
    isRunning = false
    lastSyncedTags = [:]
  }

  private func syncTags(from state: ExplorerState) {
    let nextTags = CrashDiagnosticsContext(state: state).tags
    guard nextTags != lastSyncedTags else { return }
    let previousKeys = Set(lastSyncedTags.keys)
    let nextKeys = Set(nextTags.keys)
    SentrySDK.configureScope { scope in
      for removedKey in previousKeys.subtracting(nextKeys) {
        scope.removeTag(key: removedKey)
      }
      for (key, value) in nextTags {
        scope.setTag(value: value, key: key)
      }
    }
    lastSyncedTags = nextTags
  }

  private static func detectEnvironment(bundle: Bundle) -> CrashEnvironment {
    #if DEBUG
      return .debug
    #else
      let configured = bundle.object(forInfoDictionaryKey: "FractalisSentryEnvironment") as? String
      if configured?.lowercased() == "testflight" {
        return .testflight
      }
      #if os(iOS)
        if bundle.path(forResource: "embedded", ofType: "mobileprovision") != nil {
          return .testflight
        }
      #else
        let profileURL = bundle.bundleURL.appendingPathComponent("Contents/embedded.provisionprofile")
        if FileManager.default.fileExists(atPath: profileURL.path) {
          return .testflight
        }
      #endif
      return .production
    #endif
  }
}
