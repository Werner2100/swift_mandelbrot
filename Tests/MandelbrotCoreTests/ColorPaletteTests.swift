import Testing
@testable import MandelbrotCore

@Suite("ColorPalette Tests")
struct ColorPaletteTests {
    @Test("Interior points map to solid black for every palette", arguments: ColorPalette.allCases)
    func interiorMapsToBlack(palette: ColorPalette) {
        #expect(palette.color(forSmoothIteration: nil) == .black)
    }

    @Test("Exterior points map to opaque, varied colors for every palette", arguments: ColorPalette.allCases)
    func exteriorMapsToVariedOpaqueColors(palette: ColorPalette) {
        let samples = stride(from: 1.0, through: 60.0, by: 5.0).map {
            palette.color(forSmoothIteration: $0)
        }

        for color in samples {
            #expect(color.a == 255)
        }

        let uniqueColors = Set(samples)
        #expect(uniqueColors.count > 4)
    }

    @Test("Cycling palettes visits every case and wraps around")
    func paletteNextCyclesThroughAllCases() {
        var current = ColorPalette.allCases[0]
        var visited: [ColorPalette] = []

        for _ in 0..<ColorPalette.allCases.count {
            visited.append(current)
            current = current.next
        }

        #expect(visited == ColorPalette.allCases)
        #expect(current == ColorPalette.allCases[0])
    }
}
