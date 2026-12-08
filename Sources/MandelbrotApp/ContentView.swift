import MandelbrotCore
import SwiftUI

/// Main window layout containing the fractal canvas, native toolbar, and subtle status bar.
struct ContentView: View {
    @Bindable var viewModel: MandelbrotViewModel

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                FractalCanvasView(viewModel: viewModel)

                if let message = viewModel.transientMessage {
                    Text(message)
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(radius: 4)
                        .padding(.top, 12)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            Divider()

            StatusBarView(viewModel: viewModel)
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.transientMessage)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    viewModel.goBack()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .disabled(!viewModel.canGoBack)
                .help("Zoom Back (⌘[)")

                Button {
                    viewModel.goForward()
                } label: {
                    Label("Forward", systemImage: "chevron.right")
                }
                .disabled(!viewModel.canGoForward)
                .help("Zoom Forward (⌘])")

                Button {
                    viewModel.resetView()
                } label: {
                    Label("Reset View", systemImage: "arrow.counterclockwise")
                }
                .disabled(viewModel.currentViewport == .initial)
                .help("Reset View (⌘0)")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Picker("Palette", selection: $viewModel.palette) {
                    ForEach(ColorPalette.allCases) { palette in
                        Text(palette.displayName).tag(palette)
                    }
                }
                .pickerStyle(.menu)
                .help("Color Palette (⌘P to cycle)")

                Picker("Iterations", selection: $viewModel.iterationMode) {
                    ForEach(IterationMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .help("Maximum Iterations")

                Button {
                    viewModel.exportPNG()
                } label: {
                    Label("Export PNG", systemImage: "square.and.arrow.up")
                }
                .disabled(viewModel.renderedImage == nil)
                .help("Export Image as PNG (⌘E)")
            }
        }
    }
}

/// Compact bottom bar showing zoom level, live coordinates, iteration budget, and render activity.
private struct StatusBarView: View {
    let viewModel: MandelbrotViewModel

    var body: some View {
        HStack(spacing: 16) {
            Label(viewModel.formattedZoomFactor, systemImage: "magnifyingglass")
                .font(.caption.monospacedDigit())

            Divider()
                .frame(height: 12)

            Text(coordinateText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            if viewModel.isAtPrecisionLimit {
                Label("Precision Limit", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Group {
                if viewModel.isRendering {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.75)
                } else {
                    Color.clear
                }
            }
            .frame(width: 16, height: 16)

            Text("\(viewModel.activeMaxIterations) iter")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(.bar)
    }

    private var coordinateText: String {
        let span = viewModel.currentViewport.realSpan
        if let hover = viewModel.hoverCoordinate {
            return "c = \(hover.formatted(forSpan: span))"
        }
        return "Center: \(viewModel.currentViewport.center.formatted(forSpan: span))"
    }
}
