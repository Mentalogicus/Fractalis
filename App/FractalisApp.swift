import SwiftUI

@main
struct FractalisApp: App {
  @State private var viewModel = ExplorerViewModel()
  @Environment(\.scenePhase) private var scenePhase

  var body: some Scene {
    WindowGroup {
      ExplorerScreen(viewModel: viewModel)
        #if os(macOS)
          .frame(minWidth: 640, minHeight: 420)
        #endif
        .onChange(of: scenePhase) { _, newPhase in
          if newPhase == .inactive || newPhase == .background {
            viewModel.persistState()
          }
        }
    }
    #if os(macOS)
      .windowStyle(.titleBar)
      .windowToolbarStyle(.unified)
      .commands {
        CommandGroup(replacing: .undoRedo) {
          Button("Step Back") {
            viewModel.stepBack()
          }
          .keyboardShortcut("z", modifiers: .command)
          .disabled(!viewModel.state.canStepBack)
        }

        CommandMenu("View") {
          Button("Zoom In") {
            viewModel.keyboardZoom(zoomIn: true)
          }
          .keyboardShortcut("=", modifiers: [])

          Button("Zoom In") {
            viewModel.keyboardZoom(zoomIn: true)
          }
          .keyboardShortcut("+", modifiers: [])

          Button("Zoom Out") {
            viewModel.keyboardZoom(zoomIn: false)
          }
          .keyboardShortcut("-", modifiers: [])

          Button("Reset View") {
            viewModel.resetView()
          }
          .keyboardShortcut("0", modifiers: [])

          Divider()

          Button("Toggle Controls") {
            viewModel.toggleControls()
          }
          .keyboardShortcut("i", modifiers: .command)

          Button("Colour Palettes") {
            viewModel.togglePaletteBar()
          }
          .keyboardShortcut("p", modifiers: [])

          Button(viewModel.state.isCyclingPalette ? "Pause Colour Cycling" : "Cycle Colours") {
            viewModel.togglePaletteCycling()
          }
          .keyboardShortcut(.space, modifiers: [])

          Button("Pure Canvas") {
            viewModel.togglePureCanvas()
          }
          .keyboardShortcut("h", modifiers: [])
        }
      }
    #endif
  }
}
