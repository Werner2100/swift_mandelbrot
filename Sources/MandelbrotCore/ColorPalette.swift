import Foundation

/// An 8-bit-per-channel RGBA pixel color.
public struct RGBAColor: Sendable, Equatable, Hashable {
    /// Solid opaque black, used for interior points of the Mandelbrot set.
    public static let black = RGBAColor(r: 0, g: 0, b: 0, a: 255)

    /// Red channel (`0...255`).
    public let r: UInt8

    /// Green channel (`0...255`).
    public let g: UInt8

    /// Blue channel (`0...255`).
    public let b: UInt8

    /// Alpha channel (`0...255`).
    public let a: UInt8

    /// Creates an RGBA color.
    public init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }
}

/// Curated, smoothly interpolated color palettes for rendering the Mandelbrot set.
public enum ColorPalette: String, CaseIterable, Identifiable, Sendable, Codable {
    case electricSunset
    case oceanic
    case ultraFractal
    case prism
    case inferno

    /// Stable identifier matching the raw value.
    public var id: String { rawValue }

    /// Human-readable display name shown in menus and toolbars.
    public var displayName: String {
        switch self {
        case .electricSunset: "Electric Sunset"
        case .oceanic: "Oceanic"
        case .ultraFractal: "Ultra Fractal"
        case .prism: "Prism"
        case .inferno: "Inferno"
        }
    }

    /// Returns the next palette in cyclic order.
    public var next: ColorPalette {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else {
            return .electricSunset
        }
        let nextIndex = all.index(after: index)
        return nextIndex == all.endIndex ? all[all.startIndex] : all[nextIndex]
    }

    /// Maps a smooth escape iteration value to a richly interpolated RGBA color.
    ///
    /// Returns solid black when `smoothIteration` is `nil` (interior of the set).
    public func color(forSmoothIteration smoothIteration: Double?) -> RGBAColor {
        guard let smoothIteration, smoothIteration.isFinite else {
            return .black
        }

        let clampedValue = max(0.0, smoothIteration)

        switch self {
        case .prism:
            return cosinePrismColor(for: clampedValue)
        default:
            let cycleLength = 64.0
            let phase = (clampedValue / cycleLength).truncatingRemainder(dividingBy: 1.0)
            let normalized = phase < 0 ? phase + 1.0 : phase
            return interpolate(stops: gradientStops, at: normalized)
        }
    }

    // MARK: - Private Gradient Helpers

    private struct ColorStop: Sendable {
        let position: Double
        let r: Double
        let g: Double
        let b: Double
    }

    private var gradientStops: [ColorStop] {
        switch self {
        case .electricSunset:
            return [
                ColorStop(position: 0.00, r: 0.05, g: 0.02, b: 0.16),
                ColorStop(position: 0.18, r: 0.24, g: 0.05, b: 0.45),
                ColorStop(position: 0.38, r: 0.72, g: 0.10, b: 0.42),
                ColorStop(position: 0.58, r: 0.98, g: 0.38, b: 0.12),
                ColorStop(position: 0.76, r: 1.00, g: 0.85, b: 0.32),
                ColorStop(position: 0.90, r: 0.35, g: 0.22, b: 0.68),
                ColorStop(position: 1.00, r: 0.05, g: 0.02, b: 0.16),
            ]
        case .oceanic:
            return [
                ColorStop(position: 0.00, r: 0.01, g: 0.05, b: 0.14),
                ColorStop(position: 0.20, r: 0.02, g: 0.20, b: 0.48),
                ColorStop(position: 0.42, r: 0.04, g: 0.58, b: 0.76),
                ColorStop(position: 0.64, r: 0.44, g: 0.92, b: 0.88),
                ColorStop(position: 0.80, r: 0.95, g: 0.98, b: 1.00),
                ColorStop(position: 0.92, r: 0.12, g: 0.32, b: 0.62),
                ColorStop(position: 1.00, r: 0.01, g: 0.05, b: 0.14),
            ]
        case .ultraFractal:
            return [
                ColorStop(position: 0.0000, r: 0.000, g: 0.027, b: 0.392),
                ColorStop(position: 0.1600, r: 0.125, g: 0.420, b: 0.796),
                ColorStop(position: 0.4200, r: 0.929, g: 1.000, b: 1.000),
                ColorStop(position: 0.6425, r: 1.000, g: 0.667, b: 0.000),
                ColorStop(position: 0.8575, r: 0.000, g: 0.008, b: 0.000),
                ColorStop(position: 1.0000, r: 0.000, g: 0.027, b: 0.392),
            ]
        case .inferno:
            return [
                ColorStop(position: 0.00, r: 0.02, g: 0.01, b: 0.04),
                ColorStop(position: 0.22, r: 0.30, g: 0.04, b: 0.16),
                ColorStop(position: 0.45, r: 0.76, g: 0.16, b: 0.08),
                ColorStop(position: 0.68, r: 0.98, g: 0.56, b: 0.06),
                ColorStop(position: 0.84, r: 1.00, g: 0.96, b: 0.62),
                ColorStop(position: 0.94, r: 0.45, g: 0.10, b: 0.12),
                ColorStop(position: 1.00, r: 0.02, g: 0.01, b: 0.04),
            ]
        case .prism:
            return []
        }
    }

    private func interpolate(stops: [ColorStop], at t: Double) -> RGBAColor {
        guard stops.count >= 2 else {
            return .black
        }

        var lower = stops[0]
        var upper = stops[stops.count - 1]

        for index in 0..<(stops.count - 1) {
            if t >= stops[index].position && t <= stops[index + 1].position {
                lower = stops[index]
                upper = stops[index + 1]
                break
            }
        }

        let span = upper.position - lower.position
        let localT = span > 0 ? (t - lower.position) / span : 0.0
        // Smooth cosine easing eliminates sharp gradient inflection points.
        let eased = 0.5 - 0.5 * cos(localT * .pi)

        let r = lower.r + (upper.r - lower.r) * eased
        let g = lower.g + (upper.g - lower.g) * eased
        let b = lower.b + (upper.b - lower.b) * eased

        return RGBAColor(
            r: toByte(r),
            g: toByte(g),
            b: toByte(b)
        )
    }

    private func cosinePrismColor(for smoothIteration: Double) -> RGBAColor {
        let t = smoothIteration * 0.032
        let twoPi = 2.0 * Double.pi
        let r = 0.5 + 0.5 * cos(twoPi * (t + 0.00))
        let g = 0.5 + 0.5 * cos(twoPi * (t + 0.33))
        let b = 0.5 + 0.5 * cos(twoPi * (t + 0.67))
        return RGBAColor(r: toByte(r), g: toByte(g), b: toByte(b))
    }

    private func toByte(_ value: Double) -> UInt8 {
        let clamped = min(1.0, max(0.0, value))
        return UInt8((clamped * 255.0).rounded())
    }
}
