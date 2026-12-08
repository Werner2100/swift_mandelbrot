import CoreGraphics
import Foundation

/// Parameters controlling a single Mandelbrot render pass.
public struct RenderConfiguration: Sendable, Equatable {
    /// The complex-plane region to render.
    public let viewport: ComplexViewport

    /// Output image width in pixels.
    public let pixelWidth: Int

    /// Output image height in pixels.
    public let pixelHeight: Int

    /// Maximum number of escape-time iterations per pixel.
    public let maxIterations: Int

    /// Color palette used to map smooth escape counts to RGBA pixels.
    public let palette: ColorPalette

    /// Creates a render configuration.
    public init(
        viewport: ComplexViewport,
        pixelWidth: Int,
        pixelHeight: Int,
        maxIterations: Int,
        palette: ColorPalette
    ) {
        self.viewport = viewport
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.maxIterations = maxIterations
        self.palette = palette
    }
}

/// Errors that can occur while rendering a Mandelbrot image.
public enum RenderError: Error, LocalizedError, Sendable, Equatable {
    /// The requested pixel dimensions or iteration count are not positive.
    case invalidConfiguration
    /// CoreGraphics could not construct a `CGImage` from the pixel buffer.
    case imageCreationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            "Render dimensions and iteration count must be positive."
        case .imageCreationFailed:
            "Failed to create a CoreGraphics image from the rendered buffer."
        }
    }
}

/// Multi-core Swift Concurrency renderer for the Mandelbrot set.
public struct MandelbrotRenderer: Sendable {
    /// Creates a new renderer instance.
    public init() {}

    /// Renders the Mandelbrot set for the given configuration across available CPU cores.
    ///
    /// Supports cooperative cancellation via `Task.checkCancellation()`.
    public func render(_ configuration: RenderConfiguration) async throws -> CGImage {
        let width = configuration.pixelWidth
        let height = configuration.pixelHeight
        let maxIterations = configuration.maxIterations

        guard width > 0, height > 0, maxIterations > 0 else {
            throw RenderError.invalidConfiguration
        }

        try Task.checkCancellation()

        let canvasSize = CGSize(width: width, height: height)
        let viewport = configuration.viewport
        let palette = configuration.palette

        let realSpan = viewport.realSpan
        let imagSpan = viewport.imaginarySpan(forCanvasSize: canvasSize)
        let minReal = viewport.center.real - realSpan * 0.5
        let maxImag = viewport.center.imaginary + imagSpan * 0.5
        let realStep = realSpan / Double(width)
        let imagStep = imagSpan / Double(height)

        let bandCount = min(height, max(1, ProcessInfo.processInfo.activeProcessorCount * 4))
        let rowsPerBand = (height + bandCount - 1) / bandCount

        var fullBuffer = [UInt8](repeating: 0, count: width * height * 4)

        try await withThrowingTaskGroup(of: (Int, [UInt8]).self) { group in
            for bandIndex in 0..<bandCount {
                let startRow = bandIndex * rowsPerBand
                let endRow = min(height, startRow + rowsPerBand)
                guard startRow < endRow else { continue }

                group.addTask {
                    try Self.renderBand(
                        startRow: startRow,
                        endRow: endRow,
                        width: width,
                        minReal: minReal,
                        maxImag: maxImag,
                        realStep: realStep,
                        imagStep: imagStep,
                        maxIterations: maxIterations,
                        palette: palette
                    )
                }
            }

            for try await (startRow, bandBuffer) in group {
                let byteOffset = startRow * width * 4
                fullBuffer.replaceSubrange(
                    byteOffset..<(byteOffset + bandBuffer.count),
                    with: bandBuffer
                )
            }
        }

        try Task.checkCancellation()

        return try Self.makeCGImage(from: fullBuffer, width: width, height: height)
    }

    private static func renderBand(
        startRow: Int,
        endRow: Int,
        width: Int,
        minReal: Double,
        maxImag: Double,
        realStep: Double,
        imagStep: Double,
        maxIterations: Int,
        palette: ColorPalette
    ) throws -> (Int, [UInt8]) {
        let rowCount = endRow - startRow
        var buffer = [UInt8](repeating: 0, count: rowCount * width * 4)

        for localRow in 0..<rowCount {
            if localRow & 7 == 0 {
                try Task.checkCancellation()
            }

            let y = startRow + localRow
            let ci = maxImag - (Double(y) + 0.5) * imagStep
            var offset = localRow * width * 4

            for x in 0..<width {
                let cr = minReal + (Double(x) + 0.5) * realStep
                let smooth = MandelbrotCalculator.smoothEscapeIteration(
                    real: cr,
                    imaginary: ci,
                    maxIterations: maxIterations
                )
                let color = palette.color(forSmoothIteration: smooth)
                buffer[offset] = color.r
                buffer[offset + 1] = color.g
                buffer[offset + 2] = color.b
                buffer[offset + 3] = color.a
                offset += 4
            }
        }

        return (startRow, buffer)
    }

    private static func makeCGImage(from buffer: [UInt8], width: Int, height: Int) throws -> CGImage {
        let data = Data(buffer)
        guard let provider = CGDataProvider(data: data as CFData) else {
            throw RenderError.imageCreationFailed
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

        guard let image = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        ) else {
            throw RenderError.imageCreationFailed
        }

        return image
    }
}
