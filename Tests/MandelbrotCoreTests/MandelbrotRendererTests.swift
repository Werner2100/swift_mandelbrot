import Testing
@testable import MandelbrotCore

@Suite("MandelbrotRenderer Tests")
struct MandelbrotRendererTests {
    @Test("Renderer produces a CGImage with the requested pixel dimensions")
    func rendersExpectedDimensions() async throws {
        let renderer = MandelbrotRenderer()
        let config = RenderConfiguration(
            viewport: .initial,
            pixelWidth: 160,
            pixelHeight: 120,
            maxIterations: 150,
            palette: .electricSunset
        )

        let image = try await renderer.render(config)

        #expect(image.width == 160)
        #expect(image.height == 120)
    }

    @Test(
        "Invalid dimensions or iterations throw invalidConfiguration",
        arguments: [
            (0, 100, 100),
            (100, 0, 100),
            (-10, 100, 100),
            (100, 100, 0),
        ]
    )
    func invalidConfigurationThrows(width: Int, height: Int, maxIterations: Int) async {
        let renderer = MandelbrotRenderer()
        let config = RenderConfiguration(
            viewport: .initial,
            pixelWidth: width,
            pixelHeight: height,
            maxIterations: maxIterations,
            palette: .oceanic
        )

        await #expect(throws: RenderError.invalidConfiguration) {
            _ = try await renderer.render(config)
        }
    }

    @Test("Pre-cancelled task throws CancellationError")
    func respectsTaskCancellation() async {
        let renderer = MandelbrotRenderer()
        let config = RenderConfiguration(
            viewport: .initial,
            pixelWidth: 400,
            pixelHeight: 300,
            maxIterations: 400,
            palette: .prism
        )

        let task = Task {
            try await renderer.render(config)
        }
        task.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }
}
