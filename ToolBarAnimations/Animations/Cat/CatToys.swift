import CoreGraphics
import Foundation
import simd

/// Things a cat likes: a ball of yarn and a butterfly. Positions are cat units on the ground.
@MainActor
struct CatToys {
    enum Toy: String, Codable, CaseIterable, Sendable {
        case none, yarn, butterfly
    }

    /// Must match CatYarn in CatToys.metal.
    private struct Yarn {
        var place: SIMD4<Float>, color: SIMD4<Float>, light: SIMD4<Float>
    }

    let kind: Toy
    private(set) var position: SIMD2<Float>
    private(set) var velocity = SIMD2<Float>.zero
    /// Set by a sleepy cat: the butterfly rests here.
    var perch: SIMD2<Float>?

    private static let radius: Float = 2.7
    private let width: Float, ceiling: Float
    /// Behind the camera housing nobody sees a toy, so none stays there.
    private let hidden: ClosedRange<Float>?
    private var angle: Float = 0, clock: Float = 0, goal: SIMD2<Float>, fright: Float = 0
    private var trail: [SIMD2<Float>] = []
    private var random = Random(seed: 29)
    private let wing: SpriteSheet?

    init(_ kind: Toy, x: Float, width: Float, ceiling: Float, hidden: ClosedRange<Float>? = nil, color: RGBA) {
        self.kind = kind
        self.width = width
        self.ceiling = ceiling
        self.hidden = hidden
        position = SIMD2(x, kind == .yarn ? Self.radius : ceiling * 0.7)
        goal = position
        trail = (0..<14).map { SIMD2(x - Float($0) * 1.1, 0.25) }
        wing = kind == .butterfly ? Self.paintWing(color) : nil
    }

    mutating func hit(_ push: SIMD2<Float>) {
        velocity = push
        fright = 1.4
    }

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?) {
        clock += dt
        switch kind {
        case .none: break
        case .yarn: roll(dt, pointer)
        case .butterfly: fly(dt)
        }
    }

    private mutating func roll(_ dt: Float, _ pointer: SIMD2<Float>?) {
        if let pointer {
            let away = position - pointer, distance = simd_length(away)
            if distance < 5, distance > 0.1 { velocity.x += away.x / distance * (5 - distance) * 60 * dt }
        }
        velocity.y -= 90 * dt
        position += velocity * dt
        angle += velocity.x / Self.radius * dt
        if position.y < Self.radius {
            position.y = Self.radius
            velocity.y = velocity.y < -7 ? -velocity.y * 0.42 : 0
        }
        if position.y <= Self.radius + 0.01 { velocity.x -= velocity.x * min(1, 0.75 * dt) }
        if abs(velocity.x) < 0.3 { velocity.x = 0 }
        if let hidden, position.x > hidden.lowerBound - 6, position.x < hidden.upperBound + 6, abs(velocity.x) < 30 {
            velocity.x += (velocity.x < 0 ? -1 : 1) * 80 * dt
        }
        if position.x < 6 { velocity.x = abs(velocity.x) + 4 * dt }
        if position.x > width - 6 { velocity.x = -abs(velocity.x) - 4 * dt }
        position.x = position.x.clamped(to: min(4, width)...max(width - 4, min(4, width)))
        // The loose end of the thread follows like a rope on the floor.
        trail[0] = SIMD2(position.x - (velocity.x < 0 ? -1 : 1) * 0.6, position.y - Self.radius + 0.35)
        for i in 1..<trail.count {
            let way = trail[i] - trail[i - 1], length = max(0.01, simd_length(way))
            if length > 1.1 { trail[i] = trail[i - 1] + way / length * 1.1 }
            trail[i].y += (0.25 - trail[i].y) * min(1, 8 * dt)
        }
    }

    private mutating func fly(_ dt: Float) {
        fright = max(0, fright - dt)
        if fright > 0 { perch = nil }
        let isLanding = perch != nil
        if let perch { goal = perch } else if simd_distance(goal, position) < 4 {
            let side = random.chance(0.5) ? Float(1) : -1
            goal = SIMD2((position.x + side * random.float(10...60)).clamped(to: min(8, width)...max(width - 8, min(8, width))), ceiling * random.float(0.45...0.88))
            if let hidden, hidden.contains(goal.x) { goal.x = side > 0 ? hidden.upperBound + 12 : hidden.lowerBound - 12 }
        }
        let way = goal - position, distance = max(0.01, simd_length(way)), calm = isLanding ? min(1, distance / 10) : 1
        let drift = SIMD2(Noise.value(clock * 1.4), Noise.value(clock * 1.9 + 50)) * 15 * calm
        let wanted = way / distance * (15 + 26 * fright) * max(isLanding ? 0.15 : 1, calm) + drift + SIMD2(0, 20 * fright)
        velocity += (wanted - velocity) * min(1, 3.5 * dt)
        if isLanding, distance < 0.8 { velocity = way * 6 }
        position += velocity * dt
        position.y = position.y.clamped(to: 1...max(2, ceiling))
    }

    // MARK: Drawing

    func draw(in frame: Frame, ground: Float, scale: Float, color: SIMD4<Float>, light: SIMD4<Float>) {
        let place = SIMD2(position.x * scale, ground - position.y * scale)
        switch kind {
        case .none: break
        case .yarn:
            let shade = SIMD4(color.x * light.x * 0.8, color.y * light.y * 0.8, color.z * light.z * 0.8, 1)
            let points = trail.enumerated().map { i, p in SIMD2(p.x * scale, ground - (p.y + 0.22 * sin(Float(i) * 1.3)) * scale) }
            var strokes = [Shape(center: SIMD2(place.x, ground), halfSize: SIMD2(Self.radius * 0.7, 0.2) * scale, color: SIMD4(0, 0, 0, 0.42), radius: 0.2 * scale, softness: 1.6 * scale)]
            for (a, b) in zip(points, points.dropFirst()) { strokes.append(.line(a, b, width: max(1, 0.42 * scale), shade)) }
            frame.shapes(strokes)
            frame.moving(vertex: "catYarnVertex", fragment: "catYarnFragment", [SIMD4<Float>.zero], vertexCount: 4, Yarn(place: SIMD4(place.x, place.y, Self.radius * scale, -angle), color: color, light: light))
        case .butterfly:
            guard let wing else { return }
            let isResting = perch != nil && simd_length(velocity) < 6
            let flap = isResting ? 0.30 + 0.28 * sin(clock * 1.6) : 0.62 + 0.42 * sin(clock * 38), size = 2.9 * scale, lean = (velocity.x / 60).clamped(to: -0.5...0.5)
            var sprites: [Sprite] = []
            for side: Float in [-1, 1] {
                let half = SIMD2(size * 0.5 * flap, size * 0.5), c = cos(lean), s = sin(lean), dx = side * half.x
                var sprite = Sprite(center: place + SIMD2(dx * c, dx * s), halfSize: SIMD2(half.x * side, half.y), rotation: lean)
                sprite.tint = SIMD4(light.x, light.y, light.z, 1)
                sprites.append(sprite)
            }
            frame.sprites(wing, sprites)
            frame.shapes([.line(place + SIMD2(0, -0.8) * scale, place + SIMD2(0, 0.9) * scale, width: max(1, 0.42 * scale), SIMD4(0.10, 0.07, 0.06, 1))])
        }
    }

    /// The right pair of wings, hinged at the left edge.
    private static func paintWing(_ color: RGBA) -> SpriteSheet {
        SpriteSheet(count: 1, width: 48, height: 56) { context, _ in
            let dark = RGBA(0.10, 0.06, 0.08)
            let lower = CGPath.make {
                $0.move(to: CGPoint(x: 1, y: 30))
                $0.addCurve(to: CGPoint(x: 26, y: 53), control1: CGPoint(x: 38, y: 26), control2: CGPoint(x: 42, y: 48))
                $0.addCurve(to: CGPoint(x: 1, y: 34), control1: CGPoint(x: 14, y: 55), control2: CGPoint(x: 6, y: 46))
            }
            let upper = CGPath.make {
                $0.move(to: CGPoint(x: 1, y: 28))
                $0.addCurve(to: CGPoint(x: 43, y: 4), control1: CGPoint(x: 8, y: 14), control2: CGPoint(x: 26, y: 2))
                $0.addCurve(to: CGPoint(x: 1, y: 33), control1: CGPoint(x: 50, y: 18), control2: CGPoint(x: 34, y: 36))
            }
            for path in [lower, upper] {
                context.fill(path, [color.lighter(0.45), color, color.darker(0.25), dark], around: CGPoint(x: 0, y: 30), radius: 48)
                context.stroke(path, dark, width: 2.4)
            }
            for (x, y) in [(40.0, 9.0), (39, 15), (35, 21), (29, 47), (33, 42)] { context.dot(x, y, 1.5, .white) }
        }
    }
}
