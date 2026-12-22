import simd

/// An owl on its bough, and a stag that walks out of the mist now and then.
@MainActor
struct FirefliesVisitors {
    private enum Pose { case away, walking, grazing, watching, leaving }

    private let layout: Layout, unit: Float
    private let tint: SIMD4<Float>, eyes: SIMD4<Float>
    /// Where the owl sits, if there is one.
    private let owl: SIMD2<Float>?
    private let hasStag: Bool, ground: Float
    private let owls: SpriteSheet, deer: SpriteSheet
    private var random = Random(seed: 67)

    private var clock: Float = 0
    private var look: Float = 0, lookGoal: Float = 0, untilLook: Float = 3
    private var blink: Float = -1, untilBlink: Float = 2

    private var pose = Pose.away
    private var x: Float = 0, facing: Float = 1, stride: Float = 0, pace: Float = 0
    private var bow: Float = 0, alpha: Float = 0, poseClock: Float = 0, wait: Float

    init(_ settings: FirefliesSettings, _ layout: Layout, unit: Float, owl: SIMD2<Float>?, ground: Float, ambient: SIMD4<Float>) {
        self.layout = layout
        self.unit = unit
        self.owl = owl
        self.ground = ground
        hasStag = settings.stag
        // Mostly grey: at night eyes hardly see color.
        let grey = (ambient.x + ambient.y + ambient.z) / 3
        tint = SIMD4(grey * 0.7 + ambient.x * 0.2, grey * 0.72 + ambient.y * 0.2, grey * 0.8 + ambient.z * 0.2, 1)
        eyes = SIMD4(1, 0.72, 0.16, 1)
        owls = FirefliesPictures.owl()
        deer = FirefliesPictures.deer()
        wait = layout.isPreview ? 0 : 5
    }

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?) {
        clock += dt
        if let owl { stepOwl(dt, pointer, owl) }
        if hasStag { stepStag(dt, pointer) }
    }

    private mutating func stepOwl(_ dt: Float, _ pointer: SIMD2<Float>?, _ owl: SIMD2<Float>) {
        untilLook -= dt
        if let pointer, abs(pointer.x - owl.x) < 160 * unit {
            // It never lets the pointer out of its sight.
            lookGoal = ((pointer.x - owl.x) / (30 * unit)).clamped(to: -1...1)
            untilLook = 1.5
        } else if untilLook < 0 {
            lookGoal = [-1, 0, 0, 1][random.int(0..<4)]
            untilLook = random.float(2.5...8)
        }
        look += (lookGoal - look) * min(1, 7 * dt)
        untilBlink -= dt
        if untilBlink < 0 {
            blink = 0
            untilBlink = random.chance(0.25) ? 0.35 : random.float(2...7)
        }
        if blink >= 0 {
            blink += dt
            if blink > 0.26 { blink = -1 }
        }
    }

    private mutating func stepStag(_ dt: Float, _ pointer: SIMD2<Float>?) {
        poseClock += dt
        func enter(_ next: Pose) { (pose, poseClock) = (next, 0) }
        var goalPace: Float = 0, goalBow: Float = 0.05
        switch pose {
        case .away:
            guard poseClock > wait else { return }
            facing = random.chance(0.5) ? 1 : -1
            var start = (layout.isPreview ? random.float(0.55...0.7) : random.float(0.12...0.9)) * layout.width
            if let notch = layout.notch, start > notch.lowerBound - 70 * unit, start < notch.upperBound + 70 * unit { start = notch.upperBound + 100 * unit }
            x = start
            alpha = 0
            enter(.walking)
        case .walking:
            goalPace = 1
            if poseClock > 5.5 { enter(.grazing) }
        case .grazing:
            goalBow = 1
            if poseClock > 7 { enter(.watching) }
        case .watching:
            goalBow = -0.12
            if poseClock > 4 { enter(random.chance(0.4) ? .grazing : .leaving) }
        case .leaving:
            goalPace = 1
            if poseClock > 6 {
                enter(.away)
                wait = random.float(18...45)
            }
        }
        if let pointer, abs(pointer.x - x) < 45 * unit, pose != .away, pose != .leaving {
            facing = pointer.x > x ? -1 : 1
            enter(.leaving)
        }
        pace += (goalPace - pace) * min(1, 2.5 * dt)
        bow += (goalBow - bow) * min(1, 1.8 * dt)
        alpha += ((pose == .leaving && poseClock > 2.5 ? 0 : 1) - alpha) * min(1, 0.9 * dt)
        x += facing * pace * 7.5 * unit * dt
        stride = (stride + pace * dt / 1.35).truncatingRemainder(dividingBy: 1)
    }

    // MARK: Drawing

    func draw(in frame: Frame) {
        if pose != .away { drawStag(in: frame) }
        if let owl { drawOwl(in: frame, owl) }
    }

    private func drawOwl(in frame: Frame, _ place: SIMD2<Float>) {
        let half = SIMD2<Float>(6.2, 7.23) * unit, breath = 1 + 0.012 * sin(clock * 1.9)
        var body = Sprite(center: place - SIMD2(0, half.y * 0.72), halfSize: half * SIMD2(breath, 1), frame: 0), head = body
        let isTurned = abs(look) > 0.45
        head.frame = isTurned ? 2 : 1
        head.halfSize.x = half.x * (look < 0 && isTurned ? -1 : 1)
        head.center.x += look * 0.5 * unit
        head.center.y -= 0.12 * unit * sin(clock * 1.9)
        body.tint = tint * 1.15
        body.tint.w = 1
        head.tint = body.tint
        frame.sprites(owls, [body, head])

        // Eyes: 48, 31 in the picture, on both sides of the beak.
        let open = blink < 0 ? 1 : abs(blink / 0.13 - 1), scale = half.x / 48, turn = isTurned ? (look < 0 ? -1 : 1) as Float : 0
        var parts: [Shape] = []
        for side: Float in [-1, 1] {
            let p = SIMD2(head.center.x + (turn * 8 + side * 10.5) * scale, head.center.y + (31.5 - 56) * scale), r = 5.4 * scale
            guard open > 0.12 else { continue }
            parts.append(.glow(p.x, p.y, r * 3.4, SIMD4(eyes.x, eyes.y, eyes.z, 0) * 0.22 * open))
            parts.append(Shape(center: p, halfSize: SIMD2(r, r * open), color: eyes, radius: r * open))
            parts.append(Shape(center: p + SIMD2(turn * r * 0.25, 0), halfSize: SIMD2(r * 0.52, min(r * 0.52, r * open)), color: SIMD4(0.03, 0.02, 0.02, 1), radius: min(r * 0.52, r * open)))
            if open > 0.7 { parts.append(.disc(p.x + r * 0.3, p.y - r * 0.35, r * 0.2, SIMD4(repeating: 0.9))) }
        }
        frame.shapes(parts)
    }

    private func drawStag(in frame: Frame) {
        let u = unit, fade = alpha * 0.92
        let coat = SIMD4(tint.x * 0.40, tint.y * 0.32, tint.z * 0.26, 1) * fade, far = SIMD4(coat.x * 0.6, coat.y * 0.6, coat.z * 0.6, coat.w)
        let sway = sin(stride * 4 * .pi) * 0.18 * pace, hip = SIMD2(x, ground - 9.2 * u + sway * u)
        /// One leg: thigh and shin meet at a joint that bends backwards behind and forwards in front.
        func leg(_ offset: Float, _ dx: Float, _ bend: Float, _ color: SIMD4<Float>) -> [Shape] {
            let t = (stride + offset).truncatingRemainder(dividingBy: 1), stance: Float = 0.64, reach: Float = 3.1 * pace
            // On the ground the hoof moves back steadily; in the air it swings forward in an arc.
            let forward = t < stance ? reach * (1 - 2 * t / stance) : reach * (-cos((t - stance) / (1 - stance) * .pi))
            let lift = t < stance ? 0 : sin((t - stance) / (1 - stance) * .pi) * 1.5 * pace
            let top = hip + SIMD2(dx * facing, 0.6) * u, hoof = SIMD2(top.x + forward * facing * u, ground - lift * u)
            let upper: Float = 4.7 * u, lower: Float = 4.7 * u, way = hoof - top, distance = min(simd_length(way), (upper + lower) * 0.999)
            let along = way / max(simd_length(way), 0.01), height = sqrt(max(0, upper * upper - distance * distance / 4))
            let joint = top + along * distance / 2 + SIMD2(along.y, -along.x) * height * bend * facing
            return [.line(top, (top + joint) / 2, width: 2.3 * u, color), .line(top, joint, width: 1.35 * u, color), .line(joint, hoof, width: 0.75 * u, color), .line(hoof, hoof + SIMD2(0.5 * facing, 0) * u, width: 0.8 * u, color * SIMD4(0.5, 0.5, 0.5, 1))]
        }
        frame.shapes(leg(0.5, -5.2, -1, far) + leg(0.75, 4.4, 0.55, far))
        let half = 8 * u
        var body = Sprite(center: hip + SIMD2(0, 0.4 * u), halfSize: SIMD2(half * facing, half), frame: 0)
        body.tint = SIMD4(tint.x * 0.72, tint.y * 0.72, tint.z * 0.75, 1) * fade
        // The neck hinges at the shoulder: (18, 84) in its picture.
        let angle = bow * 1.55 * facing, size: Float = 7.2 * u, c = cos(angle), s = sin(angle)
        let hinge = hip + SIMD2(5.0 * facing, -1.6) * u, arm = SIMD2((48 - 18) / 48 * size * facing, (48 - 84) / 48 * size)
        var neck = Sprite(center: hinge + SIMD2(arm.x * c - arm.y * s, arm.x * s + arm.y * c), halfSize: SIMD2(size * facing, size), rotation: angle, frame: 1)
        neck.tint = body.tint
        frame.sprites(deer, [neck, body])
        frame.shapes(leg(0, -4.6, -1, coat) + leg(0.25, 5.0, 0.55, coat))
    }
}
