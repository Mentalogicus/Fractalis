import SwiftUI

/// Exact 1-to-1 SwiftUI mirror of `documentation/specifications/design-system.md`.
/// Every view in Fractalis uses these named tokens — never raw colours, font sizes, or spacings.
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

  enum Ergonomics {
    #if os(iOS)
      static let minTouchTarget: CGFloat = 44
    #else
      static let minTouchTarget: CGFloat = 32
    #endif
  }
}

struct GlassSurfaceModifier: ViewModifier {
  let cornerRadius: CGFloat

  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(.ultraThinMaterial)
          .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
              .fill(DesignTokens.Colors.surface.opacity(0.84))
          )
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(DesignTokens.Colors.border, lineWidth: 1)
      )
  }
}

extension View {
  func fractalisGlassSurface(cornerRadius: CGFloat = DesignTokens.Radius.md) -> some View {
    modifier(GlassSurfaceModifier(cornerRadius: cornerRadius))
  }
}

/// Named primary button component matching `design-system.md` and `tokens.css`.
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
      HStack(spacing: DesignTokens.Spacing.sm) {
        if let systemImage {
          Image(systemName: systemImage)
            .font(DesignTokens.Typography.body)
        }
        Text(title)
          .font(DesignTokens.Typography.body.weight(.medium))
          .lineLimit(1)
      }
      .foregroundStyle(DesignTokens.Colors.onPrimary)
      .frame(maxWidth: .infinity, minHeight: DesignTokens.Ergonomics.minTouchTarget)
      .padding(.horizontal, DesignTokens.Spacing.md)
      .background(
        RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
          .fill(DesignTokens.Colors.primary)
      )
    }
    .buttonStyle(.plain)
  }
}
