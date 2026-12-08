import FractalisCore
import SwiftUI

enum DiagnosticTestBadgeState: Equatable {
  case hidden
  case sent
  case unavailable
}

struct DiagnosticsSection: View {
  let viewModel: ExplorerViewModel

  private var crashReportingBinding: Binding<Bool> {
    Binding(
      get: { viewModel.state.isCrashReportingEnabled },
      set: { viewModel.setCrashReportingEnabled($0) }
    )
  }

  var body: some View {
    Section {
      Toggle("Share crash reports", isOn: crashReportingBinding)
        .tint(DesignTokens.Colors.primary)

      if viewModel.showsDiagnosticTestControl {
        testEventRow
      }
    } header: {
      HStack(spacing: DesignTokens.Spacing.sm) {
        Text("Diagnostics")
        Spacer()
        if let badge = viewModel.diagnosticEnvironmentBadge {
          Text(badge)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .padding(.horizontal, DesignTokens.Spacing.sm)
            .padding(.vertical, 2)
            .background(
              Capsule(style: .continuous)
                .fill(DesignTokens.Colors.primaryTint.opacity(0.65))
            )
            .textCase(nil)
        }
      }
    } footer: {
      Text("\(appVersionLabel) · Anonymous crash logs and fractal mode only. Never includes personal data.")
        .font(DesignTokens.Typography.caption)
        .foregroundStyle(.secondary)
    }
  }

  private var appVersionLabel: String {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    return "v\(version) (\(build))"
  }

  private var testEventRow: some View {
    let canSend = viewModel.isCrashReportingActive
    return Button {
      viewModel.sendDiagnosticTestEvent()
    } label: {
      HStack {
        Label("Send test event", systemImage: "paperplane")
          .foregroundStyle(canSend ? DesignTokens.Colors.primary : DesignTokens.Colors.textSecondary)
        Spacer()
        testEventStatusView
      }
    }
    .disabled(!canSend)
    .animation(.easeInOut(duration: 0.15), value: viewModel.diagnosticTestBadgeState)
  }

  @ViewBuilder
  private var testEventStatusView: some View {
    if !viewModel.isCrashReportingConfigured {
      Text("Not configured")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .padding(.horizontal, DesignTokens.Spacing.sm)
        .padding(.vertical, 2)
        .background(
          Capsule(style: .continuous)
            .fill(DesignTokens.Colors.primaryTint.opacity(0.55))
        )
    } else {
      switch viewModel.diagnosticTestBadgeState {
      case .hidden:
        EmptyView()
      case .sent:
        diagnosticBadge(title: "Sent", systemImage: "checkmark", isError: false)
      case .unavailable:
        diagnosticBadge(title: "Unavailable", systemImage: nil, isError: true)
      }
    }
  }

  private func diagnosticBadge(title: LocalizedStringKey, systemImage: String?, isError: Bool) -> some View {
    HStack(spacing: DesignTokens.Spacing.xs) {
      if let systemImage {
        Image(systemName: systemImage)
          .font(.caption2.weight(.bold))
      }
      Text(title)
        .font(.caption2.weight(.semibold))
    }
    .foregroundStyle(isError ? DesignTokens.Colors.onError : DesignTokens.Colors.onSuccess)
    .padding(.horizontal, DesignTokens.Spacing.sm)
    .padding(.vertical, 2)
    .background(
      Capsule(style: .continuous)
        .fill(isError ? DesignTokens.Colors.error : DesignTokens.Colors.success)
    )
  }
}
