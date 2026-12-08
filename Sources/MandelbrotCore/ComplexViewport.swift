import CoreGraphics
import Foundation

/// A point in the complex plane ($c = \text{real} + i \cdot \text{imaginary}$).
public struct ComplexPoint: Sendable, Equatable, Hashable {
    /// The real component along the horizontal axis.
    public let real: Double

    /// The imaginary component along the vertical axis.
    public let imaginary: Double

    /// Creates a complex point.
    public init(real: Double, imaginary: Double) {
        self.real = real
        self.imaginary = imaginary
    }

    /// Formats the coordinate as a readable `a + bi` / `a - bi` string with precision adapted to the zoom span.
    public func formatted(forSpan span: Double) -> String {
        let digits = max(4, min(14, Int(ceil(-log10(max(span, 1e-15)))) + 2))
        let sign = imaginary >= 0 ? "+" : "−"
        let absImaginary = abs(imaginary)
        return String(format: "%.*f %@ %.*fi", digits, real, sign, digits, absImaginary)
    }
}

/// An immutable viewport describing the visible region of the complex plane.
public struct ComplexViewport: Sendable, Equatable, Hashable {
    /// The default overview framing the entire Mandelbrot set with comfortable margins.
    public static let initial = ComplexViewport(
        center: ComplexPoint(real: -0.5, imaginary: 0.0),
        realSpan: 3.5
    )

    /// Minimum supported real-axis span before IEEE-754 `Double` precision degrades visibly.
    public static let minimumRealSpan: Double = 1e-13

    /// The complex coordinate at the center of the viewport.
    public let center: ComplexPoint

    /// The total width of the viewport along the real axis.
    public let realSpan: Double

    /// Creates a viewport centered at `center` with the given real-axis width.
    public init(center: ComplexPoint, realSpan: Double) {
        self.center = center
        self.realSpan = max(Self.minimumRealSpan, realSpan)
    }

    /// The magnification factor relative to the initial overview.
    public var zoomFactor: Double {
        Self.initial.realSpan / realSpan
    }

    /// Whether the viewport can zoom deeper before hitting IEEE-754 `Double` precision limits.
    public var canZoomFurther: Bool {
        realSpan > Self.minimumRealSpan * 1.001
    }

    /// Recommended iteration budget that scales smoothly with zoom depth.
    public var recommendedMaxIterations: Int {
        let depthBonus = 240.0 * log10(max(1.0, zoomFactor))
        return min(4_000, max(400, Int((400.0 + depthBonus).rounded())))
    }

    /// Computes the imaginary-axis height for a given canvas size, preserving a 1:1 aspect ratio.
    public func imaginarySpan(forCanvasSize canvasSize: CGSize) -> Double {
        guard canvasSize.width > 0, canvasSize.height > 0 else {
            return realSpan
        }
        return realSpan * Double(canvasSize.height / canvasSize.width)
    }

    /// Maps a point in canvas coordinates (top-left origin) to its complex-plane coordinate.
    public func complexPoint(at point: CGPoint, in canvasSize: CGSize) -> ComplexPoint {
        guard canvasSize.width > 0, canvasSize.height > 0 else {
            return center
        }

        let imagSpan = imaginarySpan(forCanvasSize: canvasSize)
        let normalizedX = Double(point.x / canvasSize.width) - 0.5
        let normalizedY = 0.5 - Double(point.y / canvasSize.height)

        return ComplexPoint(
            real: center.real + normalizedX * realSpan,
            imaginary: center.imaginary + normalizedY * imagSpan
        )
    }

    /// Computes a new viewport zoomed into a canvas-space selection rectangle.
    ///
    /// Returns `nil` if the selection or canvas has non-positive dimensions.
    public func zoomed(to selectionRect: CGRect, in canvasSize: CGSize) -> ComplexViewport? {
        guard canvasSize.width > 0,
              canvasSize.height > 0,
              selectionRect.width > 0,
              selectionRect.height > 0
        else {
            return nil
        }

        let rectCenter = CGPoint(x: selectionRect.midX, y: selectionRect.midY)
        let newCenter = complexPoint(at: rectCenter, in: canvasSize)
        let widthRatio = Double(selectionRect.width / canvasSize.width)
        let newRealSpan = max(Self.minimumRealSpan, realSpan * widthRatio)

        return ComplexViewport(center: newCenter, realSpan: newRealSpan)
    }

    /// Computes an aspect-ratio-locked selection rectangle anchored at `start` and following `current`,
    /// clamped within the bounds of `canvasSize`.
    public static func aspectLockedSelectionRect(
        from start: CGPoint,
        to current: CGPoint,
        in canvasSize: CGSize
    ) -> CGRect {
        guard canvasSize.width > 0, canvasSize.height > 0 else {
            return .zero
        }

        let clampedStart = CGPoint(
            x: min(max(start.x, 0), canvasSize.width),
            y: min(max(start.y, 0), canvasSize.height)
        )
        let clampedCurrent = CGPoint(
            x: min(max(current.x, 0), canvasSize.width),
            y: min(max(current.y, 0), canvasSize.height)
        )

        let dx = clampedCurrent.x - clampedStart.x
        let dy = clampedCurrent.y - clampedStart.y
        let absDx = abs(dx)
        let absDy = abs(dy)

        guard absDx > 0 || absDy > 0 else {
            return CGRect(origin: clampedStart, size: .zero)
        }

        let aspectRatio = canvasSize.width / canvasSize.height
        var width: CGFloat
        var height: CGFloat

        if absDx / aspectRatio >= absDy {
            width = absDx
            height = absDx / aspectRatio
        } else {
            height = absDy
            width = absDy * aspectRatio
        }

        // Clamp to canvas boundaries in the drag direction while preserving exact aspect ratio.
        let availableWidth = dx >= 0 ? (canvasSize.width - clampedStart.x) : clampedStart.x
        let availableHeight = dy >= 0 ? (canvasSize.height - clampedStart.y) : clampedStart.y

        if width > availableWidth, width > 0 {
            let scale = availableWidth / width
            width *= scale
            height *= scale
        }
        if height > availableHeight, height > 0 {
            let scale = availableHeight / height
            width *= scale
            height *= scale
        }

        let originX = dx >= 0 ? clampedStart.x : clampedStart.x - width
        let originY = dy >= 0 ? clampedStart.y : clampedStart.y - height

        return CGRect(x: originX, y: originY, width: width, height: height)
    }
}
