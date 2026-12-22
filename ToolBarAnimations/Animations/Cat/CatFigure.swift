import Metal
import simd

/// Turns the pose of a cat into limbs in space and hands them to its shader.
extension CatActor {
    /// Must match CatLimb in Cat.metal.
    private struct Limb {
        var a: SIMD4<Float>, b: SIMD4<Float>, style: SIMD4<Float>
    }

    /// Must match CatLook in Cat.metal.
    private struct Look {
        var frame: SIMD4<Float>, head: SIMD4<Float>, forward: SIMD4<Float>, up: SIMD4<Float>, side: SIMD4<Float>, ears: SIMD4<Float>
        var base: SIMD4<Float>, second: SIMD4<Float>, third: SIMD4<Float>, eye: SIMD4<Float>
        var light: SIMD4<Float>, rim: SIMD4<Float>
    }

    private enum Part: Float { case torso, foreleg, hindleg, tail }

    /// Limbs relative to the spot where the cat stands: x right, y up, z to the viewer.
    private struct Figure {
        var limbs: [Limb] = []
        /// Directions of the body and of the head.
        var ahead: SIMD3<Float>, across: SIMD3<Float>, height: Float
        var head = SIMD3<Float>.zero, nose = SIMD3<Float>(1, 0, 0), crown = SIMD3<Float>(0, 1, 0), cheek = SIMD3<Float>(0, 0, 1)

        /// From the side view of the pose into space; `z` is the distance from the spine.
        func place(_ p: SIMD2<Float>, _ z: Float = 0) -> SIMD3<Float> { ahead * p.x + SIMD3(0, p.y + height, 0) + across * z }
        func onHead(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { head + (nose * x + crown * y + cheek * z) * 1.16 }

        mutating func add(_ part: Part, _ a: SIMD3<Float>, _ ra: Float, _ b: SIMD3<Float>, _ rb: Float, _ from: Float = 0, _ to: Float = 1, seed: Float = 0) {
            limbs.append(Limb(a: SIMD4(a, ra), b: SIMD4(b, rb), style: SIMD4(part.rawValue, from, to, seed)))
        }
    }

    // MARK: Pose

    /// Paw of the gait: it stands still on the ground, then swings forward in an arc.
    private func paw(_ home: Float, _ offset: Float, _ running: Float) -> SIMD2<Float> {
        let t = (gaitPhase + offset).truncatingRemainder(dividingBy: 1), stance = 0.66 - 0.17 * running
        let sweep = (9.8 + 9.5 * running) * stance
        if t < stance { return SIMD2(home + sweep * (0.5 - t / stance), 0) }
        let s = (t - stance) / (1 - stance), ease = s * s * (3 - 2 * s)
        return SIMD2(home + sweep * (ease - 0.5), sin(.pi * s) * (1.5 + 1.6 * running))
    }

    private func figure() -> Figure {
        var pose = pose
        let running = ((abs(speed) - 10) / 10).clamped(to: 0...1), beat = gaitPhase * 4 * Float.pi
        // Walk: hind, fore on one side, then the other. Trot: diagonal pairs.
        let foreNear = SIMD2(pose.fore.x, pose.fore.y) * (1 - gait) + paw(5.6, 0.25 + 0.25 * running, running) * gait
        let foreFar = SIMD2(pose.fore.z, pose.fore.w) * (1 - gait) + paw(6.0, 0.75 + 0.25 * running, running) * gait
        let hindNear = SIMD2(pose.hind.x, pose.hind.y) * (1 - gait) + paw(-5.6, 0, running) * gait
        let hindFar = SIMD2(pose.hind.z, pose.hind.w) * (1 - gait) + paw(-5.0, 0.5, running) * gait
        let bounce = (0.16 + 0.42 * running) * gait
        pose.hip.y += bounce * sin(beat)
        pose.chest.y += bounce * sin(beat + 1.3)
        pose.belly.y += bounce * 0.6 * sin(beat + 0.7)
        pose.head += SIMD2(0.18 * gait * sin(beat + 0.4), bounce * 0.45 * sin(beat + 1.9))
        let air = sin(breath) * (mood == .sleeping ? 0.15 : 0.07)
        pose.belly.y += air * 0.5
        pose.chest.y += air * 0.4
        pose.head.y += air * 0.5

        // The body turns through the front view, a little towards the viewer even in profile.
        let turned = (1 - facing) / 2, heading = 0.26 + turned * (.pi - 0.52)
        var figure = Figure(ahead: SIMD3(cos(heading), 0, sin(heading)), across: SIMD3(-sin(heading), 0, cos(heading)), height: height)

        // Hips and shoulders rock with the step.
        let rock = 0.35 * gait * sin(beat / 2), fluff = coat.second.w * 0.5
        let hip = figure.place(pose.hip, rock), belly = figure.place(pose.belly - SIMD2(0, 0.1)), chest = figure.place(pose.chest, -rock)
        figure.add(.torso, hip, pose.girth.x * 0.82 + fluff, belly, pose.girth.y * 0.86 * (1 + air * 0.35) + fluff, 0, 0.5)
        figure.add(.torso, belly, pose.girth.y * 0.86 * (1 + air * 0.35) + fluff, chest, pose.girth.z * 0.84 + fluff, 0.5, 0.92)
        turnHead(&figure, pose, turned)
        figure.add(.torso, chest + SIMD3(0, 0.3, 0), 2.3 + fluff, figure.onHead(-0.9, -0.5, 0), 1.45 + fluff * 0.7, 0.92, 1.12)

        for (paw, side) in [(foreNear, Float(1)), (foreFar, -1)] { addForeleg(&figure, pose, paw, side, -rock) }
        for (paw, side) in [(hindNear, Float(1)), (hindFar, -1)] { addHindleg(&figure, pose, paw, side, rock) }
        addTail(&figure)
        return figure
    }

    private func turnHead(_ figure: inout Figure, _ pose: CatPose, _ turned: Float) {
        let toRight = Float.pi / 2 - pose.face.x, yaw = toRight + turned * (.pi - 2 * toRight)
        let pitch = pose.face.y - (mood == .sleeping ? 0.25 : 0.05), flat = SIMD3(cos(yaw), 0, sin(yaw)), roll = pose.face.z
        let nose = flat * cos(pitch) + SIMD3(0, sin(pitch), 0), cheek = SIMD3(-sin(yaw), 0, cos(yaw)), crown = simd_cross(cheek, nose)
        figure.head = figure.place(pose.head)
        figure.nose = nose
        figure.crown = crown * cos(roll) + cheek * sin(roll)
        figure.cheek = cheek * cos(roll) - crown * sin(roll)
    }

    private func addForeleg(_ figure: inout Figure, _ pose: CatPose, _ paw: SIMD2<Float>, _ side: Float, _ rock: Float) {
        let shoulder = pose.chest + SIMD2(0.5, -0.9), raised = min(1, paw.y / 5)
        let wrist = paw + SIMD2(-0.35 - 0.9 * raised, 1.7 - 2.6 * raised), elbow = catJoint(shoulder, wrist, 4.1, 4.0, -1)
        let low = figure.place(wrist, side * 0.95), foot = figure.place(paw + SIMD2(0, 0.62), side * 0.95)
        figure.add(.foreleg, figure.place(shoulder, side * 1.30 + rock), 1.30, figure.place(elbow, side * 1.25), 0.74, 0, 0.4, seed: side + 2)
        figure.add(.foreleg, figure.place(elbow, side * 1.25), 0.74, low, 0.54, 0.4, 0.78, seed: side + 2)
        figure.add(.foreleg, low, 0.54, foot, 0.55, 0.78, 0.92, seed: side + 2)
        figure.add(.foreleg, foot, 0.55, foot + figure.ahead * 0.85 - SIMD3(0, 0.1, 0), 0.46, 0.92, 1, seed: side + 2)
    }

    private func addHindleg(_ figure: inout Figure, _ pose: CatPose, _ paw: SIMD2<Float>, _ side: Float, _ rock: Float) {
        let joint = pose.hip + SIMD2(0.3, -0.7), fold = pose.fold, airborne = min(1, paw.y / 3)
        let hock = paw + SIMD2(-1.5 - 1.6 * fold - 0.5 * airborne, 2.7 - 1.9 * fold - 0.8 * airborne), knee = catJoint(joint, hock, 4.3, 4.3, 1)
        // The knees of a sitting cat point outwards.
        let low = figure.place(hock, side * (1.1 + 0.5 * fold)), foot = figure.place(paw + SIMD2(0, 0.60), side * (1.1 + 0.6 * fold))
        figure.add(.hindleg, figure.place(joint, side * 1.25 + rock), 2.15, figure.place(knee, side * (1.35 + 0.6 * fold)), 0.95, 0, 0.42, seed: side + 5)
        figure.add(.hindleg, figure.place(knee, side * (1.35 + 0.6 * fold)), 0.90, low, 0.53, 0.42, 0.74, seed: side + 5)
        figure.add(.hindleg, low, 0.53, foot, 0.57, 0.74, 0.92, seed: side + 5)
        figure.add(.hindleg, foot, 0.55, foot + figure.ahead * 0.85 - SIMD3(0, 0.08, 0), 0.46, 0.92, 1, seed: side + 5)
    }

    private func addTail(_ figure: inout Figure) {
        let count = CatTail.segments, girth = 0.72 + coat.second.w * 0.9
        // A sleeping cat wraps its tail around the side that can be seen.
        let wrap: Float = mood == .sleeping ? (figure.across.z < 0 ? -1 : 1) * 3.6 : 0
        for i in 0..<count {
            let t = Float(i) / Float(count), next = Float(i + 1) / Float(count)
            figure.add(.tail, figure.place(tail.points[i], wrap * min(1, t * 2.5)), girth * (1 - 0.32 * t), figure.place(tail.points[i + 1], wrap * min(1, next * 2.5)), girth * (1 - 0.32 * next), t, next)
        }
    }

    // MARK: Drawing

    func draw(in frame: Frame, scale: Float, ground: Float, light: SIMD4<Float>, rim: SIMD4<Float>) {
        let figure = figure(), shut = blink < 0 ? 1 : abs(blink * 2 - 1)
        let fade = max(0.25, 1 - height / 9) * 0.5, reach = 2.5 + 4.2 * abs(figure.ahead.x)
        frame.shapes([Shape(center: SIMD2(x * scale, ground + 0.1 * scale), halfSize: SIMD2(reach, 0.25) * scale, color: SIMD4(0, 0, 0, fade), radius: 0.25 * scale, softness: 1.7 * scale)])

        var look = Look(
            frame: SIMD4(x * scale, ground, scale, Float(figure.limbs.count)), head: SIMD4(figure.head, pose.face.w * shut),
            forward: SIMD4(figure.nose, pupil), up: SIMD4(figure.crown, coat.second.w), side: SIMD4(figure.cheek, 0), ears: SIMD4(ears.x, ears.y, 0, 0),
            base: coat.base, second: coat.second, third: coat.third, eye: coat.eye, light: light, rim: rim
        )
        var low = SIMD2<Float>(repeating: 1e3), high = SIMD2<Float>(repeating: -1e3)
        for limb in figure.limbs {
            for end in [limb.a, limb.b] {
                low = simd_min(low, SIMD2(end.x, end.y) - end.w)
                high = simd_max(high, SIMD2(end.x, end.y) + end.w)
            }
        }
        low = simd_min(low, SIMD2(figure.head.x, figure.head.y) - 3.6)
        high = simd_max(high, SIMD2(figure.head.x, figure.head.y) + 4.4)
        let margin = 0.8 + coat.second.w
        var box = SIMD4(lowHalf: low - margin, highHalf: high + margin)
        let encoder = frame.encoder
        encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: "catVertex", fragment: "catFragment"))
        encoder.setVertexBytes(&look, length: MemoryLayout<Look>.stride, index: 1)
        encoder.setVertexBytes(&box, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
        encoder.setFragmentBytes(&look, length: MemoryLayout<Look>.stride, index: 1)
        figure.limbs.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 2) }
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        frame.shapes(whiskers(figure, scale: scale, ground: ground, light: light))
    }

    private func whiskers(_ figure: Figure, scale: Float, ground: Float, light: SIMD4<Float>) -> [Shape] {
        func onScreen(_ p: SIMD3<Float>) -> SIMD2<Float> { SIMD2((x + p.x) * scale, ground - p.y * scale) }
        let color = SIMD4(light.x, light.y, light.z, 1) * 0.30
        var shapes: [Shape] = []
        for side: Float in [-1, 1] where figure.cheek.z * side > -0.35 {
            for row: Float in [-1, 0, 1] {
                let root = onScreen(figure.onHead(2.05, -0.74 + 0.1 * row, side * 0.70)), middle = onScreen(figure.onHead(1.95, -0.68 + 0.30 * row, side * 1.9)), tip = onScreen(figure.onHead(1.4, -1.05 + 0.55 * row, side * 3.2))
                shapes.append(.line(root, middle, width: 0.7, color))
                shapes.append(.line(middle, tip, width: 0.5, color * 0.55))
            }
        }
        return shapes
    }
}
