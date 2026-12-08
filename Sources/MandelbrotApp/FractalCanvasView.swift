import MandelbrotCore
import SwiftUI

/// Interactive canvas displaying the rendered Mandelbrot set and handling aspect-locked rectangle zooming.
struct FractalCanvasView: View {
    private static let minimumSelectionSide: CGFloat = 12

    @Bindable var viewModel: MandelbrotViewModel
    @Environment(\.displayScale) private var displayScale

    @State private var dragStart: CGPoint?
    @State private var dragCurrent: CGPoint?
    @State private var dragCancelled = false

    var body: some View {
        GeometryReader { geometry in
            let canvasSize = geometry.size
            let activeSelection = selectionRect(in: canvasSize)

            ZStack(alignment: .topLeading) {
                Color.black

                if let image = viewModel.renderedImage {
                    Image(decorative: image, scale: displayScale)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: canvasSize.width, height: canvasSize.height)
                }

                if let rect = activeSelection {
                    SelectionOverlay(rect: rect)
                }
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(in: canvasSize))
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    viewModel.updateHover(at: location)
                case .ended:
                    viewModel.updateHover(at: nil)
                }
            }
            .onAppear {
                viewModel.updateCanvasGeometry(size: canvasSize, displayScale: displayScale)
            }
            .onChange(of: canvasSize) { _, newSize in
                viewModel.updateCanvasGeometry(size: newSize, displayScale: displayScale)
            }
            .onChange(of: displayScale) { _, newScale in
                viewModel.updateCanvasGeometry(size: canvasSize, displayScale: newScale)
            }
            .focusable()
            .focusEffectDisabled()
            .onKeyPress(.escape) {
                guard dragStart != nil else { return .ignored }
                dragCancelled = true
                dragStart = nil
                dragCurrent = nil
                return .handled
            }
        }
    }

    private func selectionRect(in canvasSize: CGSize) -> CGRect? {
        guard !dragCancelled,
              let start = dragStart,
              let current = dragCurrent
        else {
            return nil
        }

        let rect = ComplexViewport.aspectLockedSelectionRect(
            from: start,
            to: current,
            in: canvasSize
        )
        return rect.width >= 2 && rect.height >= 2 ? rect : nil
    }

    private func dragGesture(in canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .local)
            .onChanged { value in
                if dragStart == nil && !dragCancelled {
                    dragStart = value.startLocation
                }
                if !dragCancelled {
                    dragCurrent = value.location
                }
            }
            .onEnded { value in
                defer {
                    dragStart = nil
                    dragCurrent = nil
                    dragCancelled = false
                }

                guard !dragCancelled, let start = dragStart else {
                    return
                }

                let rect = ComplexViewport.aspectLockedSelectionRect(
                    from: start,
                    to: value.location,
                    in: canvasSize
                )

                guard rect.width >= Self.minimumSelectionSide,
                      rect.height >= Self.minimumSelectionSide
                else {
                    return
                }

                viewModel.zoom(to: rect)
            }
    }
}

/// High-contrast selection rectangle overlay drawn while dragging to zoom.
private struct SelectionOverlay: View {
    let rect: CGRect

    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.14))
            .overlay(
                Rectangle()
                    .strokeBorder(Color.black.opacity(0.65), lineWidth: 3)
            )
            .overlay(
                Rectangle()
                    .strokeBorder(Color.white.opacity(0.95), lineWidth: 1.5)
            )
            .frame(width: rect.width, height: rect.height)
            .offset(x: rect.minX, y: rect.minY)
            .allowsHitTesting(false)
    }
}
