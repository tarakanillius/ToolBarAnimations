import Foundation
import simd

/// One cat: what it wants, how it moves, and the numbers its shader needs.
/// Positions are cat units; `x` runs along the ground.
@MainActor
struct CatActor {
    enum Mood { case strolling, sitting, grooming, stretching, loafing, sleeping, stalking, leaping, batting }

    struct Coat {
        var base: SIMD4<Float>, second: SIMD4<Float>, third: SIMD4<Float>, eye: SIMD4<Float>
    }

    /// Must match CatBody in Cat.metal.
    struct Body {
        var frame: SIMD4<Float>, hipBelly: SIMD4<Float>, chestHead: SIMD4<Float>, girth: SIMD4<Float>
        var foreNear: (SIMD4<Float>, SIMD4<Float>), foreFar: (SIMD4<Float>, SIMD4<Float>)
        var hindNear: (SIMD4<Float>, SIMD4<Float>), hindFar: (SIMD4<Float>, SIMD4<Float>)
        var tail: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
        var face: SIMD4<Float>, mood: SIMD4<Float>
        var base: SIMD4<Float>, second: SIMD4<Float>, third: SIMD4<Float>, eye: SIMD4<Float>
        var light: SIMD4<Float>, rim: SIMD4<Float>
    }

    /// Limits of the world as the cat sees it.
    struct Stage {
        var width: Float
        /// Hidden behind the camera housing; no place to rest.
        var hidden: ClosedRange<Float>?
        var energy: Float, tempo: Float
        var chasesPointer: Bool, isPreview: Bool
    }

    private(set) var x: Float
    private(set) var mood = Mood.sitting
    private let coat: Coat, stage: Stage
    private var random: Random
    private var pose = CatPose.sit
    private var tail: CatTail

    private var clock: Float = 0, until: Float = 4
    private var speed: Float = 0, goal: Float?, gaitPhase: Float = 0, gait: Float = 0
    /// 1 faces right, -1 left; in between it is turning.
    private var facing: Float = 1, heading: Float = 1
    private var height: Float = 0, leapFrom: Float = 0, leapTo: Float = 0
    private var wasPlaying = 0, patience: Float = 0, hasStruck = false
    private var interest: SIMD2<Float>?
    private var breath: Float = 0, blink: Float = -1, untilBlink: Float = 3
    private var ears = SIMD2<Float>.zero, untilFlick: Float = 2, pupil: Float = 0.4
    private var isAwake: Bool { mood != .sleeping }

    init(coat: Coat, stage: Stage, x: Float, seed: UInt64, mood: Mood) {
        self.coat = coat
        self.stage = stage
        self.x = x
        random = Random(seed: seed)
        facing = random.chance(0.5) ? 1 : -1
        heading = facing
        self.mood = mood
        pose = Self.pose(for: mood)
        tail = CatTail(pose)
        until = mood == .sleeping ? 16 : random.float(1.5...4)
        if mood == .strolling { goal = place(random.float(40...90)) }
    }

    private static func pose(for mood: Mood) -> CatPose {
        switch mood {
        case .strolling: .stand
        case .sitting: .sit
        case .grooming: .groom
        case .stretching: .stretch
        case .loafing: .loaf
        case .sleeping: .sleep
        case .stalking: .stalk
        case .leaping: .leap
        case .batting: .bat
        }
    }

    // MARK: Decisions

    private mutating func begin(_ next: Mood, _ seconds: Float) {
        mood = next
        clock = 0
        until = seconds
        hasStruck = false
        if next != .strolling { goal = nil }
    }

    /// A visible place about `distance` away, in either direction.
    private mutating func place(_ distance: Float, avoiding other: Float? = nil) -> Float {
        let low: Float = min(18, stage.width / 2), high = max(low, stage.width - 18)
        for _ in 0..<8 {
            var spot = x + (random.chance(0.5) ? 1 : -1) * distance * random.float(0.6...1.2)
            if spot < low { spot = 2 * low - spot }
            if spot > high { spot = 2 * high - spot }
            spot = spot.clamped(to: low...high)
            if let hidden = stage.hidden, spot > hidden.lowerBound - 14, spot < hidden.upperBound + 14 { continue }
            if let other, abs(other - spot) < 26 { continue }
            return spot
        }
        return stage.width * 0.3
    }

    private mutating func decide(_ toy: CatToys, other: Float?) {
        if let hidden = stage.hidden, x > hidden.lowerBound - 12, x < hidden.upperBound + 12 {
            // Nobody sees it here, so it walks on into the open.
            begin(.strolling, 30)
            goal = heading > 0 ? hidden.upperBound + 34 : hidden.lowerBound - 34
            return
        }
        if mood == .sleeping { return begin(.stretching, 2.6) }
        if mood == .stretching, random.chance(0.5) { return begin(.sitting, random.float(3...7)) }
        let energy = stage.energy, wide: Float = stage.isPreview ? 26 : 95
        let plays = toy.kind != .none && abs(toy.position.x - x) < 190 && wasPlaying < 4
        let wishes: [(Mood, Float)] = [
            (.strolling, 0.8 + 1.1 * energy), (.sitting, mood == .sitting ? 0.2 : 1.1), (.grooming, mood == .sitting ? 1.2 : 0.2), (.stretching, 0.25),
            (.loafing, mood == .loafing ? 0 : 0.9 - 0.5 * energy), (.sleeping, mood == .loafing ? 1.6 - energy : 0.35 * (1 - energy)), (.batting, plays ? 0.4 + 3 * energy : 0),
        ]
        var rest = random.float() * wishes.reduce(0) { $0 + $1.1 }
        let wish = wishes.first {
            rest -= $0.1
            return rest <= 0
        }?.0 ?? .sitting
        if wish != .batting { wasPlaying = max(0, wasPlaying - 1) }
        switch wish {
        case .strolling:
            begin(.strolling, 30)
            goal = place(wide, avoiding: other)
        case .grooming: begin(wish, random.float(5...9))
        case .stretching: begin(wish, 2.6)
        case .loafing: begin(wish, random.float(9...18))
        case .sleeping: begin(wish, random.float(18...40))
        case .batting:
            // Go for the toy; `play` takes over from there.
            begin(.strolling, 12)
            wasPlaying = 1
            goal = toy.position.x
        default: begin(.sitting, random.float(4...9))
        }
    }

    /// Follows the pointer like a mouse on the wall: run, crouch, pounce, sit and stare.
    private mutating func hunt(_ dt: Float, _ pointer: SIMD2<Float>) {
        let away = pointer.x - x, distance = abs(away)
        if mood == .sleeping || mood == .loafing {
            if distance < 34 { begin(.stretching, mood == .sleeping ? 2.2 : 0.8) }
            return
        }
        guard distance < 240, mood != .leaping, mood != .stretching else { return }
        interest = pointer
        patience -= dt
        switch mood {
        case .stalking:
            if clock > 1.05 { leap(to: pointer.x - (away > 0 ? 7 : -7)) }
        case .strolling where distance > 17: goal = pointer.x
        case _ where distance > 26 && clock > 0.7:
            begin(.strolling, 20)
            goal = pointer.x
        case .strolling, .sitting:
            if patience < 0, distance > 5 {
                turn(towards: pointer.x)
                begin(.stalking, 3)
                patience = random.float(5...9)
            } else if mood == .strolling, distance < 12 {
                begin(.sitting, 4)
            } else if mood == .sitting, distance > 4, distance < 11, clock > 1.4 {
                turn(towards: pointer.x)
                begin(.batting, 0.9)
            }
        default: break
        }
    }

    private mutating func play(_ toy: inout CatToys) {
        let away = toy.position.x - x, distance = abs(away)
        guard toy.kind != .none else { return }
        // A toy that moves right in front of its nose is hard to ignore.
        let isTempting = distance < 22 && abs(toy.velocity.x) > 4 && (mood == .strolling || mood == .sitting) && clock > 1.5
        if wasPlaying == 0, isTempting, random.chance(stage.energy * 0.02) {
            wasPlaying = 1
            begin(.strolling, 8)
        }
        guard wasPlaying > 0 else { return }
        interest = toy.position
        switch mood {
        case .strolling:
            goal = toy.position.x
            if toy.kind == .yarn, distance < 10.5, abs(toy.velocity.x) < 22 {
                turn(towards: toy.position.x)
                begin(.batting, 0.85)
            } else if toy.kind == .butterfly, distance < 15 {
                turn(towards: toy.position.x)
                begin(.stalking, 2)
            }
        case .stalking where clock > 1.0: leap(to: x + away.clamped(to: -14...14))
        case .batting where !hasStruck && clock > 0.34:
            hasStruck = true
            if distance < 13 { toy.hit(SIMD2((away > 0 ? 1 : -1) * random.float(16...44), toy.kind == .yarn ? random.float(4...19) : 24)) }
        case .leaping where !hasStruck && clock > 0.3:
            hasStruck = true
            if distance < 12 { toy.hit(SIMD2((away > 0 ? 1 : -1) * 30, 30)) }
        default: break
        }
    }

    private mutating func leap(to spot: Float) {
        leapFrom = x
        leapTo = spot.clamped(to: min(8, stage.width)...max(stage.width - 8, min(8, stage.width)))
        begin(.leaping, 0.62)
    }

    private mutating func turn(towards spot: Float) {
        if abs(spot - x) > 1 { heading = spot > x ? 1 : -1 }
    }

    // MARK: Movement

    mutating func step(_ time: Float, _ pointer: SIMD2<Float>?, _ toy: inout CatToys, other: Float?) {
        let dt = time * stage.tempo
        clock += dt
        interest = nil
        if let pointer, stage.chasesPointer { hunt(dt, pointer) } else { play(&toy) }
        if clock > until {
            switch mood {
            case .leaping: begin(.stalking, 0.35)
            case .batting where wasPlaying > 0 && wasPlaying < 5:
                // After the ball again, until it gets boring.
                wasPlaying += 1
                begin(.strolling, 8)
            case .batting:
                wasPlaying = 0
                begin(.sitting, random.float(2...5))
            case .stalking where wasPlaying > 0 && wasPlaying < 4:
                wasPlaying += 1
                begin(.strolling, 6)
            case _ where wasPlaying >= 4:
                wasPlaying = 0
                begin(.sitting, 4)
            default: decide(toy, other: other)
            }
        }

        let before = speed, wasAt = x
        move(dt)
        settle(dt)
        let pull = SIMD2((x - wasAt) / max(dt, 1e-4) - before, 0) * facing
        tail.step(dt, pose, pull: SIMD2(pull.x * 0.5, 0), tempo: isAwake ? 1 : 0.4)
        live(dt)
    }

    private mutating func move(_ dt: Float) {
        var wanted: Float = 0
        if mood == .strolling, let goal {
            let way = goal - x, distance = abs(way), isEager = interest != nil
            if distance < (isEager ? 6 : 1.5) {
                if !isEager { until = 0 }
            } else {
                turn(towards: goal)
                // A far goal is worth a trot; the last steps are slow.
                let cruise: Float = isEager ? (distance > 26 ? 27 : 17) : distance > 70 ? 15 : 8.5
                wanted = min(cruise, 3 + distance * 1.1) * heading
            }
        }
        // It turns on the spot before it walks the other way.
        if heading * facing < 0.6 { wanted *= 0.15 }
        speed += (wanted - speed) * min(1, 4.5 * dt)
        facing += (heading - facing) * min(1, 8 * dt)
        if mood == .leaping {
            let t = min(1, clock / until)
            x = leapFrom + (leapTo - leapFrom) * t
            height = 5.4 * 4 * t * (1 - t)
        } else {
            x += speed * dt
            height = max(0, height - 60 * dt)
        }
        let running = ((abs(speed) - 10) / 10).clamped(to: 0...1), stride: Float = 9.8 + 9.5 * running
        gaitPhase = (gaitPhase + abs(speed) / stride * dt).truncatingRemainder(dividingBy: 1)
        gait += ((abs(speed) > 1.2 && mood != .leaping ? 1 : 0) - gait) * min(1, 9 * dt)
    }

    /// Blends towards the pose of the current mood and adds what is alive in it.
    private mutating func settle(_ dt: Float) {
        var goal = Self.pose(for: mood), rate: Float = 4.2
        switch mood {
        case .grooming:
            // Licks the paw, then wipes the ear with it.
            let lick = sin(clock * 7.5), wipe = smooth((sin(clock * 0.9) - 0.35) * 3)
            goal.head += SIMD2(0.25 * lick, 0.35 * lick) * (1 - wipe) + SIMD2(0.2, -0.3) * wipe
            goal.face.y += 0.05 * lick
            goal.face.z += 0.22 * wipe
            goal.fore.x += (0.2 * lick) * (1 - wipe) - 0.4 * wipe
            goal.fore.y += wipe * (4.2 + 1.3 * sin(clock * 5))
            rate = 7
        case .stretching:
            goal.chest.y += 0.4 * sin(clock * 2)
        case .stalking:
            // The famous wiggle before the jump.
            let wiggle = sin(clock * 21) * 0.45 * smooth(clock * 2 - 0.6)
            goal.hip += SIMD2(wiggle, abs(wiggle) * 0.4)
            rate = 8
        case .leaping:
            let t = clock / until
            if t > 0.55 {
                // Reaching for the ground again.
                let land = smooth((t - 0.55) / 0.45)
                goal.fore += (SIMD4(9.0, 0, 9.8, 0.6) - goal.fore) * land
                goal.hind += (SIMD4(-3.6, 2.2, -3.0, 3.0) - goal.hind) * land
                goal.chest.y -= 1.6 * land
            }
            rate = 13
        case .batting:
            // Raise the paw, strike, pull it back.
            let t = clock / until, swing = smooth(t * 3.2) * (1 - smooth((t - 0.62) * 3))
            goal.fore.x = 3.8 + 5.4 * swing * (t < 0.40 ? 0.55 : 1)
            goal.fore.y = 6.5 * swing * (t < 0.40 ? 1 : 0.38)
            rate = 15
        case .strolling where abs(speed) > 14: goal.tail = SIMD4(2.85, -0.06, -0.22, 0.12)
        default: break
        }
        if let interest, mood != .leaping, mood != .grooming {
            let eye = SIMD2(x + pose.head.x * facing, pose.head.y + height), way = interest - eye
            goal.face.x = (way.x * (heading > 0 ? 1 : -1) / 13).clamped(to: -0.45...1.05)
            goal.face.y = (way.y / 26).clamped(to: -0.24...0.24)
            goal.head.y += (way.y * 0.03).clamped(to: -0.6...0.6)
        } else if mood == .sitting || mood == .loafing {
            goal.face.x += 0.55 * Noise.value(breath * 0.09 + 3, seed: 4)
            goal.face.y += 0.08 * Noise.value(breath * 0.07, seed: 9)
        }
        // While it turns around it looks at the viewer.
        goal.face.x *= smooth(abs(facing) * 1.3 - 0.2)
        pose.approach(goal, 1 - exp(-rate * dt))
    }

    private func smooth(_ t: Float) -> Float {
        let t = t.clamped(to: 0...1)
        return t * t * (3 - 2 * t)
    }

    /// Breathing, blinking and ears.
    private mutating func live(_ dt: Float) {
        breath += dt * (mood == .sleeping ? 1.5 : 2.6)
        untilBlink -= dt
        if untilBlink < 0 {
            blink = 0
            untilBlink = random.float(2.2...7)
        }
        if blink >= 0 {
            blink += dt / (mood == .loafing ? 0.9 : 0.24)
            if blink > 1 { blink = -1 }
        }
        untilFlick -= dt
        if untilFlick < 0 {
            if random.chance(0.5) { ears.x = 1 } else { ears.y = 1 }
            untilFlick = random.float(1.5...6)
        }
        let back: Float = mood == .stalking ? 0.45 : 0
        ears += (SIMD2(repeating: back) - ears) * min(1, 6 * dt)
        pupil += ((interest != nil || mood == .stalking ? 1 : 0.38) - pupil) * min(1, 3 * dt)
    }

    /// Top of the back, for a butterfly to land on.
    var perch: SIMD2<Float> { SIMD2(x + (pose.hip.x + 1) * facing, pose.hip.y + 4.6) }
    /// Just above the head, where dreams rise.
    var dreams: SIMD2<Float>? { mood == .sleeping && clock > 3 ? SIMD2(x + (pose.head.x + 2) * facing, pose.head.y + 5) : nil }

    // MARK: Drawing

    /// Paw of the gait: it stands still on the ground, then swings forward in an arc.
    private func paw(_ home: Float, _ offset: Float, _ running: Float) -> SIMD2<Float> {
        let t = (gaitPhase + offset).truncatingRemainder(dividingBy: 1), stance = 0.66 - 0.17 * running
        let sweep = (9.8 + 9.5 * running) * stance
        if t < stance { return SIMD2(home + sweep * (0.5 - t / stance), 0) }
        let s = (t - stance) / (1 - stance), ease = s * s * (3 - 2 * s)
        return SIMD2(home + sweep * (ease - 0.5), sin(.pi * s) * (1.5 + 1.6 * running))
    }

    func body(scale: Float, ground: Float, light: SIMD4<Float>, rim: SIMD4<Float>) -> Body {
        var pose = pose
        let running = ((abs(speed) - 10) / 10).clamped(to: 0...1), beat = gaitPhase * 4 * Float.pi
        // Walk: hind, fore on one side, then the other. Trot: diagonal pairs.
        let foreNear = SIMD2(pose.fore.x, pose.fore.y) * (1 - gait) + paw(5.6, 0.25 + 0.25 * running, running) * gait
        let foreFar = SIMD2(pose.fore.z, pose.fore.w) * (1 - gait) + paw(6.0, 0.75 + 0.25 * running, running) * gait
        let hindNear = SIMD2(pose.hind.x, pose.hind.y) * (1 - gait) + paw(-5.6, 0, running) * gait
        let hindFar = SIMD2(pose.hind.z, pose.hind.w) * (1 - gait) + paw(-5.0, 0.5, running) * gait
        let bounce = (0.20 + 0.42 * running) * gait
        pose.hip.y += bounce * sin(beat)
        pose.chest.y += bounce * sin(beat + 1.3)
        pose.belly.y += bounce * 0.6 * sin(beat + 0.7)
        pose.head += SIMD2(0.18 * gait * sin(beat + 0.4), bounce * 0.45 * sin(beat + 1.9))
        let air = sin(breath) * (mood == .sleeping ? 0.15 : 0.07)
        pose.belly.y += air * 0.5
        pose.chest.y += air * 0.4
        pose.head.y += air * 0.5

        let lift = SIMD2(0, height)
        func pack(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD4<Float> { SIMD4(a.x, a.y + lift.y, b.x, b.y + lift.y) }
        func foreleg(_ paw: SIMD2<Float>, _ dx: Float) -> (SIMD4<Float>, SIMD4<Float>) {
            let shoulder = pose.chest + SIMD2(0.5 + dx, -0.9), raised = min(1, paw.y / 5)
            let wrist = paw + SIMD2(-0.35 - 0.6 * raised, 1.7 - 1.2 * raised)
            return (pack(shoulder, catJoint(shoulder, wrist, 4.1, 4.0, -1)), pack(wrist, paw))
        }
        func hindleg(_ paw: SIMD2<Float>, _ dx: Float) -> (SIMD4<Float>, SIMD4<Float>) {
            let joint = pose.hip + SIMD2(0.3 + dx, -0.7), fold = pose.fold, airborne = min(1, paw.y / 3)
            let hock = paw + SIMD2(-1.5 - 1.6 * fold - 0.5 * airborne, 2.7 - 1.9 * fold - 0.8 * airborne)
            return (pack(joint, catJoint(joint, hock, 4.3, 4.3, 1)), pack(hock, paw))
        }
        let t = tail.points
        func pair(_ i: Int) -> SIMD4<Float> { SIMD4(t[i].x, t[i].y + height, t[i + 1].x, t[i + 1].y + height) }
        let shut = blink < 0 ? 1 : abs(blink * 2 - 1), side: Float = facing < 0 ? -1 : 1
        return Body(
            frame: SIMD4(x * scale, ground, scale, side * max(0.42, abs(facing))),
            hipBelly: pack(pose.hip, pose.belly), chestHead: pack(pose.chest, pose.head),
            girth: SIMD4(pose.girth.x, pose.girth.y * (1 + air * 0.35), pose.girth.z, 0.95 + coat.second.w * 0.9),
            foreNear: foreleg(foreNear, 0), foreFar: foreleg(foreFar, 0.5), hindNear: hindleg(hindNear, 0), hindFar: hindleg(hindFar, 0.6),
            tail: (pair(0), pair(2), pair(4), pair(6), pair(8)),
            face: SIMD4(pose.face.x, pose.face.y, pose.face.z, pose.face.w * shut), mood: SIMD4(ears.x, ears.y, pupil, mood == .sleeping ? 1 : 0),
            base: coat.base, second: coat.second, third: coat.third, eye: coat.eye, light: light, rim: rim
        )
    }

    /// Soft shade under the body and the paws.
    func shadow(scale: Float, ground: Float) -> [Shape] {
        let fade = max(0.25, 1 - height / 9) * 0.42
        return [Shape(center: SIMD2((x + 0.3 * facing) * scale, ground + 0.1 * scale), halfSize: SIMD2(6.2 * max(0.4, abs(facing)), 0.25) * scale, color: SIMD4(0, 0, 0, fade), radius: 0.25 * scale, softness: 1.9 * scale)]
    }

    func draw(in frame: Frame, scale: Float, ground: Float, light: SIMD4<Float>, rim: SIMD4<Float>) {
        frame.shapes(shadow(scale: scale, ground: ground))
        let body = body(scale: scale, ground: ground, light: light, rim: rim), reach = SIMD2<Float>(25, 29) * scale
        let box = SIMD4(x * scale - reach.x, ground - reach.y, x * scale + reach.x, ground + 1.5 * scale)
        frame.moving(vertex: "catVertex", fragment: "catFragment", [box], vertexCount: 4, body)
    }
}
