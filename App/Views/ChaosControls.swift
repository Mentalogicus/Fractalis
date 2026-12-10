import FractalisCore
import SwiftUI

struct ChaosPresetSection: View {
  let viewModel: ExplorerViewModel

  private var chaos: ChaosSettings { viewModel.state.chaos }

  private var coloringModeBinding: Binding<ChaosColoringMode> {
    Binding(
      get: { viewModel.state.chaos.coloringMode },
      set: { viewModel.setChaosColoringMode($0) }
    )
  }

  private var budgetBinding: Binding<Double> {
    Binding(
      get: { Double(viewModel.state.chaos.pointBudget) },
      set: { viewModel.setChaosPointBudget(Int($0.rounded()), isEditing: true) }
    )
  }

  var body: some View {
    Section {
      Picker("Colouring", selection: coloringModeBinding) {
        ForEach(ChaosColoringMode.allCases, id: \.self) { mode in
          Text(mode.displayName).tag(mode)
        }
      }
      .pickerStyle(.segmented)

      ParameterSlider(
        title: "Point budget",
        formattedValue: ChaosSettings.formatPointCount(chaos.pointBudget),
        value: budgetBinding,
        range: Double(ChaosSettings.pointBudgetRange.lowerBound)...Double(ChaosSettings.pointBudgetRange.upperBound),
        step: 50_000,
        onEditingChanged: { editing in
          viewModel.setChaosPointBudget(viewModel.state.chaos.pointBudget, isEditing: editing)
        }
      )
    } header: {
      HStack(spacing: DesignTokens.Spacing.sm) {
        Text("Chaos Game")
        Spacer()

        Button {
          viewModel.isChaosInfoSheetPresented = true
        } label: {
          Label("How Chaos Game works", systemImage: "info.circle")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .help("How Chaos Game works")

        Button("Reset") {
          viewModel.resetChaosPreset()
        }
        .font(DesignTokens.Typography.caption.weight(.semibold))
        .textCase(nil)
        .buttonStyle(.borderless)
        .help("Reset preset")
      }
    }
  }
}

struct ChaosInfoSheet: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
          infoCard(
            title: "The Photocopy Machine",
            icon: "square.on.square.dashed",
            bodyText: """
              Imagine a magical photocopy machine with several lenses (f₁, f₂, f₃…). Each lens shrinks, rotates, \
              shears, and shifts the entire picture into one smaller box inside the dashed frame. Feed the output \
              back into the machine over and over, and every copy contains tiny copies of every other copy — \
              converging to one unique fractal shape.
              """
          )

          infoCard(
            title: "Build Your Own in 3 Steps",
            icon: "hand.draw",
            bodyText: """
              1. Tap the pencil button (✏️) on the Chaos bar to reveal the coloured copy boxes directly on the canvas.
              2. Drag any box to move it, drag the filled dot (●) to resize, the amber diamond (◆) to shear, the \
              open circle (○) to rotate, and scrub the floating probability pill to adjust its weight.
              3. Use + and − to add or remove rules (2–8), or tap the dice button (🎲) to invent a fresh \
              fractal instantly.
              """
          )

          infoCard(
            title: "How the Chaos Game Draws It",
            icon: "function",
            bodyText: """
              Fractalis runs thousands of parallel GPU walkers at once. Starting from a point (x, y), each step picks \
              one rule fᵢ at random using its probability weight pᵢ and applies:

                x' = a·x + b·y + e
                y' = c·x + d·y + f

              Because every rule maps the entire fractal onto itself, moving even a single box ripples recursively \
              through every scale of the image. Keeping each copy smaller than the whole frame ensures the points \
              always stay bounded and crystallize cleanly.
              """
          )
        }
        .padding(DesignTokens.Spacing.md)
      }
      .background(DesignTokens.Colors.background.ignoresSafeArea())
      .navigationTitle("How Chaos Game Works")
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
    .tint(DesignTokens.Colors.primary)
  }

  private func infoCard(title: String, icon: String, bodyText: String) -> some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
      Label(title, systemImage: icon)
        .font(DesignTokens.Typography.heading)
        .foregroundStyle(DesignTokens.Colors.primary)

      Text(bodyText)
        .font(DesignTokens.Typography.body)
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(DesignTokens.Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
        .fill(DesignTokens.Colors.surface)
        .overlay(
          RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
            .stroke(DesignTokens.Colors.border, lineWidth: 1)
        )
    )
  }
}
