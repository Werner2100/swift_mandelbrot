import AppKit
import CoreGraphics
import Foundation
import ImageIO
import MandelbrotCore
import Observation
import OSLog
import UniformTypeIdentifiers

/// Controls how the maximum escape-time iteration count is chosen.
enum IterationMode: String, CaseIterable, Identifiable, Sendable {
    case auto
    case fixed250
    case fixed500
    case fixed1000
    case fixed2000
    case fixed4000

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: "Auto"
        case .fixed250: "250"
        case .fixed500: "500"
        case .fixed1000: "1,000"
        case .fixed2000: "2,000"
        case .fixed4000: "4,000"
        }
    }

    func maxIterations(for viewport: ComplexViewport) -> Int {
        switch self {
        case .auto: viewport.recommendedMaxIterations
        case .fixed250: 250
        case .fixed500: 500
        case .fixed1000: 1_000
        case .fixed2000: 2_000
        case .fixed4000: 4_000
        }
    }
}

/// Errors that can occur when exporting the rendered fractal image.
enum ExportError: Error, LocalizedError {
    case noRenderedImage
    case destinationCreationFailed
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .noRenderedImage:
            "There is no rendered image available to export."
        case .destinationCreationFailed:
            "Could not create a PNG destination at the selected location."
        case .writeFailed:
            "Failed to write the PNG image to disk."
        }
    }
}

/// Main-actor observable state and render coordinator for the Mandelbrot Explorer window.
@MainActor
@Observable
final class MandelbrotViewModel {
    private enum DefaultsKey {
        static let palette = "mandelbrot.selectedPalette"
        static let iterationMode = "mandelbrot.iterationMode"
    }

    private let logger = Logger(subsystem: "com.mandelbrot.explorer", category: "ViewModel")
    private let renderer = MandelbrotRenderer()
    private let defaults: UserDefaults

    /// Rendered fractal image currently shown on the canvas.
    private(set) var renderedImage: CGImage?

    /// Whether a render pass is currently in flight.
    private(set) var isRendering = false

    /// Non-blocking status banner message (e.g., export confirmation or error).
    private(set) var transientMessage: String?

    /// Live complex coordinate under the user's pointer, if hovering over the canvas.
    var hoverCoordinate: ComplexPoint?

    /// Selected color palette, persisted in `UserDefaults`.
    var palette: ColorPalette {
        didSet {
            guard palette != oldValue else { return }
            defaults.set(palette.rawValue, forKey: DefaultsKey.palette)
            scheduleRender(debounceNanoseconds: 0)
        }
    }

    /// Selected iteration mode, persisted in `UserDefaults`.
    var iterationMode: IterationMode {
        didSet {
            guard iterationMode != oldValue else { return }
            defaults.set(iterationMode.rawValue, forKey: DefaultsKey.iterationMode)
            scheduleRender(debounceNanoseconds: 0)
        }
    }

    private var history: [ComplexViewport] = [.initial]
    private var historyIndex = 0
    private var canvasSize: CGSize = .zero
    private var displayScale: CGFloat = 2.0
    private var renderTask: Task<Void, Never>?
    private var messageClearTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let savedPalette = defaults.string(forKey: DefaultsKey.palette),
           let parsedPalette = ColorPalette(rawValue: savedPalette)
        {
            self.palette = parsedPalette
        } else {
            self.palette = .electricSunset
        }

        if let savedMode = defaults.string(forKey: DefaultsKey.iterationMode),
           let parsedMode = IterationMode(rawValue: savedMode)
        {
            self.iterationMode = parsedMode
        } else {
            self.iterationMode = .auto
        }
    }

    /// The currently active complex-plane viewport.
    var currentViewport: ComplexViewport {
        history[historyIndex]
    }

    /// Effective iteration count for the current viewport and iteration mode.
    var activeMaxIterations: Int {
        iterationMode.maxIterations(for: currentViewport)
    }

    /// Whether navigating back in zoom history is available.
    var canGoBack: Bool {
        historyIndex > 0
    }

    /// Whether navigating forward in zoom history is available.
    var canGoForward: Bool {
        historyIndex < history.count - 1
    }

    /// Whether the current viewport has reached IEEE-754 `Double` precision limits.
    var isAtPrecisionLimit: Bool {
        !currentViewport.canZoomFurther
    }

    /// Human-readable magnification string (e.g., `1.0×`, `4.25 × 10⁴×`).
    var formattedZoomFactor: String {
        let zoom = currentViewport.zoomFactor
        if zoom < 1_000 {
            return String(format: "%.1f×", zoom)
        }
        let exponent = Int(floor(log10(zoom)))
        let mantissa = zoom / pow(10.0, Double(exponent))
        return String(format: "%.2f × 10^%d×", mantissa, exponent)
    }

    /// Updates the canvas geometry and triggers a debounced re-render when dimensions change.
    func updateCanvasGeometry(size: CGSize, displayScale: CGFloat) {
        let roundedSize = CGSize(width: size.width.rounded(), height: size.height.rounded())
        guard roundedSize.width > 0, roundedSize.height > 0 else { return }

        let sizeChanged = roundedSize != canvasSize || displayScale != self.displayScale
        guard sizeChanged else { return }

        let isFirstLayout = canvasSize == .zero
        canvasSize = roundedSize
        self.displayScale = max(1.0, displayScale)

        scheduleRender(debounceNanoseconds: isFirstLayout ? 0 : 120_000_000)
    }

    /// Updates the live cursor complex coordinate based on a canvas-space point.
    func updateHover(at point: CGPoint?) {
        guard let point, canvasSize.width > 0, canvasSize.height > 0 else {
            hoverCoordinate = nil
            return
        }
        hoverCoordinate = currentViewport.complexPoint(at: point, in: canvasSize)
    }

    /// Zooms into the given canvas-space selection rectangle.
    func zoom(to selectionRect: CGRect) {
        guard currentViewport.canZoomFurther else {
            showTransientMessage("Maximum double-precision zoom reached.")
            return
        }

        guard let nextViewport = currentViewport.zoomed(to: selectionRect, in: canvasSize) else {
            return
        }

        if historyIndex < history.count - 1 {
            history.removeSubrange((historyIndex + 1)...)
        }
        history.append(nextViewport)
        historyIndex = history.count - 1
        hoverCoordinate = nil

        scheduleRender(debounceNanoseconds: 0)
    }

    /// Navigates back to the previous viewport in history.
    func goBack() {
        guard canGoBack else { return }
        historyIndex -= 1
        scheduleRender(debounceNanoseconds: 0)
    }

    /// Navigates forward to the next viewport in history.
    func goForward() {
        guard canGoForward else { return }
        historyIndex += 1
        scheduleRender(debounceNanoseconds: 0)
    }

    /// Resets the viewport to the full Mandelbrot set overview.
    func resetView() {
        guard currentViewport != .initial else { return }
        if historyIndex < history.count - 1 {
            history.removeSubrange((historyIndex + 1)...)
        }
        history.append(.initial)
        historyIndex = history.count - 1
        scheduleRender(debounceNanoseconds: 0)
    }

    /// Cycles to the next color palette.
    func cyclePalette() {
        palette = palette.next
    }

    /// Presents a standard macOS save panel and writes the currently rendered image as a PNG.
    func exportPNG() {
        guard let image = renderedImage else {
            showTransientMessage(ExportError.noRenderedImage.localizedDescription)
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "mandelbrot-\(Int(currentViewport.zoomFactor.rounded()))x.png"
        panel.title = "Export Mandelbrot Image"
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        do {
            try writePNG(image, to: url)
            logger.info("Exported PNG to \(url.lastPathComponent, privacy: .public)")
            showTransientMessage("Saved \(url.lastPathComponent)")
        } catch {
            logger.error("PNG export failed: \(error.localizedDescription, privacy: .public)")
            showTransientMessage(error.localizedDescription)
        }
    }

    // MARK: - Private Helpers

    private func scheduleRender(debounceNanoseconds: UInt64) {
        renderTask?.cancel()

        guard canvasSize.width > 0, canvasSize.height > 0 else { return }

        let viewport = currentViewport
        let palette = palette
        let maxIterations = activeMaxIterations
        let fullWidth = max(1, Int((canvasSize.width * displayScale).rounded()))
        let fullHeight = max(1, Int((canvasSize.height * displayScale).rounded()))
        let renderer = renderer

        isRendering = true

        renderTask = Task { [weak self] in
            do {
                if debounceNanoseconds > 0 {
                    try await Task.sleep(nanoseconds: debounceNanoseconds)
                }

                // Fast low-resolution preview pass for instant interactive feedback.
                if fullWidth > 420 && fullHeight > 300 {
                    let previewConfig = RenderConfiguration(
                        viewport: viewport,
                        pixelWidth: max(1, Int((Double(fullWidth) * 0.35).rounded())),
                        pixelHeight: max(1, Int((Double(fullHeight) * 0.35).rounded())),
                        maxIterations: min(maxIterations, 400),
                        palette: palette
                    )
                    let previewImage = try await renderer.render(previewConfig)
                    try Task.checkCancellation()
                    self?.renderedImage = previewImage
                }

                // Full Retina-resolution pass.
                let fullConfig = RenderConfiguration(
                    viewport: viewport,
                    pixelWidth: fullWidth,
                    pixelHeight: fullHeight,
                    maxIterations: maxIterations,
                    palette: palette
                )
                let fullImage = try await renderer.render(fullConfig)
                try Task.checkCancellation()

                self?.renderedImage = fullImage
                self?.isRendering = false
            } catch is CancellationError {
                // Superseded by a newer zoom, resize, or settings change.
            } catch {
                self?.logger.error("Render failed: \(error.localizedDescription, privacy: .public)")
                self?.isRendering = false
                self?.showTransientMessage(error.localizedDescription)
            }
        }
    }

    private func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw ExportError.destinationCreationFailed
        }

        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ExportError.writeFailed
        }
    }

    private func showTransientMessage(_ message: String) {
        transientMessage = message
        messageClearTask?.cancel()
        messageClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.transientMessage = nil
        }
    }
}
