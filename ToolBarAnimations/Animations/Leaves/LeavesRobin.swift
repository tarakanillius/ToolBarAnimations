import simd

/// A robin that drops in, hops about, pecks among the leaves and leaves again.
@MainActor
struct LeavesRobin {
    private enum State { case away, arriving, hopping, leaving }

    private let layout: Layout, unit: Float, tint: SIMD4<Float>
    private let sheet = LeavesPictures.robin()
    private var random = Random(seed: 31)
    private var state = State.away
    private var clock: Float = 0, wait: Float
    private var position = SIMD2<Float>.zero, start = SIMD2<Float>.zero, spot = SIMD2<Float>.zero
    private var facing: Float = 1, hop: Float = 1, peck: Float = 0, pause: Float = 0, stay: Float = 0

    init(_ layout: Layout, unit: Float, light: SIMD4<Float>) {
        self.layout = layout
        self.unit = unit
        tint = SIMD4(light.x, light.y, light.z, 1)
        wait = layout.isPreview ? 1 : 7
    }

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?, ground: (Float) -> Float) {
        clock += dt
        let u = unit
        if state == .hopping || state == .arriving, let pointer, simd_distance(pointer, position) < 30 * u { leave(pointer.x > position.x ? -1 : 1) }
        switch state {
        case .away:
            guard clock > wait else { return }
            var x = random.float(0.08...0.92) * layout.width
            if let notch = layout.notch, x > notch.lowerBound - 60 * u, x < notch.upperBound + 60 * u { x = notch.upperBound + 90 * u }
            spot = SIMD2(x, ground(x))
            facing = random.chance(0.5) ? 1 : -1
            start = SIMD2(x - facing * 90 * u, -14 * u)
            (state, clock, stay) = (.arriving, 0, random.float(9...16))
        case .arriving:
            let t = min(1, clock / 1.5), ease = 1 - (1 - t) * (1 - t)
            // It swoops in, brakes and settles.
            position = SIMD2(start.x + (spot.x - start.x) * ease, start.y + (spot.y - start.y) * t * t * (3 - 2 * t))
            if t >= 1 { (state, clock, hop, pause) = (.hopping, 0, 1, 0.8) }
        case .hopping:
            if hop < 1 {
                hop = min(1, hop + dt / 0.24)
                position.x += facing * 24 * u * dt
            } else {
                pause -= dt
                peck = max(0, peck - dt)
                if pause < 0 {
                    pause = random.float(0.25...1.3)
                    switch random.float() {
                    case ..<0.45: hop = 0
                    case ..<0.8: peck = 0.3; pause = 0.45
                    case ..<0.92: facing = -facing
                    default: break
                    }
                    if layout.isHidden(position.x + facing * 20 * u, margin: -20 * u) || position.x < 20 * u { facing = -facing }
                }
            }
            position.y = ground(position.x) - sin(.pi * hop) * 3.4 * u
            if clock > stay { leave(facing) }
        case .leaving:
            position += SIMD2(facing * (38 + 60 * clock), -(10 + 38 * clock)) * u * dt
            if position.y < -14 * u { (state, clock, wait) = (.away, 0, random.float(14...34)) }
        }
    }

    private mutating func leave(_ side: Float) {
        facing = side
        (state, clock) = (.leaving, 0)
    }

    func draw(in frame: Frame) {
        guard state != .away else { return }
        let isFlying = state == .arriving && clock < 1.42 || state == .leaving, half = 6.4 * unit
        let pose = isFlying ? 2 + Int(clock * 17) % 2 : peck > 0 ? 1 : 0
        var bird = Sprite(center: position - SIMD2(0, half * 0.62), halfSize: SIMD2(half * facing, half * 0.833), rotation: isFlying ? -0.25 * facing : 0, frame: pose)
        bird.tint = tint
        frame.sprites(sheet, [bird])
    }
}
