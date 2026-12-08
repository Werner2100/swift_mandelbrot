# Mandelbrot Explorer — Specification

## 1. Overview

**Mandelbrot Explorer** is a native macOS application written in Swift and SwiftUI that renders a zoomable, color-rich visualization of the Mandelbrot set. Users explore the fractal by dragging a selection rectangle with a mouse or trackpad to zoom into any region of the complex plane.

## 2. Goals & Design Principles

- **Native macOS experience**: Clean SwiftUI interface with standard windowing, toolbar controls, menu bar commands, and keyboard shortcuts.
- **Rich, smooth visuals**: Continuous (smooth) escape-time coloring with curated multi-stop color palettes so there are no harsh color bands.
- **Responsive interaction**: Multi-core rendering via Swift Concurrency with automatic cancellation of superseded renders when zooming or resizing.
- **Simple, testable architecture**: Core fractal math, coordinate mapping, coloring, and rendering live in a pure, UI-independent Swift module (`MandelbrotCore`) covered by Swift Testing unit tests.
- **Zero third-party dependencies**: Built exclusively with Swift and Apple first-party frameworks (`SwiftUI`, `CoreGraphics`, `Foundation`, `OSLog`).

## 3. Target Platform & Technical Stack

- **Platform**: macOS 14.0+ (Apple Silicon & Intel).
- **Project structure**: Swift Package Manager (`Package.swift`) with:
  - `MandelbrotCore` (library target): Math, viewport, palettes, and parallel renderer.
  - `MandelbrotApp` (executable target): SwiftUI macOS app.
  - `MandelbrotCoreTests` (test target): Unit tests using the **Swift Testing** framework.
- **State management**: Swift Observation (`@Observable`, `@MainActor`).
- **Concurrency**: Swift Concurrency (`async`/`await`, `Task`, `TaskGroup`, `Sendable`).
- **Preferences**: `@AppStorage` / `UserDefaults` for lightweight user settings (palette, iteration mode).
- **Logging**: Apple's unified logging (`OSLog` / `Logger`).

## 4. Mathematical & Rendering Specification

### 4.1 Mandelbrot Calculation
- For each pixel mapping to complex coordinate $c = x + iy$, iterate:
  $$z_{n+1} = z_n^2 + c, \quad z_0 = 0$$
- **Escape radius**: $|z|^2 > 256$ ($R = 16$). Using a larger escape radius than 2 produces smoother continuous coloring gradients with negligible performance cost.
- **Interior optimization**: Perform fast analytical checks for the main cardioid and period-2 bulb to skip unnecessary iterations for interior points.
- **Precision**: IEEE-754 double-precision floating point (`Double`), supporting zoom factors up to approximately $10^{13}\times$. When approaching the `Double` precision limit (where adjacent pixels can no longer be distinguished accurately), the app stops zooming further and displays a subtle non-blocking notice.

### 4.2 Smooth, Color-Rich Rendering
- **Continuous iteration count**: For escaped points, compute the smooth iteration value:
  $$\nu = n + 1 - \log_2(\log_2(|z|))$$
- **Interior color**: Points that do not escape within `maxIterations` are rendered in solid black (`#000000`).
- **Color palettes**: Provide a curated set of vibrant, cyclic, smoothly interpolated palettes selectable from the toolbar and menu bar:
  1. **Electric Sunset** — deep indigo, violet, crimson, fiery orange, and warm gold.
  2. **Oceanic** — midnight navy, sapphire, turquoise, seafoam, and pearl white.
  3. **Ultra Fractal** — classic high-contrast deep blue, cyan, gold, and amber.
  4. **Prism** — smooth cosine-wave rainbow spectrum with rich saturation.
  5. **Inferno** — obsidian, dark crimson, molten orange, and incandescent yellow.
- **Iteration depth**:
  - Default **Auto** mode scales `maxIterations` smoothly with the zoom factor (e.g., starting around 400 and increasing as you zoom deeper, capped at a sensible maximum such as 4,000) so fine boundary filaments remain sharp without wasting time at overview zoom.
  - Users can also choose explicit presets (e.g., `250`, `500`, `1000`, `2000`, `4000`) if they want manual control.

### 4.3 Rendering Engine
- Renders directly into a flat 32-bit RGBA pixel buffer (`[UInt8]`) and creates a `CGImage`.
- Divides the image into horizontal bands processed concurrently via `withTaskGroup` across CPU cores.
- Cooperatively checks `Task.isCancelled` between bands so outdated renders abort immediately when the user zooms again or resizes the window.
- Supports Retina display scaling (`displayScale`), with a fast low-resolution preview pass followed by a full-resolution pass so zooms feel instantaneous.

## 5. User Interface & Interaction

### 5.1 Rectangle Zoom (Mouse / Trackpad)
- **Drag to select**: Pressing and dragging anywhere on the fractal canvas draws a semi-transparent selection rectangle with a crisp high-contrast border.
- **Aspect-ratio locking**: While dragging, the selection rectangle is locked to the canvas's current aspect ratio so what you frame is exactly what fills the window after zooming, with zero stretching or distortion.
- **Accidental click guard**: Drags smaller than a minimum threshold (e.g., 12 × 12 pt) are ignored rather than triggering an unintended micro-zoom.
- **Cancel selection**: Pressing `Escape` while dragging cancels the selection rectangle without zooming.

### 5.2 Navigation & Window Controls
- **Zoom history**: Back (`⌘[`) and Forward (`⌘]`) navigation through previously visited viewports, plus **Reset View** (`⌘0`) to return to the full Mandelbrot overview centered at $(-0.5, 0.0)$.
- **Toolbar**:
  - Back / Forward / Reset buttons.
  - Color Palette picker.
  - Iteration depth selector (Auto + presets).
  - Subtle progress indicator while a high-resolution pass is computing.
- **Status bar (subtle footer)**:
  - Current zoom factor (e.g., `1.0×`, `2.45 × 10⁴×`).
  - Center coordinates (or live cursor complex coordinates `Re + Im i` on hover).
  - Current iteration budget.
- **Window resizing**: Resizing the window debounces re-rendering and adjusts the viewport width/height to preserve aspect ratio without distorting the image.
- **Native Menu Bar**:
  - `File` menu with Export Image… (`⌘E`) to save the currently rendered view as a PNG via a standard macOS save panel.
  - `View` menu with Reset View (`⌘0`), Zoom Back (`⌘[`), Zoom Forward (`⌘]`), and Next Palette (`⌘P`).

## 6. Architecture

```text
mandelbrot/
├── AGENTS.md
├── SPECIFICATION.md
├── Package.swift
├── Sources/
│   ├── MandelbrotCore/
│   │   ├── ComplexViewport.swift      # Complex-plane bounds, aspect-preserving rect zoom, precision check
│   │   ├── ColorPalette.swift         # Curated smooth color palettes & RGBA color interpolation
│   │   ├── MandelbrotCalculator.swift # Pure escape-time math, cardioid/bulb check, smooth coloring value
│   │   └── MandelbrotRenderer.swift   # Parallel TaskGroup renderer producing CGImage
│   └── MandelbrotApp/
│       ├── MandelbrotApp.swift        # @main SwiftUI App, window scene, macOS menu commands
│       ├── MandelbrotViewModel.swift  # @MainActor @Observable state, history stack, render task lifecycle
│       ├── FractalCanvasView.swift    # Rendered image display, drag-rectangle gesture, hover coords
│       └── ContentView.swift          # Main window layout, toolbar, status footer
└── Tests/
    └── MandelbrotCoreTests/
        ├── ComplexViewportTests.swift
        ├── MandelbrotCalculatorTests.swift
        ├── ColorPaletteTests.swift
        └── MandelbrotRendererTests.swift
```

## 7. Non-Goals (Version 1.0)

- Arbitrary-precision arithmetic / perturbation theory beyond IEEE-754 `Double` (~$10^{13}\times$).
- Metal GPU compute shaders (the renderer sits behind a clean boundary so a Metal backend can be added in a future version without changing the UI or math APIs).
- Julia set rendering or animated zoom video export.
- Saving/loading bookmark collections (may be added later).

## 8. Verification & Acceptance Criteria

1. Launching the app displays the full Mandelbrot set in vibrant, smooth colors with no stretching.
2. Dragging a rectangle with a mouse or trackpad shows a clear selection box and zooms smoothly into the selected region on release.
3. Rapidly zooming or resizing cancels in-flight renders cleanly without UI freezes or stale frames overwriting newer ones.
4. Back, Forward, Reset, Palette switching, and Iteration changes work reliably via both toolbar controls and keyboard shortcuts.
5. All `MandelbrotCoreTests` pass with `swift test` and the project builds cleanly with `swift build` and zero warnings.
