import Foundation
import simd

/// Rolling waves in several depths under a sky with clouds. The water is painted by shaders;
/// this class sails the boat, flies the gulls and lets dolphins and whales come up.
final class OceanScene: ToolbarScene {
    typealias Settings = OceanSettings

    static let info = SceneInfo(id: "ocean", title: "Ocean", symbol: "water.waves",
                                summary: "A wide sea with light in the waves, a boat, gulls and now and then a dolphin. Your pointer ripples the water.", opacity: 0.96)

    /// Must match OceanUniforms in Ocean.metal.
    private struct Uniforms {
        var skyTop: SIMD4<Float>, skyLow: SIMD4<Float>, light: SIMD4<Float>
        var deep: SIMD4<Float>, shallow: SIMD4<Float>, foam: SIMD4<Float>
        var beam: SIMD4<Float>
        var flash: SIMD4<Float>
        var lamp: SIMD2<Float>
        var clock: Float
        var height: Float, length: Float, chop: Float
        var foamAmount: Float, glitter: Float, glow: Float
        var clouds: Float, stars: Float, aurora: Float, haze: Float
        var isMoon: Float
        var cell: Float
        var count: Int32
    }

    private struct Gull {
        var x: Float, y: Float
        var size: Float, speed: Float
        var phase: Float, beat: Float
        /// Seconds until it switches between flapping and gliding.
        var turn: Float
        var flaps: Bool
        var seed: Float
    }

    private struct Leap {
        var x: Float
        var time: Float, delay: Float
        var size: Float
        var isWhale: Bool
        var hasLanded = false
    }

    private struct Drop {
        var position: SIMD2<Float>, velocity: SIMD2<Float>
        var size: Float, life: Float
    }

    private var settings: OceanSettings
    private let layout: Layout
    private let art: OceanArt
    private var waves: OceanWaves
    private var random = Random(seed: 23)
    private var gulls: [Gull] = []
    private var leaps: [Leap] = []
    private var drops: [Drop] = []
    private var boatX: Float
    private var boatTilt: Float = 0
    private var beam: Float = 0.6
    private var nextLeap: Float
    private var nextFlash: Float = 5
    private var flash = SIMD2<Float>.zero
    private var flashAge: Float = 9

    /// Height and speed of the stirred surface, every few pixels.
    private var ripples: [Float]
    private var ripplePush: [Float]
    private var rippleTime: Float = 0
    private var isStirred = false
    private var lastPointer: SIMD2<Float>?
    private let cell: Float

    /// One unit of the painted art in pixels.
    private var unit: Float { layout.height / 78 }

    init(settings: OceanSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        art = OceanArt(settings)
        waves = OceanWaves(height: layout.height)
        waves.take(settings)
        cell = max(2, layout.height / 12)
        ripples = [Float](repeating: 0, count: Int(layout.width / cell) + 3)
        ripplePush = ripples
        boatX = layout.width * (layout.isPreview ? 0.42 : 0.27)
        nextLeap = layout.isPreview ? 1 : 3
        fillGulls()
    }

    func apply(_ settings: OceanSettings) -> Bool {
        let old = self.settings
        // The painted pictures carry the light of the sky.
        guard old.skyTop == settings.skyTop, old.skyLow == settings.skyLow, old.light == settings.light, old.gulls == settings.gulls else { return false }
        self.settings = settings
        waves.take(settings)
        return true
    }

    private func fillGulls() {
        let count = Int((Float(settings.gulls) * (layout.isPreview ? 4 : 16)).rounded(.up))
        // Birds keep company: a few loose groups instead of an even spread.
        let groups = (0..<max(1, count / 4)).map { _ in random.float(0.05...0.95) * layout.width }
        for i in 0..<count {
            let x = groups[i % groups.count] + random.float(-2.4...2.4) * layout.height
            gulls.append(Gull(x: x, y: random.float(0.1...0.36) * layout.height, size: random.float(0.42...0.95), speed: random.float(0.16...0.3),
                              phase: random.float(), beat: random.float(1.5...2.1), turn: random.float(0.5...4), flaps: random.chance(0.6), seed: random.float(0...900)))
        }
    }

    // MARK: Movement

    func step(_ dt: Float, _ input: SceneInput) {
        let flow = dt * Float(settings.speed)
        waves.clock += flow
        if waves.clock > 7200 { waves.clock -= 7200 }
        beam += dt * 0.7
        if beam > 2 * .pi { beam -= 2 * .pi }
        stir(dt, input.pointer)
        sail(dt)
        fly(dt)
        leap(dt)
        spray(dt)
        strike(dt)
    }

    /// A small wave equation: neighbors pull each other level, so ripples run outward.
    private func stir(_ dt: Float, _ pointer: SIMD2<Float>?) {
        defer { lastPointer = pointer }
        if settings.ripples, let pointer, pointer.y > layout.height * 0.3 {
            let moved = lastPointer.map { simd_length(pointer - $0) } ?? 0
            let i = Int(pointer.x / cell)
            if ripples.indices.contains(i) {
                ripplePush[i] += (min(moved, 6) * 14 + 5 * sin(waves.clock * 7)) * dt * unit * 7
                isStirred = true
            }
        }
        guard isStirred else { return }
        rippleTime += dt
        guard rippleTime > 1 / 60 else { return }
        rippleTime = 0
        let last = ripples.count - 1
        var energy: Float = 0
        ripples.withUnsafeMutableBufferPointer { height in
            ripplePush.withUnsafeMutableBufferPointer { push in
                for i in 1..<last {
                    push[i] = (push[i] + (height[i - 1] + height[i + 1] - 2 * height[i]) * 9) * 0.982
                }
                for i in 1..<last {
                    height[i] = (height[i] + push[i] / 60) * 0.994
                    energy = max(energy, abs(height[i]))
                }
            }
        }
        isStirred = energy > 0.02
    }

    private func sail(_ dt: Float) {
        boatX += dt * layout.height * 0.045 * Float(settings.speed)
        if boatX > layout.width + layout.height { boatX = -layout.height }
        let slope = (waves.surface(at: boatX + 14 * unit, layer: 1) - waves.surface(at: boatX - 14 * unit, layer: 1)) / (28 * unit)
        boatTilt += (atan(slope) * 0.75 + 0.03 * sin(waves.clock * 0.9) - boatTilt) * min(1, dt * 2.5)
    }

    private func fly(_ dt: Float) {
        for i in gulls.indices {
            var gull = gulls[i]
            gull.turn -= dt
            if gull.turn < 0 {
                gull.flaps.toggle()
                gull.turn = gull.flaps ? random.float(1...3) : random.float(1.5...4.5)
            }
            // A glide starts only when the wings are level.
            if gull.flaps || gull.phase > 0.05 { gull.phase = (gull.phase + gull.beat * dt).truncatingRemainder(dividingBy: 1) }
            let lift = Noise.value(waves.clock * 0.22 + gull.seed, seed: 3)
            gull.x += layout.height * gull.speed * (1 + 0.3 * lift) * dt
            gull.y += ((0.2 + 0.13 * lift) * layout.height - gull.y) * 0.4 * dt
            if gull.x > layout.width + 40 { gull.x = -40 }
            gulls[i] = gull
        }
    }

    /// Now and then a few dolphins jump, or a whale shows its tail before it dives.
    private func leap(_ dt: Float) {
        nextLeap -= dt
        if nextLeap < 0, settings.animals {
            nextLeap = random.float(12...30)
            let isWhale = random.chance(0.3)
            var x = random.float(0.08...0.9) * layout.width
            if layout.isHidden(x, margin: -120) { x += layout.height * 8 }
            for i in 0..<(isWhale ? 1 : random.int(1..<4)) {
                leaps.append(Leap(x: x - Float(i) * random.float(24...40) * unit, time: 0, delay: Float(i) * random.float(0.25...0.6),
                                  size: random.float(0.8...1.05), isWhale: isWhale))
            }
        }
        for i in leaps.indices {
            if leaps[i].delay > 0 {
                leaps[i].delay -= dt
                if leaps[i].delay <= 0, !leaps[i].isWhale { splash(at: leaps[i].x, 9) }
                continue
            }
            leaps[i].time += dt / (leaps[i].isWhale ? 4.5 : 1.35)
            if leaps[i].time > 0.93, !leaps[i].hasLanded {
                leaps[i].hasLanded = true
                splash(at: leaps[i].x + (leaps[i].isWhale ? 0 : 62 * unit), leaps[i].isWhale ? 14 : 16)
            }
        }
        leaps.removeAll { $0.time >= 1 }
    }

    private func splash(at x: Float, _ count: Int) {
        let y = waves.surface(at: x, layer: 1)
        for _ in 0..<count {
            drops.append(Drop(position: SIMD2(x + random.float(-5...5) * unit, y), velocity: SIMD2(random.float(-22...22), random.float(-62 ... -20)) * unit,
                              size: random.float(0.5...1.4) * unit, life: 1))
        }
        let i = Int(x / cell)
        if ripples.indices.contains(i) {
            ripplePush[i] += 60 * unit
            isStirred = true
        }
    }

    private func spray(_ dt: Float) {
        // Wind tears drops off the highest crests.
        let wild = Float(settings.height * settings.chop) - 0.7
        if wild > 0, drops.count < 140 {
            for _ in 0..<2 {
                let x = random.float() * layout.width, layer = random.int(1..<3)
                guard waves.crest(at: x, layer: layer) > 0.95, random.chance(min(1, wild * 60 * dt)) else { continue }
                drops.append(Drop(position: SIMD2(x, waves.surface(at: x, layer: layer)), velocity: SIMD2(random.float(18...55), random.float(-26 ... -6)) * unit,
                                  size: random.float(0.4...1) * unit, life: random.float(0.5...1)))
            }
        }
        for i in drops.indices {
            drops[i].velocity.y += 82 * unit * dt
            drops[i].position += drops[i].velocity * dt
            drops[i].life -= dt * 0.75
        }
        drops.removeAll { $0.life <= 0 || $0.position.y > layout.height }
    }

    private func strike(_ dt: Float) {
        guard settings.lightning else { return flash = .zero }
        flashAge += dt
        nextFlash -= dt
        if nextFlash < 0 {
            nextFlash = random.float(7...18)
            flashAge = 0
            flash.x = random.float() * layout.width
        }
        // Two quick strokes, then the clouds go dark slowly.
        flash.y = 0.8 * exp(-flashAge * 7) + (flashAge > 0.18 ? 0.65 * exp(-(flashAge - 0.18) * 3.2) : 0)
    }

    // MARK: Drawing

    func draw(in frame: Frame) {
        let h = layout.height
        let lighthouse = SIMD2(layout.width * (layout.isPreview ? 0.74 : 0.64), h * 0.55)
        let lamp = lighthouse + SIMD2(1, -48.2) * unit * 0.76
        let uniforms = Uniforms(
            skyTop: settings.skyTop.simd, skyLow: settings.skyLow.simd, light: settings.light.simd,
            deep: settings.deep.simd, shallow: settings.shallow.simd, foam: settings.foamColor.simd,
            beam: SIMD4(lamp.x, lamp.y, beam, settings.lighthouse ? 1 : 0), flash: SIMD4(flash.x, flash.y, 0, 0),
            lamp: SIMD2(Float(settings.lampX) * layout.width, h * (0.46 - 0.4 * Float(settings.lampY))), clock: waves.clock,
            height: waves.amount, length: waves.length, chop: waves.chop,
            foamAmount: Float(settings.foam), glitter: Float(settings.glitter), glow: Float(settings.glow),
            clouds: Float(settings.clouds), stars: Float(settings.stars), aurora: Float(settings.aurora), haze: Float(settings.haze),
            isMoon: settings.moon ? 1 : 0, cell: cell, count: Int32(ripples.count)
        )
        frame.shader("oceanBack", uniforms, data: ripples)
        drawShore(in: frame)
        if settings.lighthouse {
            place(art.lighthouse, at: lighthouse, size: 0.76, in: frame)
            frame.shapes([.glow(lamp.x, lamp.y, 7 * unit, SIMD4(0.8, 0.62, 0.3, 0))])
        }
        drawLeaps(in: frame)
        if settings.boat {
            let y = waves.surface(at: boatX, layer: 1) + 5 * unit
            let size = art.boat.halfSize * Float(0.78 / OceanArt.scale) * unit
            frame.sprites(art.boat, [Sprite(center: SIMD2(boatX + sin(boatTilt) * size.y, y - size.y), halfSize: size, rotation: boatTilt)])
        }
        frame.shader("oceanFront", uniforms, data: ripples)
        drawDrops(in: frame)
        drawRain(in: frame)
        frame.sprites(art.gull, gulls.map { gull in
            Sprite(center: SIMD2(gull.x, gull.y), halfSize: art.gull.halfSize * Float(1 / OceanArt.scale) * unit * gull.size, alpha: 0.65 + 0.35 * gull.size,
                   rotation: 0.06 * sin(gull.seed + waves.clock), frame: Int(gull.phase * Float(OceanArt.gullFrames)) % OceanArt.gullFrames)
        })
    }

    /// Stands a picture on the water at `foot`, with its reflection below.
    private func place(_ sheet: SpriteSheet, _ picture: Int = 0, at foot: SIMD2<Float>, size: Float, flipped: Bool = false, in frame: Frame) {
        var half = sheet.halfSize * Float(1 / OceanArt.scale) * unit * size
        if flipped { half.x = -half.x }
        let shimmer = 0.03 * sin(waves.clock * 1.7 + foot.x)
        frame.sprites(sheet, [
            Sprite(center: SIMD2(foot.x, foot.y + half.y * 0.4 - 1), halfSize: SIMD2(half.x, -half.y * 0.4), alpha: 0.26 + shimmer, frame: picture),
            Sprite(center: SIMD2(foot.x, foot.y - half.y), halfSize: half, frame: picture),
        ])
    }

    private func drawShore(in frame: Frame) {
        let w = layout.width, h = layout.height, preview = layout.isPreview
        switch settings.shore {
        case .none: break
        case .palms:
            place(art.palms, at: SIMD2(w * (preview ? 0.76 : 0.7), h * 0.55), size: 0.92, in: frame)
            if !preview { place(art.palms, at: SIMD2(w * 0.05, h * 0.5), size: 0.5, flipped: true, in: frame) }
        case .cliffs:
            place(art.cliffs, 1, at: SIMD2(w * (preview ? 0.85 : 0.83), h * 0.495), size: 0.8, in: frame)
            if !preview {
                place(art.cliffs, 0, at: SIMD2(w * 0.1, h * 0.485), size: 0.55, flipped: true, in: frame)
                place(art.cliffs, 0, at: SIMD2(w * 0.58, h * 0.475), size: 0.4, in: frame)
            }
        case .ice:
            // Slowly drifting; the far ones are smaller and higher up.
            let bergs: [(x: Float, y: Float, size: Float, kind: Int)] = preview
                ? [(0.78, 0.5, 0.6, 1), (0.25, 0.57, 0.95, 0), (0.55, 0.53, 0.55, 3)]
                : [(0.05, 0.49, 0.4, 1), (0.16, 0.5, 0.5, 3), (0.29, 0.56, 0.95, 0), (0.38, 0.5, 0.45, 2), (0.6, 0.55, 0.85, 2), (0.67, 0.49, 0.45, 1), (0.78, 0.5, 0.5, 0), (0.93, 0.56, 1, 1)]
            for berg in bergs {
                let drift = sin(waves.clock * 0.01 + berg.x * 20) * h * 0.5
                let bob = sin(waves.clock * 0.6 + berg.x * 50) * unit * berg.size * 0.7
                place(art.ice, berg.kind, at: SIMD2(w * berg.x + drift, h * berg.y + bob), size: berg.size, in: frame)
            }
        }
    }

    private func drawLeaps(in frame: Frame) {
        for leap in leaps where leap.delay <= 0 {
            let sheet = leap.isWhale ? art.tail : art.dolphin
            let half = sheet.halfSize * Float(1 / OceanArt.scale) * unit * leap.size
            let base = waves.surface(at: leap.x, layer: 1)
            if leap.isWhale {
                // Up, a slow roll forward, and down.
                let up = sin(leap.time * .pi)
                frame.sprites(sheet, [Sprite(center: SIMD2(leap.x + leap.time * 10 * unit, base + half.y * (1.3 - 2.1 * up)), halfSize: half, rotation: (leap.time - 0.5) * 0.5)])
            } else {
                let x = leap.x + leap.time * 62 * unit, arc = 4 * leap.time * (1 - leap.time)
                frame.sprites(sheet, [Sprite(center: SIMD2(x, base + 11 * unit - arc * 36 * unit), halfSize: half, rotation: (leap.time - 0.5) * 2.1)])
            }
        }
    }

    /// Slanting streaks; each one starts somewhere else every time it falls.
    private func drawRain(in frame: Frame) {
        let count = Int(Float(settings.rain) * layout.width / layout.height * 6)
        guard count > 0 else { return }
        let color = settings.skyLow.mixed(with: .white, 0.4).simd(alpha: 0.3), h = layout.height
        frame.shapes((0..<count).map { i in
            let depth = Float(i % 7) / 6, seed = Float(i) * 0.618034, turn = waves.clock * (0.9 + 0.7 * depth) + seed * 7
            let fall = turn - turn.rounded(.down), spot = seed * 31 + turn.rounded(.down) * 0.377
            let at = SIMD2((spot - spot.rounded(.down)) * (layout.width + h) - fall * h * 0.35, (fall * 1.4 - 0.2) * h)
            return Shape.line(at, at + SIMD2(-0.24, 0.97) * h * (0.1 + 0.14 * depth), width: (0.6 + 0.5 * depth) * unit, color * (0.45 + 0.55 * depth))
        })
    }

    private func drawDrops(in frame: Frame) {
        let color = settings.foamColor.simd
        frame.shapes(drops.map { drop in
            var shape = Shape.line(drop.position, drop.position - drop.velocity * 0.02, width: drop.size, color * min(1, drop.life * 1.6) * 0.85)
            shape.softness = 0.6
            return shape
        })
    }
}

/// The wave shapes of Ocean.metal, for things that float on them.
struct OceanWaves {
    var clock: Float = 60
    let height: Float
    private(set) var amount: Float = 1, length: Float = 1, chop: Float = 0.5

    init(height: Float) { self.height = height }

    mutating func take(_ settings: OceanSettings) {
        amount = Float(settings.height)
        length = Float(settings.length)
        chop = Float(settings.chop)
    }

    /// Height in units of the layer's size; about 1 on a crest.
    func crest(at x: Float, layer: Int) -> Float {
        let sharp = 0.5 + 1.5 * chop
        var wavelength = height * (1.4 + 0.95 * Float(layer)) * length, share: Float = 0.62, sum: Float = 0
        for i in 0..<3 {
            let k = 6.2832 / wavelength, angle = k * x - sqrt(0.58 * height * k) * clock + Float(layer) * 2.1 + Float(i) * 1.7
            sum += share * (2 * exp(sharp * (sin(angle) - 1)) - 0.7)
            wavelength *= 0.53
            share *= 0.5
        }
        return sum * (0.5 + Self.noise(x / (height * 3.7) - clock * 0.06 + Float(layer) * 17))
    }

    /// Where the water is at `x`, in pixels from the top.
    func surface(at x: Float, layer: Int) -> Float {
        height * (0.575 + 0.125 * Float(layer)) - crest(at: x, layer: layer) * height * (0.026 + 0.03 * Float(layer)) * amount
    }

    private static func noise(_ x: Float) -> Float {
        func hash(_ i: Float) -> Float {
            var p = (i * 0.1031).fraction
            p *= p + 33.33
            return (p * (p + p)).fraction
        }
        let i = x.rounded(.down), f = x - i, a = hash(i)
        return a + (hash(i + 1) - a) * f * f * (3 - 2 * f)
    }
}

private extension Float {
    var fraction: Float { self - rounded(.down) }
}
