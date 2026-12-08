import Testing
@testable import MandelbrotCore

@Suite("MandelbrotCalculator Tests")
struct MandelbrotCalculatorTests {
    @Test(
        "Known interior points do not escape",
        arguments: [
            (0.0, 0.0),       // Origin (main cardioid)
            (-0.5, 0.0),      // Main cardioid
            (-1.0, 0.0),      // Period-2 bulb center
            (-1.1, 0.05),     // Inside period-2 bulb
            (0.2, 0.1),       // Inside main cardioid
            (-0.12, 0.74),    // Period-3 top bulb
        ]
    )
    func knownInteriorPointsReturnNil(cr: Double, ci: Double) {
        let result = MandelbrotCalculator.smoothEscapeIteration(
            real: cr,
            imaginary: ci,
            maxIterations: 500
        )
        #expect(result == nil)
    }

    @Test(
        "Known exterior points escape with finite non-negative smooth iteration",
        arguments: [
            (2.0, 0.0),
            (-2.5, 0.0),
            (0.0, 2.0),
            (1.0, 1.0),
            (0.3, 0.6),
        ]
    )
    func knownExteriorPointsEscape(cr: Double, ci: Double) throws {
        let smooth = try #require(
            MandelbrotCalculator.smoothEscapeIteration(real: cr, imaginary: ci, maxIterations: 200)
        )
        #expect(smooth.isFinite)
        #expect(smooth >= 0.0)
        #expect(smooth < 200.0)
    }

    @Test("Smooth iteration count increases as points approach the boundary")
    func smoothEscapeIncreasesNearBoundary() throws {
        let far = try #require(
            MandelbrotCalculator.smoothEscapeIteration(real: 1.5, imaginary: 0.0, maxIterations: 500)
        )
        let closer = try #require(
            MandelbrotCalculator.smoothEscapeIteration(real: 0.5, imaginary: 0.0, maxIterations: 500)
        )
        let veryClose = try #require(
            MandelbrotCalculator.smoothEscapeIteration(real: 0.26, imaginary: 0.0, maxIterations: 500)
        )

        #expect(far < closer)
        #expect(closer < veryClose)
    }

    @Test("Non-positive maxIterations returns nil")
    func nonPositiveMaxIterationsReturnsNil() {
        #expect(MandelbrotCalculator.smoothEscapeIteration(real: 2.0, imaginary: 0.0, maxIterations: 0) == nil)
        #expect(MandelbrotCalculator.smoothEscapeIteration(real: 2.0, imaginary: 0.0, maxIterations: -10) == nil)
    }
}
