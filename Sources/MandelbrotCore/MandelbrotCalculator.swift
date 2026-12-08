import Foundation

/// Pure mathematical routines for evaluating points against the Mandelbrot set.
public enum MandelbrotCalculator: Sendable {
    /// Squared escape radius ($R^2 = 256$, $R = 16$) for smooth continuous coloring.
    public static let escapeRadiusSquared: Double = 256.0

    private static let log2Value: Double = log(2.0)

    /// Returns `true` if the point lies inside the main cardioid or period-2 bulb.
    ///
    /// This analytical check allows the renderer to skip iterating interior points immediately.
    @inlinable
    public static func isInsideMainCardioidOrPeriod2Bulb(real cr: Double, imaginary ci: Double) -> Bool {
        let ci2 = ci * ci

        // Period-2 bulb: (x + 1)^2 + y^2 < 1/16
        let xp1 = cr + 1.0
        if (xp1 * xp1 + ci2) < 0.0625 {
            return true
        }

        // Main cardioid: q * (q + (x - 0.25)) < 0.25 * y^2, where q = (x - 0.25)^2 + y^2
        let xm = cr - 0.25
        let q = xm * xm + ci2
        if q * (q + xm) < 0.25 * ci2 {
            return true
        }

        return false
    }

    /// Evaluates a single complex coordinate and returns its continuous (smooth) escape iteration count,
    /// or `nil` if the point did not escape within `maxIterations` (i.e., lies inside the set).
    public static func smoothEscapeIteration(
        real cr: Double,
        imaginary ci: Double,
        maxIterations: Int
    ) -> Double? {
        guard maxIterations > 0 else {
            return nil
        }

        if isInsideMainCardioidOrPeriod2Bulb(real: cr, imaginary: ci) {
            return nil
        }

        var zr = 0.0
        var zi = 0.0
        var zr2 = 0.0
        var zi2 = 0.0
        var iteration = 0

        while iteration < maxIterations && (zr2 + zi2) <= escapeRadiusSquared {
            zi = 2.0 * zr * zi + ci
            zr = zr2 - zi2 + cr
            zr2 = zr * zr
            zi2 = zi * zi
            iteration += 1
        }

        guard iteration < maxIterations else {
            return nil
        }

        let magnitudeSquared = zr2 + zi2
        let logZn = 0.5 * log(magnitudeSquared)
        let nu = log(logZn / log2Value) / log2Value
        let smooth = Double(iteration) + 1.0 - nu

        return smooth.isFinite ? max(0.0, smooth) : Double(iteration)
    }
}
