import CoreGraphics
import Testing
@testable import MandelbrotCore

@Suite("ComplexViewport Tests")
struct ComplexViewportTests {
    @Test("Initial viewport has 1x zoom and can zoom further")
    func initialViewportDefaults() {
        let viewport = ComplexViewport.initial
        #expect(abs(viewport.zoomFactor - 1.0) < 1e-12)
        #expect(viewport.canZoomFurther)
        #expect(viewport.recommendedMaxIterations >= 400)
    }

    @Test("Canvas center maps to viewport center")
    func canvasCenterMapsToViewportCenter() {
        let viewport = ComplexViewport(center: ComplexPoint(real: -0.75, imaginary: 0.25), realSpan: 2.0)
        let canvas = CGSize(width: 800, height: 600)
        let mapped = viewport.complexPoint(at: CGPoint(x: 400, y: 300), in: canvas)

        #expect(abs(mapped.real - viewport.center.real) < 1e-12)
        #expect(abs(mapped.imaginary - viewport.center.imaginary) < 1e-12)
    }

    @Test("Top edge maps to positive imaginary offset and bottom to negative")
    func verticalAxisOrientation() {
        let viewport = ComplexViewport(center: ComplexPoint(real: 0, imaginary: 0), realSpan: 4.0)
        let canvas = CGSize(width: 400, height: 200) // aspect 2:1 -> imagSpan = 2.0

        let topCenter = viewport.complexPoint(at: CGPoint(x: 200, y: 0), in: canvas)
        let bottomCenter = viewport.complexPoint(at: CGPoint(x: 200, y: 200), in: canvas)

        #expect(abs(topCenter.imaginary - 1.0) < 1e-12)
        #expect(abs(bottomCenter.imaginary - (-1.0)) < 1e-12)
    }

    @Test(
        "Aspect-locked selection preserves canvas aspect ratio in all drag directions",
        arguments: [
            (CGPoint(x: 200, y: 150), CGPoint(x: 450, y: 240)), // bottom-right
            (CGPoint(x: 500, y: 150), CGPoint(x: 220, y: 310)), // bottom-left
            (CGPoint(x: 200, y: 400), CGPoint(x: 420, y: 190)), // top-right
            (CGPoint(x: 500, y: 400), CGPoint(x: 280, y: 120)), // top-left
            (CGPoint(x: 700, y: 500), CGPoint(x: 799, y: 599)), // near edge clamping
        ]
    )
    func aspectLockedSelectionPreservesRatioAndBounds(start: CGPoint, end: CGPoint) {
        let canvas = CGSize(width: 800, height: 600)
        let expectedRatio = canvas.width / canvas.height

        let rect = ComplexViewport.aspectLockedSelectionRect(from: start, to: end, in: canvas)

        #expect(rect.width > 0)
        #expect(rect.height > 0)
        #expect(abs((rect.width / rect.height) - expectedRatio) < 1e-6)
        #expect(rect.minX >= -1e-6)
        #expect(rect.minY >= -1e-6)
        #expect(rect.maxX <= canvas.width + 1e-6)
        #expect(rect.maxY <= canvas.height + 1e-6)
    }

    @Test("Zooming into centered half-size rectangle doubles zoom and preserves center")
    func zoomIntoHalfRectDoublesZoom() throws {
        let viewport = ComplexViewport.initial
        let canvas = CGSize(width: 1000, height: 800)
        let halfRect = CGRect(x: 250, y: 200, width: 500, height: 400)

        let zoomed = try #require(viewport.zoomed(to: halfRect, in: canvas))

        #expect(abs(zoomed.zoomFactor - 2.0) < 1e-12)
        #expect(abs(zoomed.center.real - viewport.center.real) < 1e-12)
        #expect(abs(zoomed.center.imaginary - viewport.center.imaginary) < 1e-12)
    }

    @Test("Precision limit clamps realSpan and reports cannot zoom further")
    func precisionLimitBehavior() {
        let deepViewport = ComplexViewport(
            center: ComplexPoint(real: -0.75, imaginary: 0.1),
            realSpan: 1e-20
        )

        #expect(deepViewport.realSpan == ComplexViewport.minimumRealSpan)
        #expect(!deepViewport.canZoomFurther)
    }

    @Test("Zooming with empty rect or zero canvas returns nil")
    func invalidZoomInputsReturnNil() {
        let viewport = ComplexViewport.initial
        #expect(viewport.zoomed(to: .zero, in: CGSize(width: 800, height: 600)) == nil)
        #expect(viewport.zoomed(to: CGRect(x: 10, y: 10, width: 100, height: 100), in: .zero) == nil)
    }
}
