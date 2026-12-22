import Foundation
import Metal
import simd

/// Digital rain in three depths. The GPU works out every glyph from its place in the grid and
/// the time; this class only keeps the clock, the hidden words and the ripples of the pointer.
final class MatrixScene: ToolbarScene {
    static let info = SceneInfo(id: "matrix", title: "Matrix", symbol: "character.textbox",
                                summary: "Digital rain with depth and glow. Words surface now and then, and your pointer scrambles the glyphs.")
    static var themes: [Theme<MatrixSettings>] { MatrixSettings.themes }
    static var controls: [ControlGroup<MatrixSettings>] { MatrixSettings.controls }

    /// Must match MatrixUniforms in Matrix.metal.
    private struct Uniforms {
        var head: SIMD4<Float>, body: SIMD4<Float>, tail: SIMD4<Float>, second: SIMD4<Float>
        var ripples: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (.zero, .zero, .zero, .zero)
        var word: SIMD16<Int32> = SIMD16(repeating: -1)
        var wordPlace: SIMD4<Float> = .zero
        var cell: SIMD2<Float>, origin: SIMD2<Float>
        var clock: Float = 0, mutation: Float
        var trail: Float, density: Float
        var softness: Float, brightness: Float, glow: Float, seed: Float
        var surge: Float = -1e5
        var columns: Int32, rows: Int32
        var glyphs: Int32
        var flow: Int32, blend: Int32, flips: Int32, solid: Int32
    }

    /// Must match MatrixScreen in Matrix.metal.
    private struct Screen {
        var top: SIMD4<Float>, bottom: SIMD4<Float>, fog: SIMD4<Float>
        var scanlines: Float, backdrop: Float
        var glitch: Float = -1
    }

    private struct Layer {
        var uniforms: Uniforms
        /// Far layers fall slower, near ones faster.
        var pace: Float
        var showsWords = false
    }

    private struct Word {
        var letters: SIMD16<Int32>
        var count: Int
        var column: Int, row: Int
        var age: Float = 0
        static let duration: Float = 7.5
    }

    private static let phrases = [
        "WAKE UP", "HELLO", "FOLLOW ME", "LOOK CLOSER", "ARE YOU THERE?", "BREATHE", "STAY CURIOUS", "SIGNAL FOUND",
        "GOOD LUCK", "DREAM ON", "NO SIGNAL", "KEEP GOING", "LISTEN", "OPEN DOOR", "REMEMBER",
    ]

    private var settings: MatrixSettings
    private let layout: Layout
    private var atlas: GlyphAtlas
    /// The vertex shader needs no data of its own.
    private let nothing = GPU.shared.makeBuffer([Float](repeating: 0, count: 4))
    private var random = Random(seed: 77)
    private var layers: [Layer] = []
    private var screen: Screen
    private var clock = 400.0

    private var word: Word?
    private var untilWord: Float = 1.5
    private var lastPhrase = -1
    private var ripples: [SIMD4<Float>] = Array(repeating: .zero, count: 4)
    private var nextRipple = 0
    private var lastRipple = SIMD2<Float>(repeating: -1e5)
    private var surge: Float = -1e5
    private var untilSurge: Float = 9
    private var glitch: Float = 0
    private var untilGlitch: Float = 6

    init(settings: MatrixSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        atlas = GlyphAtlas(settings.glyphs, bold: settings.bold)
        screen = Self.makeScreen(settings, layout)
        layers = makeLayers()
    }

    /// Keeps the rain falling while a slider moves.
    func apply(_ settings: MatrixSettings) -> Bool {
        if settings.glyphs != self.settings.glyphs || settings.bold != self.settings.bold {
            atlas = GlyphAtlas(settings.glyphs, bold: settings.bold)
            word = nil
        }
        if settings.size != self.settings.size || settings.flow != self.settings.flow || settings.words != self.settings.words { word = nil }
        untilWord = min(untilWord, Float(settings.wordPause))
        self.settings = settings
        screen = Self.makeScreen(settings, layout)
        layers = makeLayers()
        return true
    }

    private static func makeScreen(_ settings: MatrixSettings, _ layout: Layout) -> Screen {
        let room = layout.isDark ? settings.room : settings.room.mixed(with: .white, 0.9)
        let light = layout.isDark ? settings.body.light(0.09) : settings.body.light(0.02)
        return Screen(top: room.mixed(with: .black, layout.isDark ? 0.45 : 0).simd, bottom: room.simd, fog: light,
                      scanlines: Float(settings.scanlines), backdrop: Float(settings.backdrop))
    }

    private func makeLayers() -> [Layer] {
        let blur = Float(settings.blur), far = Float(settings.far), near = Float(settings.near)
        var layers: [Layer] = []
        if far > 0 { layers.append(makeLayer(scale: 0.62, pace: 0.55, brightness: 0.6 * (0.4 + 0.6 * far), density: far, softness: 1.1 * blur, seed: 3)) }
        var middle = makeLayer(scale: 1, pace: 1, brightness: 1, density: 1, softness: -0.3, seed: 11)
        middle.showsWords = true
        layers.append(middle)
        if near > 0 { layers.append(makeLayer(scale: 2.1, pace: 1.5, brightness: 0.4, density: near * 0.55, softness: 2.2 * blur, seed: 23)) }
        return layers
    }

    private func makeLayer(scale: Float, pace: Float, brightness: Float, density: Float, softness: Float, seed: Float) -> Layer {
        let height = max(6, Float(settings.size) * layout.scale * scale * (layout.isPreview ? 1.15 : 1))
        let cell = SIMD2(height * 0.8, height * 1.04)
        let columns = Int((layout.width / cell.x).rounded(.up)), rows = Int((layout.height / cell.y).rounded(.up))
        // Rows are centered, so the cut-off is shared by the top and the bottom.
        let origin = SIMD2(0, (layout.height - Float(rows) * cell.y) / 2)
        let isDark = layout.isDark
        // Only the middle layer is in focus and has white-hot heads.
        let head = scale == 1 ? settings.head : settings.body.mixed(with: settings.head, 0.3)
        let ink: (RGBA) -> SIMD4<Float> = { isDark ? $0.simd : $0.mixed(with: .black, 0.5).simd }
        return Layer(uniforms: Uniforms(
            head: ink(head), body: ink(settings.body), tail: isDark ? settings.tail.simd : settings.body.mixed(with: .white, 0.35).simd,
            second: ink(settings.second), cell: cell, origin: origin, mutation: Float(settings.mutation) * 1.6,
            trail: Float(settings.trail) / max(0.7, scale), density: Float(settings.density) * density, softness: softness,
            brightness: brightness * Float(settings.brightness), glow: Float(settings.glow), seed: seed,
            columns: Int32(columns), rows: Int32(rows), glyphs: Int32(atlas.rainCount),
            flow: Int32(MatrixSettings.Flow.allCases.firstIndex(of: settings.flow)!),
            blend: Int32(MatrixSettings.Blend.allCases.firstIndex(of: settings.blend)!),
            flips: settings.flips ? 1 : 0, solid: isDark ? 0 : 1
        ), pace: pace)
    }

    func step(_ dt: Float, _ input: SceneInput) {
        // Glyphs per second; wrapped so the shader keeps its precision.
        clock = (clock + Double(dt) * settings.speed * (settings.flow == .down ? 6 : 11)).truncatingRemainder(dividingBy: 50_000)
        stepWord(dt)
        stepRipples(dt, input.pointer)

        surge += 420 * layout.scale * dt
        untilSurge -= dt
        if untilSurge < 0 {
            untilSurge = random.float(22...38)
            if settings.surges { surge = -120 * layout.scale }
        }
        glitch -= dt
        untilGlitch -= dt
        if untilGlitch < 0 {
            untilGlitch = random.float(7...19)
            glitch = 0.3
            screen.glitch = random.float() * layout.height
        }
        if glitch < 0 { screen.glitch = -1 }
    }

    private func stepWord(_ dt: Float) {
        if word != nil {
            word!.age += dt
            if word!.age > Word.duration {
                word = nil
                untilWord = Float(settings.wordPause) * random.float(0.7...1.3)
            }
            return
        }
        untilWord -= dt
        if untilWord < 0, settings.words != .off { word = makeWord() }
    }

    private func makeWord() -> Word? {
        untilWord = 2
        guard let grid = layers.first(where: \.showsWords)?.uniforms else { return nil }
        let columns = Int(grid.columns), rows = Int(grid.rows)
        var text = Date().formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        if settings.words == .phrases || settings.words == .both && (lastPhrase < 0 || random.chance(0.7)) {
            let fitting = Self.phrases.indices.filter { Self.phrases[$0].count < columns - 1 && $0 != lastPhrase }
            guard !fitting.isEmpty else { return nil }
            lastPhrase = lastPhrase < 0 ? fitting[0] : fitting[random.int(0..<fitting.count)]
            text = Self.phrases[lastPhrase]
        }
        let letters = atlas.spell(text)
        guard letters.count <= 16, columns > letters.count + 1 else { return nil }
        // A few tries to find a place that is not behind the camera.
        for _ in 0..<8 {
            let column = random.int(1..<columns - letters.count)
            let left = Float(column) * grid.cell.x, right = Float(column + letters.count) * grid.cell.x
            if let notch = layout.notch, right > notch.lowerBound - 8, left < notch.upperBound + 8 { continue }
            var packed = SIMD16<Int32>(repeating: -1)
            for (i, letter) in letters.enumerated() { packed[i] = letter }
            let row = rows < 3 ? rows / 2 : random.int(1..<rows - 1)
            return Word(letters: packed, count: letters.count, column: column, row: row)
        }
        return nil
    }

    private func stepRipples(_ dt: Float, _ pointer: SIMD2<Float>?) {
        for i in ripples.indices {
            ripples[i].z += 75 * layout.scale * dt
            ripples[i].w = max(0, ripples[i].w - dt * 0.8)
        }
        guard let pointer, simd_distance(pointer, lastRipple) > 26 * layout.scale else { return }
        lastRipple = pointer
        ripples[nextRipple] = SIMD4(pointer.x, pointer.y, 0, 0.9)
        nextRipple = (nextRipple + 1) % ripples.count
    }

    func draw(in frame: Frame) {
        if settings.backdrop > 0 { frame.shader("matrixBackdrop", screen) }
        frame.encoder.setFragmentTexture(atlas.sheet.texture, index: 0)
        for layer in layers {
            var uniforms = layer.uniforms
            uniforms.clock = Float(clock) * layer.pace
            uniforms.ripples = (ripples[0], ripples[1], ripples[2], ripples[3])
            uniforms.surge = surge
            if layer.showsWords, let word {
                uniforms.word = word.letters
                uniforms.wordPlace = SIMD4(Float(word.column), Float(word.row), Float(word.count), word.age / Word.duration)
            }
            frame.instances(vertex: "matrixGlyphVertex", fragment: "matrixGlyph", nothing,
                            count: Int(uniforms.columns * uniforms.rows), vertexCount: 4, uniforms)
        }
        if settings.scanlines > 0 { frame.shader("matrixScreen", screen) }
    }
}
