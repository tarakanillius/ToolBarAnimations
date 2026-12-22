import Foundation
import Metal
import simd

/// A look under water. Fish, schools and jellyfish swim between plants and corals that sway in
/// the current; the pond shows koi from above.
final class AquariumScene: ToolbarScene {
    typealias Settings = AquariumSettings

    static let info = SceneInfo(id: "aquarium", title: "Aquarium", symbol: "fish",
                                summary: "Fish with a mind of their own among corals, kelp and dancing light. They notice your pointer.", opacity: 0.96)

    /// Must match AquariumUniforms in Aquarium.h.
    private struct Uniforms {
        var top: SIMD4<Float>, deep: SIMD4<Float>, light: SIMD4<Float>
        var sand: SIMD4<Float>, plant: SIMD4<Float>, glow: SIMD4<Float>
        var clock: Float
        var rays: Float, caustics: Float
        var floor: Float
        var isPond: Float
        var isShadow: Float = 0
        var dark: Float
    }

    private struct Jelly {
        /// Must match AquariumJellyLook in AquariumLife.metal.
        struct Look {
            var color: SIMD4<Float>
            var center: SIMD2<Float>
            var halfSize: SIMD2<Float>
            var phase: Float, tilt: Float, fog: Float, seed: Float
        }

        var position: SIMD2<Float>, velocity = SIMD2<Float>.zero
        var size: Float, depth: Float
        var phase: Float, rate: Float
        let color: SIMD4<Float>
        var seed: Float
    }

    /// A speck that hangs in the water.
    private struct Mote {
        var x: Float, rise: Float, size: Float, seed: Float
    }

    private struct Bubble {
        var vent: Float, order: Float, size: Float, speed: Float, seed: Float
    }

    private struct Visitor {
        var isRay: Bool
        var x: Float, y: Float
        var direction: Float
        var phase: Float = 0
    }

    private struct Leaf {
        var position: SIMD2<Float>, size: Float
        var angle: Float, kind: Int, seed: Float
    }

    private var settings: AquariumSettings
    private let layout: Layout
    private let art: FishArt, reef: ReefArt
    /// Which kinds the sheet holds, and which of them swim alone.
    private let kinds: [Int], loners: [Int]
    private let plants: AquariumPlants
    private let fishBuffer: AquariumBuffer<AquariumFish.Look>
    private let jellyBuffer: AquariumBuffer<Jelly.Look>
    private var random = Random(seed: 5)
    private var fish: [AquariumFish] = []
    private var schools: [AquariumSchool] = []
    private var jellies: [Jelly] = []
    private var leaves: [Leaf] = []
    private var bubbles: [Bubble] = []
    private var motes: [Mote] = []
    /// Corals stand still, so their sprites are made once.
    private var corals: [Sprite] = []
    private var visitor: Visitor?
    private var nextVisitor: Float
    /// Rings on the pond: x, y, age, strength.
    private var rings: [SIMD4<Float>] = []
    private var nextRing: Float = 1
    private var ringPointer: SIMD2<Float>?
    private var clock: Float = 30

    private var unit: Float { layout.height / 78 }
    private var isPond: Bool { settings.place == .pond }

    init(settings: AquariumSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let isPond = settings.place == .pond, hasFloor = !isPond && settings.place != .open
        loners = switch settings.place {
        case .reef: [0, 1, 2, 3, 4, 5, 6]
        case .kelp: [9, 5, 9, 4]
        case .deep: [10, 10, 11, 10]
        case .pond: Array(0..<KoiPattern.all.count)
        case .open: [1, 2, 6, 4]
        }
        kinds = isPond ? loners : Array(Set(loners + [settings.place == .deep ? 10 : settings.place == .reef ? 7 : 8])).sorted()
        art = FishArt(kinds: kinds, koi: isPond)
        reef = ReefArt(corals: hasFloor && settings.corals > 0, lilies: isPond && settings.plants > 0, visitors: settings.visitors && !isPond)
        plants = AquariumPlants(settings, layout)
        fishBuffer = AquariumBuffer(capacity: 400)
        jellyBuffer = AquariumBuffer(capacity: 80)
        nextVisitor = layout.isPreview ? 200 : 2
        fill()
    }

    func apply(_ settings: AquariumSettings) -> Bool {
        let old = self.settings
        guard old.place == settings.place, old.fish == settings.fish, old.school == settings.school, old.jellies == settings.jellies, old.size == settings.size,
              old.speed == settings.speed, old.corals == settings.corals, old.plants == settings.plants, old.bubbles == settings.bubbles, old.visitors == settings.visitors else { return false }
        self.settings = settings
        return true
    }

    private func fill() {
        let w = layout.width, h = layout.height, span = w / h, size = Float(settings.size) * unit, preview: Float = layout.isPreview ? 1.6 : 1
        let count = Int((Float(settings.fish) * span * (isPond ? 1.35 : 0.95) * preview).rounded(.up))
        for i in 0..<count {
            let depth = pow(random.float(), 0.8), kind = loners[isPond ? i % loners.count : random.int(0..<loners.count)]
            // A loose spread, so no stretch of the bar stays empty for long.
            let x = (Float(i) + random.float()) / Float(count) * w
            var one = AquariumFish(position: SIMD2(x, random.float(0.2...0.75) * h), velocity: .zero, size: (isPond ? 20 + 11 * depth : 13 + 14 * depth) * random.float(0.8...1.2) * size, kind: kinds.firstIndex(of: kind) ?? 0, depth: depth,
                                   cruise: random.float(9...17) * unit * Float(settings.speed), heading: random.chance(0.5) ? 1 : -1, facing: 1, phase: random.float(0...6.28), seed: random.float(0...900))
            if isPond { one.heading = random.float(-0.5...0.5) + (random.chance(0.5) ? .pi : 0) } else { one.velocity.x = one.heading * one.cruise }
            one.facing = isPond ? 0 : one.heading
            if kind == 11 { one.size *= 1.25 }
            one.glow = kind >= 10 && !isPond ? 0.75 : 0
            fish.append(one)
        }
        fish.sort { $0.depth < $1.depth }

        if settings.school > 0, !isPond {
            let total = Int(Float(settings.school) * (layout.isPreview ? 26 : 130)), groups = layout.isPreview ? 1 : 3
            for i in 0..<groups {
                let kind = settings.place == .deep ? 10 : settings.place == .reef ? (i % 2 == 0 ? 7 : 6) : 8
                let starts: [Float] = layout.isPreview ? [0.45] : [0.32, 0.66, 0.9]
                schools.append(AquariumSchool(count: max(3, total * [5, 4, 3][i] / (groups == 1 ? 5 : 12)), kind: kinds.firstIndex(of: kind) ?? 0, size: (settings.place == .reef ? 8.5 : 9.5) * size, start: starts[i] * w,
                                              speed: Float(settings.speed), layout: layout, &random))
            }
        }
        if !isPond {
            let count = Int((Float(settings.jellies) * span * 0.85 * preview).rounded(.up))
            for i in 0..<count {
                let depth = pow(random.float(), 0.7), tint = random.float()
                let color = settings.glow.mixed(with: settings.light, Double(tint * tint) * 0.85).simd
                jellies.append(Jelly(position: SIMD2((Float(i) + random.float(0.1...0.9)) / Float(count) * w, random.float(0.3...0.85) * h), size: (8 + 23 * depth * depth) * random.float(0.8...1.15) * size, depth: depth,
                                     phase: random.float(0...6.28), rate: random.float(1.3...2), color: color, seed: random.float(0...100)))
            }
            jellies.sort { $0.depth < $1.depth }
            for _ in 0..<Int((Float(settings.bubbles) * span * 0.16).rounded(.up)) {
                let vent = random.float(0.02...0.98) * w
                for i in 0..<9 { bubbles.append(Bubble(vent: vent, order: Float(i), size: random.float(0.7...2.6) * unit, speed: random.float(0.15...0.2), seed: random.float(0...10))) }
            }
            for _ in 0..<Int(span * 1.1) { motes.append(Mote(x: random.float() * w, rise: random.float(0.003...0.009), size: random.float(0.8...1.9) * unit, seed: random.float(0...100))) }
            standCorals()
        } else {
            for _ in 0..<Int(Float(settings.plants) * span * 0.75 * preview) {
                let x = random.float() * w
                // Leaves gather in groups along the banks.
                for _ in 0..<random.int(1..<4) {
                    let edge: Float = random.chance(0.5) ? random.float(-0.08...0.16) : random.float(0.86...1.08)
                    leaves.append(Leaf(position: SIMD2(x + random.float(-34...34) * unit, edge * h), size: random.float(0.3...0.62) * unit, angle: random.float(0...6.28), kind: random.chance(0.2) ? 3 : random.int(0..<3), seed: random.float(0...100)))
                }
            }
            leaves.sort { ($0.kind == 3 ? 1 : 0) < ($1.kind == 3 ? 1 : 0) }
        }
        for _ in 0..<60 { step(1 / 20, SceneInput()) }
    }

    // MARK: Movement

    func step(_ dt: Float, _ input: SceneInput) {
        clock += dt * Float(settings.speed)
        if clock > 7200 { clock -= 7200 }
        let touch: Float = settings.touch == .scare ? 1 : settings.touch == .attract ? -0.6 : 0
        let floor = settings.place == .open ? layout.height : layout.height * 0.86
        for i in fish.indices {
            if isPond {
                fish[i].glide(dt, clock: clock, pointer: input.pointer, touch: touch, size: SIMD2(layout.width, layout.height), unit: unit)
            } else {
                fish[i].swim(dt, clock: clock, pointer: input.pointer, touch: touch, in: 0...floor, width: layout.width, unit: unit)
            }
        }
        for i in schools.indices { schools[i].step(dt, clock: clock + Float(i) * 211, pointer: input.pointer, touch: touch) }
        drift(dt, input.pointer, touch)
        visit(dt)
        if isPond { ripple(dt, input.pointer) }
    }

    /// Jellyfish jump up a little with every squeeze and sink in between.
    private func drift(_ dt: Float, _ pointer: SIMD2<Float>?, _ touch: Float) {
        let h = layout.height
        for i in jellies.indices {
            var jelly = jellies[i]
            jelly.phase += jelly.rate * dt * Float(settings.speed)
            if jelly.phase > 200 * .pi { jelly.phase -= 200 * .pi }
            let squeeze = max(0, cos(jelly.phase)), tilt = tilt(of: jelly)
            // Those that got too high rest longer.
            let effort = ((jelly.position.y / h - 0.05) * 1.5).clamped(to: 0.1...1.4)
            jelly.velocity += SIMD2(sin(tilt), -cos(tilt)) * squeeze * effort * 13 * unit * dt
            jelly.velocity += SIMD2(1.2 * Noise.value(clock * 0.05 + jelly.seed, seed: 21), 2.7) * unit * dt
            if let pointer, touch != 0 {
                let away = jelly.position - pointer, distance = simd_length(away) + 1
                if distance < 70 * unit { jelly.velocity += away / distance * (70 * unit - distance) * 0.7 * touch * dt }
            }
            jelly.velocity *= 1 - 0.7 * dt
            jelly.position += jelly.velocity * dt * Float(settings.speed)
            if jelly.position.y > h * 1.15 { jelly.velocity.y -= 9 * unit * dt }
            if jelly.position.x > layout.width + 40 * unit { jelly.position.x = -40 * unit } else if jelly.position.x < -40 * unit { jelly.position.x = layout.width + 40 * unit }
            jellies[i] = jelly
        }
    }

    private func tilt(of jelly: Jelly) -> Float { 0.6 * Noise.value(clock * 0.07 + jelly.seed, seed: 22) }

    private func visit(_ dt: Float) {
        guard settings.visitors, !isPond else { return visitor = nil }
        guard var guest = visitor else {
            nextVisitor -= dt
            if nextVisitor < 0 {
                nextVisitor = random.float(14...34)
                let direction: Float = random.chance(0.5) ? 1 : -1
                // It fades in from the blue somewhere along the bar instead of always at the ends.
                let start = direction > 0 ? random.float(-0.02...0.5) : random.float(0.5...1.02)
                visitor = Visitor(isRay: random.chance(0.5), x: start * layout.width, y: random.float(0.36...0.55) * layout.height, direction: direction)
            }
            return
        }
        guest.phase += dt * Float(settings.speed)
        guest.x += guest.direction * (guest.isRay ? 27 : 17) * unit * dt * Float(settings.speed)
        visitor = guest.phase > 46 || guest.x < -90 * unit || guest.x > layout.width + 90 * unit ? nil : guest
    }

    private func ripple(_ dt: Float, _ pointer: SIMD2<Float>?) {
        for i in rings.indices { rings[i].z += dt }
        rings.removeAll { $0.z > 2.6 }
        nextRing -= dt
        if nextRing < 0 {
            // A koi touches the surface, or something falls in.
            nextRing = random.float(1.2...4)
            let spot = fish.isEmpty || random.chance(0.4) ? SIMD2(random.float() * layout.width, random.float() * layout.height) : fish[random.int(0..<fish.count)].position
            rings.append(SIMD4(spot.x, spot.y, 0, random.float(0.5...1)))
        }
        if let pointer, rings.count < 14, simd_length(pointer - (ringPointer ?? SIMD2(-1e4, 0))) > 22 * unit {
            ringPointer = pointer
            rings.append(SIMD4(pointer.x, pointer.y, 0, 1))
        }
    }

    // MARK: Drawing

    func draw(in frame: Frame) {
        let floors: [AquariumSettings.Place: Float] = [.reef: 1, .kelp: 0.95, .deep: 0.85]
        var uniforms = Uniforms(
            top: settings.top.simd, deep: settings.deep.simd, light: settings.light.simd, sand: settings.sand.simd, plant: settings.plant.simd, glow: settings.glow.simd,
            clock: clock, rays: Float(settings.rays), caustics: Float(settings.caustics), floor: floors[settings.place] ?? 0, isPond: isPond ? 1 : 0, dark: settings.place == .deep ? 1 : 0.6
        )
        if settings.background { frame.shader(isPond ? "aquariumPond" : "aquariumBack", uniforms) }
        if isPond {
            let looks = fish.map { $0.look(isPond: true, unit: unit, deep: false) }
            uniforms.isShadow = 1
            drawFish(looks, uniforms, in: frame)
            uniforms.isShadow = 0
            drawFish(looks, uniforms, in: frame)
            drawLeaves(in: frame)
            frame.shader("aquariumSurface", uniforms, data: [Float(rings.count)] + rings.flatMap { [$0.x, $0.y, $0.z, $0.w] })
            return
        }

        let isDeep = settings.place == .deep, split = fish.firstIndex { $0.depth > 0.45 } ?? fish.count
        drawFish(fish[..<split].map { $0.look(isPond: false, unit: unit, deep: isDeep) }, uniforms, in: frame)
        drawVisitor(in: frame)
        drawPlants(plants.back, uniforms, in: frame)
        if let sheet = reef.corals { frame.sprites(sheet, corals) }
        drawJellies(uniforms, in: frame)
        drawFish(schools.flatMap(\.fish).map { $0.look(isPond: false, unit: unit, deep: isDeep) }, uniforms, in: frame)
        drawFish(fish[split...].map { $0.look(isPond: false, unit: unit, deep: isDeep) }, uniforms, in: frame)
        drawLures(in: frame)
        drawPlants(plants.front, uniforms, in: frame)
        drawWater(in: frame)
    }

    private func drawFish(_ looks: [AquariumFish.Look], _ uniforms: Uniforms, in frame: Frame) {
        let visible = looks.filter { !layout.isHidden($0.center.x, margin: $0.halfSize.x) && $0.center.x > -$0.halfSize.x * 1.5 && $0.center.x < layout.width + $0.halfSize.x * 1.5 }
        guard !visible.isEmpty else { return }
        let stored = fishBuffer.store(visible)
        frame.encoder.setFragmentTexture(art.sheet.texture, index: 0)
        frame.instances(vertex: "aquariumFishVertex", fragment: "aquariumFishFragment", stored.buffer, count: stored.count, vertexCount: 28, uniforms)
    }

    private func drawPlants(_ group: AquariumPlants.Group, _ uniforms: Uniforms, in frame: Frame) {
        // Leaves are short and need fewer bends than stems.
        frame.instances(vertex: "aquariumBladeVertex", fragment: "aquariumBladeFragment", group.stems, count: group.stemCount, vertexCount: 22, uniforms)
        frame.instances(vertex: "aquariumBladeVertex", fragment: "aquariumBladeFragment", group.leaves, count: group.leafCount, vertexCount: 14, uniforms)
    }

    private func drawJellies(_ uniforms: Uniforms, in frame: Frame) {
        guard !jellies.isEmpty else { return }
        let looks = jellies.map { jelly in
            Jelly.Look(color: jelly.color, center: jelly.position + SIMD2(0, jelly.size * 0.5), halfSize: SIMD2(jelly.size, jelly.size * 1.55), phase: jelly.phase, tilt: tilt(of: jelly),
                              fog: 0.6 * (1 - jelly.depth), seed: jelly.seed)
        }
        let stored = jellyBuffer.store(looks)
        frame.instances(vertex: "aquariumJellyVertex", fragment: "aquariumJellyFragment", stored.buffer, count: stored.count, vertexCount: 4, uniforms)
    }

    private func standCorals() {
        guard let sheet = reef.corals else { return }
        let water = settings.top.simd
        corals = plants.corals.filter { !layout.isHidden($0.x, margin: 30 * unit) }.map { coral in
            let half = sheet.halfSize / Float(ReefArt.scale) * coral.size
            var sprite = Sprite(center: SIMD2(coral.x, coral.y - half.y + 1), halfSize: SIMD2(coral.isFlipped ? -half.x : half.x, half.y), frame: coral.kind)
            // Far corals lose their warm colors first, as in real water.
            let near = 1 - coral.fog
            sprite.tint = SIMD4(near * 0.9 + water.x * coral.fog * 0.5, near * 0.92 + water.y * coral.fog * 0.7, near * 0.95 + water.z * coral.fog * 0.8, 1)
            return sprite
        }
    }

    private func drawVisitor(in frame: Frame) {
        guard let guest = visitor else { return }
        // Out of the blue and back into it.
        let fade = min(1, guest.phase / 4, (46 - guest.phase) / 4) * 0.94, size = 0.95 * unit * Float(settings.size)
        let y = guest.y + sin(guest.phase * 0.5) * 5 * unit, flip = guest.direction
        if guest.isRay, let sheet = reef.ray {
            let half = sheet.halfSize / Float(ReefArt.scale) * size, beat = guest.phase * 0.34
            frame.sprites(sheet, [Sprite(center: SIMD2(guest.x, y), halfSize: SIMD2(half.x * flip, half.y), alpha: fade, rotation: flip * 0.08 * cos(guest.phase * 0.5),
                                         frame: Int((beat - beat.rounded(.down)) * Float(ReefArt.rayFrames)))])
        } else if let sheet = reef.turtle {
            let half = sheet.halfSize / Float(ReefArt.scale) * size, tilt = flip * 0.09 * cos(guest.phase * 0.5), stroke = sin(guest.phase * 1.5)
            func part(_ kind: Int, _ x: Float, _ y0: Float, _ angle: Float, _ alpha: Float, _ scale: Float = 1) -> Sprite {
                // Flippers turn about their shoulder, 16 units above the middle of their picture.
                let own = flip * angle + tilt, drop = 16 * size * scale, c = cos(tilt), s = sin(tilt), at = SIMD2(x * flip, y0) * size
                let shoulder = SIMD2(guest.x + at.x * c - at.y * s, y + at.x * s + at.y * c)
                return Sprite(center: shoulder + SIMD2(-sin(own), cos(own)) * (kind == 0 ? 0 : drop), halfSize: SIMD2(half.x * flip, half.y) * scale, alpha: fade * alpha, rotation: own, frame: kind)
            }
            frame.sprites(sheet, [
                part(1, 9, 5, 0.25 - 0.75 * stroke, 0.7, 0.85),
                part(2, -16, 5, 0.5 + 0.3 * stroke, 0.75, 0.85),
                part(0, 0, 0, 0, 1),
                part(2, -18, 6, 0.75 - 0.3 * stroke, 1),
                part(1, 7, 7, 0.45 - 0.85 * stroke, 1),
            ])
        }
    }

    private func drawLeaves(in frame: Frame) {
        guard let sheet = reef.lilies, !leaves.isEmpty else { return }
        var shadows: [Sprite] = [], sprites: [Sprite] = []
        for leaf in leaves {
            let sway = SIMD2(sin(clock * 0.3 + leaf.seed), cos(clock * 0.23 + leaf.seed * 2)) * 1.6 * unit
            let half = sheet.halfSize / Float(ReefArt.scale) * leaf.size * (leaf.kind == 3 ? 0.8 : 1)
            var sprite = Sprite(center: leaf.position + sway, halfSize: half, rotation: leaf.angle + 0.06 * sin(clock * 0.2 + leaf.seed), frame: leaf.kind)
            sprites.append(sprite)
            sprite.center += SIMD2(4, 7) * unit
            sprite.tint = SIMD4(0, 0, 0, 0.38)
            if leaf.kind != 3 { shadows.append(sprite) }
        }
        frame.sprites(sheet, shadows)
        frame.sprites(sheet, sprites)
    }

    /// The hunter's lure lights the water in front of it.
    private func drawLures(in frame: Frame) {
        guard settings.place == .deep, let hunter = kinds.firstIndex(of: 11) else { return }
        var shapes: [Shape] = []
        for one in fish where one.kind == hunter {
            let half = SIMD2(one.size, one.size * Float(FishArt.height / FishArt.width)), pulse = 0.75 + 0.25 * sin(clock * 1.7 + one.seed)
            let tip = one.position + SIMD2(0.93 * one.facing, -0.47) * half
            shapes.append(.glow(tip.x, tip.y, 34 * unit, SIMD4(0.1, 0.36, 0.3, 0) * pulse * (0.4 + 0.6 * one.depth)))
            shapes.append(.glow(tip.x, tip.y, 5 * unit, SIMD4(0.6, 1, 0.9, 0) * pulse))
        }
        frame.shapes(shapes)
    }

    /// Bubbles that wobble up from the ground, and specks that hang in the water.
    private func drawWater(in frame: Frame) {
        let h = layout.height, light = settings.light.light()
        var shapes: [Shape] = []
        shapes.reserveCapacity(bubbles.count * 2 + motes.count)
        for bubble in bubbles where !layout.isHidden(bubble.vent) {
            // They come in bursts.
            guard bubble.order < 5 + 5 * sin(clock * 0.31 + bubble.vent) else { continue }
            let turn = clock * bubble.speed + bubble.seed, t = turn - turn.rounded(.down), size = bubble.size * (0.7 + 0.5 * t)
            let at = SIMD2(bubble.vent + sin(t * 17 + bubble.seed * 9) * 2.4 * unit + sin(clock * 0.5 + t * 3) * 5 * unit * t, h * (1 - t * 1.05))
            shapes.append(.ring(at.x, at.y, size, width: 0.9, light * 0.42))
            shapes.append(.glow(at.x - size * 0.35, at.y - size * 0.4, size * 0.75, light * 0.7))
        }
        let shine: Float = settings.place == .deep ? 0.75 : 0.3
        for mote in motes {
            let rise = clock * mote.rise + mote.seed
            shapes.append(.glow(mote.x + sin(clock * 0.2 + mote.seed) * 8 * unit, (rise.rounded(.up) - rise) * h, mote.size, light * shine))
        }
        frame.shapes(shapes)
    }
}
