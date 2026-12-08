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
      presetPicker
        .listRowInsets(
          EdgeInsets(top: DesignTokens.Spacing.sm, leading: 0, bottom: DesignTokens.Spacing.sm, trailing: 0))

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
          viewModel.randomizeChaosFractal()
        } label: {
          Label("Randomize fractal", systemImage: "dice")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .help("Randomize fractal")

        Button {
          viewModel.isChaosInfoSheetPresented = true
        } label: {
          Label("How Chaos Game works", systemImage: "info.circle")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .help("How Chaos Game works")

        Button {
          viewModel.resetChaosPreset()
        } label: {
          Label("Reset", systemImage: "arrow.counterclockwise")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .help("Reset preset")
      }
    }
  }

  private var presetPicker: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: DesignTokens.Spacing.sm) {
        ForEach(ChaosPreset.curated) { preset in
          let isActive = preset.id == chaos.presetID
          Button(preset.name) {
            viewModel.selectChaosPreset(preset.id)
          }
          .buttonStyle(.bordered)
          .buttonBorderShape(.capsule)
          .controlSize(.small)
          .tint(isActive ? DesignTokens.Colors.primary : .secondary)
          .fontWeight(isActive ? .semibold : .regular)
        }
      }
      .padding(.horizontal, DesignTokens.Spacing.md)
    }
  }
}

struct ChaosTransformSection: View {
  let viewModel: ExplorerViewModel

  @State private var isRawMatrixExpanded = false

  private var chaos: ChaosSettings { viewModel.state.chaos }
  private var selectedIndex: Int { chaos.selectedTransformIndex }
  private var selectedRule: AffineTransform2D { chaos.selectedTransform }
  private var normalizedProbs: [Double] { chaos.normalizedProbabilities }

  var body: some View {
    Section {
      rulePillsRow
        .listRowInsets(
          EdgeInsets(top: DesignTokens.Spacing.sm, leading: 0, bottom: DesignTokens.Spacing.sm, trailing: 0))

      geometricSliders

      DisclosureGroup("Raw Matrix (a–f)", isExpanded: $isRawMatrixExpanded) {
        rawMatrixSliders
      }
      .tint(DesignTokens.Colors.primary)
    } header: {
      HStack {
        Text("Transforms")
        Spacer()
        Text("f\(selectedIndex + 1) · \(selectedRule.name)")
          .font(DesignTokens.Typography.caption)
          .foregroundStyle(ChaosRuleColors.color(for: selectedIndex))
          .textCase(nil)
      }
    }
  }

  private var rulePillsRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: DesignTokens.Spacing.xs + 2) {
        ForEach(Array(chaos.transforms.enumerated()), id: \.element.id) { item in
          let index = item.offset
          let isSelected = index == selectedIndex
          let prob = normalizedProbs.indices.contains(index) ? normalizedProbs[index] : 0.0
          let pct = Int((prob * 100.0).rounded())
          let accent = ChaosRuleColors.color(for: index)
          Button {
            viewModel.selectChaosTransform(at: index, pulseHighlight: true)
          } label: {
            HStack(spacing: 5) {
              Circle()
                .fill(accent)
                .frame(width: 7, height: 7)
              Text("f\(index + 1) \(pct)%")
                .font(DesignTokens.Typography.numeric)
                .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
              Capsule(style: .continuous)
                .fill(isSelected ? accent.opacity(0.24) : DesignTokens.Colors.background.opacity(0.55))
            )
            .overlay(
              Capsule(style: .continuous)
                .stroke(isSelected ? accent : DesignTokens.Colors.border, lineWidth: isSelected ? 1.5 : 1)
            )
          }
          .buttonStyle(.plain)
        }

        Button {
          viewModel.addChaosTransform()
        } label: {
          Image(systemName: "plus")
            .font(.caption.weight(.bold))
            .frame(width: 26, height: 26)
            .background(Circle().fill(DesignTokens.Colors.background.opacity(0.6)))
        }
        .buttonStyle(.plain)
        .disabled(!chaos.canAddTransform)
        .opacity(chaos.canAddTransform ? 1 : 0.35)
        .accessibilityLabel("Add transform")

        Button {
          viewModel.removeSelectedChaosTransform()
        } label: {
          Image(systemName: "minus")
            .font(.caption.weight(.bold))
            .frame(width: 26, height: 26)
            .background(Circle().fill(DesignTokens.Colors.background.opacity(0.6)))
        }
        .buttonStyle(.plain)
        .disabled(!chaos.canRemoveTransform)
        .opacity(chaos.canRemoveTransform ? 1 : 0.35)
        .accessibilityLabel("Remove selected transform")
      }
      .padding(.horizontal, DesignTokens.Spacing.md)
    }
  }

  @ViewBuilder
  private var geometricSliders: some View {
    let geo = selectedRule.decomposedGeometry
    let normPct = (normalizedProbs.indices.contains(selectedIndex) ? normalizedProbs[selectedIndex] : 0.0) * 100.0

    ParameterSlider(
      title: "Probability (p)",
      formattedValue: String(format: "%.1f%%", normPct),
      value: ruleBinding(get: { $0.weight }, set: { rule, val in rule.weight = val }),
      range: AffineTransform2D.weightRange,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )

    ParameterSlider(
      title: "Scale X",
      formattedValue: String(format: "%.2f", geo.scaleX),
      value: geoBinding(get: { $0.scaleX }, set: { geo, val in geo.scaleX = val }),
      range: -1.15...1.15,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )

    ParameterSlider(
      title: "Scale Y",
      formattedValue: String(format: "%.2f", geo.scaleY),
      value: geoBinding(get: { $0.scaleY }, set: { geo, val in geo.scaleY = val }),
      range: -1.15...1.15,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )

    ParameterSlider(
      title: "Rotation",
      formattedValue: String(format: "%.0f°", geo.rotationDegrees),
      value: geoBinding(get: { $0.rotationDegrees }, set: { geo, val in geo.rotationDegrees = val }),
      range: -180.0...180.0,
      step: 1.0,
      onEditingChanged: commitCurrentRule
    )

    ParameterSlider(
      title: "Shear",
      formattedValue: String(format: "%.2f", geo.shear),
      value: geoBinding(get: { $0.shear }, set: { geo, val in geo.shear = val }),
      range: -1.50...1.50,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )

    ParameterSlider(
      title: "Shift X",
      formattedValue: String(format: "%.2f", selectedRule.e),
      value: ruleBinding(get: { $0.e }, set: { rule, val in rule.e = val }),
      range: -6.0...6.0,
      step: 0.02,
      onEditingChanged: commitCurrentRule
    )

    ParameterSlider(
      title: "Shift Y",
      formattedValue: String(format: "%.2f", selectedRule.f),
      value: ruleBinding(get: { $0.f }, set: { rule, val in rule.f = val }),
      range: -6.0...6.0,
      step: 0.02,
      onEditingChanged: commitCurrentRule
    )
  }

  @ViewBuilder
  private var rawMatrixSliders: some View {
    ParameterSlider(
      title: "a",
      formattedValue: String(format: "%.2f", selectedRule.a),
      value: ruleBinding(get: { $0.a }, set: { $0.a = $1 }),
      range: AffineTransform2D.linearRange,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )
    ParameterSlider(
      title: "b",
      formattedValue: String(format: "%.2f", selectedRule.b),
      value: ruleBinding(get: { $0.b }, set: { $0.b = $1 }),
      range: AffineTransform2D.linearRange,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )
    ParameterSlider(
      title: "c",
      formattedValue: String(format: "%.2f", selectedRule.c),
      value: ruleBinding(get: { $0.c }, set: { $0.c = $1 }),
      range: AffineTransform2D.linearRange,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )
    ParameterSlider(
      title: "d",
      formattedValue: String(format: "%.2f", selectedRule.d),
      value: ruleBinding(get: { $0.d }, set: { $0.d = $1 }),
      range: AffineTransform2D.linearRange,
      step: 0.01,
      onEditingChanged: commitCurrentRule
    )
  }

  private func ruleBinding(
    get: @escaping (AffineTransform2D) -> Double,
    set: @escaping (inout AffineTransform2D, Double) -> Void
  ) -> Binding<Double> {
    Binding(
      get: { get(viewModel.state.chaos.selectedTransform) },
      set: { newValue in
        var updated = viewModel.state.chaos.selectedTransform
        set(&updated, newValue)
        viewModel.updateChaosTransform(
          at: viewModel.state.chaos.selectedTransformIndex,
          transform: updated,
          isEditing: true
        )
      }
    )
  }

  private func geoBinding(
    get: @escaping (AffineGeometry2D) -> Double,
    set: @escaping (inout AffineGeometry2D, Double) -> Void
  ) -> Binding<Double> {
    Binding(
      get: { get(viewModel.state.chaos.selectedTransform.decomposedGeometry) },
      set: { newValue in
        let current = viewModel.state.chaos.selectedTransform
        var geo = current.decomposedGeometry
        set(&geo, newValue)
        let updated = current.applying(geometry: geo)
        viewModel.updateChaosTransform(
          at: viewModel.state.chaos.selectedTransformIndex,
          transform: updated,
          isEditing: true
        )
      }
    )
  }

  private func commitCurrentRule(_ isEditing: Bool) {
    viewModel.updateChaosTransform(
      at: viewModel.state.chaos.selectedTransformIndex,
      transform: viewModel.state.chaos.selectedTransform,
      isEditing: isEditing
    )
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
              1. Tap Edit Frames on the floating Chaos bar to reveal the coloured copy boxes directly on the canvas.
              2. Drag any box to move it, drag the filled dot (●) to resize, the amber diamond (◆) to shear, or the \
              open circle (○) to rotate.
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
