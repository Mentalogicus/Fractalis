import Foundation
import FractalisCore

extension ExplorerViewModel {
  var isCrashReportingConfigured: Bool {
    crashReporting.isConfigured
  }

  var isCrashReportingActive: Bool {
    crashReporting.isRunning
  }

  var showsDiagnosticTestControl: Bool {
    crashReporting.showsTestEventControl
  }

  var diagnosticEnvironmentBadge: String? {
    crashReporting.environment.displayBadge
  }

  func setCrashReportingEnabled(_ enabled: Bool) {
    apply(engine.setCrashReportingEnabled(enabled))
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(message: "Toggle crash reporting", data: ["enabled": enabled ? "true" : "false"])
    )
  }

  func sendDiagnosticTestEvent() {
    let sent = crashReporting.sendTestEvent(for: state)
    diagnosticTestBadgeState = sent ? .sent : .unavailable
    diagnosticBadgeTask?.cancel()
    diagnosticBadgeTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(2000))
      guard !Task.isCancelled else { return }
      self?.diagnosticTestBadgeState = .hidden
    }
  }

  func recordDiagnosticBreadcrumb(_ breadcrumb: CrashBreadcrumb) {
    crashReporting.recordBreadcrumb(breadcrumb)
  }
}
