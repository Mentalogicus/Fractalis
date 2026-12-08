import SwiftUI

/// Exact 1-to-1 SwiftUI mirror of `documentation/specifications/design-system.md`,
/// layered on top of native iOS 27 and macOS 27 controls and Liquid Glass surfaces.
enum DesignTokens {
  enum Colors {
    static let background = Color("ColorBackground")
    static let surface = Color("ColorSurface")
    static let border = Color("ColorBorder")
    static let textPrimary = Color("ColorTextPrimary")
    static let textSecondary = Color("ColorTextSecondary")
    static let primary = Color("ColorPrimary")
    static let onPrimary = Color("ColorOnPrimary")
    static let primaryTint = Color("ColorPrimaryTint")
    static let error = Color("ColorError")
    static let onError = Color("ColorOnError")
    static let success = Color("ColorSuccess")
    static let onSuccess = Color("ColorOnSuccess")
  }

  enum Typography {
    static let title = Font.system(size: 24, weight: .semibold, design: .default)
    static let heading = Font.system(size: 17, weight: .semibold, design: .default)
    static let body = Font.system(size: 15, weight: .regular, design: .default)
    static let caption = Font.system(size: 13, weight: .regular, design: .default)
    static let numeric = Font.system(size: 13, weight: .medium, design: .monospaced)
  }

  enum Spacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
  }

  enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
  }
}

/// Native prominent action button styled with Fractalis's Nebula Violet tint.
struct PrimaryButton: View {
  let title: LocalizedStringKey
  let systemImage: String?
  let action: () -> Void

  init(_ title: LocalizedStringKey, systemImage: String? = nil, action: @escaping () -> Void) {
    self.title = title
    self.systemImage = systemImage
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Group {
        if let systemImage {
          Label(title, systemImage: systemImage)
            .labelStyle(.titleAndIcon)
        } else {
          Text(title)
        }
      }
      .font(DesignTokens.Typography.body.weight(.semibold))
      .foregroundStyle(DesignTokens.Colors.onPrimary)
      .frame(maxWidth: .infinity)
    }
    .buttonStyle(.borderedProminent)
    .controlSize(.large)
    .tint(DesignTokens.Colors.primary)
  }
}
