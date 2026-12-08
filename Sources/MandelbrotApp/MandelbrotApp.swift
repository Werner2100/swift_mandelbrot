import AppKit
import SwiftUI

/// Ensures the SwiftPM executable activates as a standard foreground macOS application.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

/// Entry point for Mandelbrot Explorer.
@main
struct MandelbrotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = MandelbrotViewModel()

    var body: some Scene {
        WindowGroup("Mandelbrot Explorer") {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 640, minHeight: 460)
        }
        .defaultSize(width: 1120, height: 760)
        .commands {
            CommandGroup(after: .saveItem) {
                Button("Export Image…") {
                    viewModel.exportPNG()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.renderedImage == nil)
            }

            CommandGroup(before: .toolbar) {
                Button("Reset View") {
                    viewModel.resetView()
                }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(viewModel.currentViewport == .initial)

                Divider()

                Button("Zoom Back") {
                    viewModel.goBack()
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!viewModel.canGoBack)

                Button("Zoom Forward") {
                    viewModel.goForward()
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!viewModel.canGoForward)

                Divider()

                Button("Next Palette") {
                    viewModel.cyclePalette()
                }
                .keyboardShortcut("p", modifiers: .command)

                Divider()
            }
        }
    }
}
