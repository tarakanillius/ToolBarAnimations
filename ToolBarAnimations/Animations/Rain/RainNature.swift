import CoreGraphics
import Foundation

extension RainPainter {
    mutating func jungle() {
        let leaf = RGBA(0.05, 0.16, 0.08)
        for layer in 0..<4 {
            let haze = [0.74, 0.52, 0.28, 0.06][layer], tone = hazed(leaf, haze)
            if layer < 3 {
                // Trunks that reach out of the picture, with vines between them.
                var x = pick(-10, 20)
                while x < width {
                    let w = pick(2, 4) * (1 + Double(layer) * 0.7), lean = pick(-5, 5)
                    shape([(x - w * 0.5, 0), (x + w * 0.5, 0), (x + lean + w * 0.8, ground + 1), (x + lean - w * 0.8, ground + 1)], tone.mixed(with: RGBA(0.2, 0.15, 0.1), 0.25))
                    line([(x - w * 0.3, 0), (x + lean - w * 0.5, ground)], w * 0.18, tone.mixed(with: settings.light, 0.16))
                    line([(x + w * 0.35, 0), (x + lean + w * 0.55, ground)], w * 0.3, tone.mixed(with: .black, 0.28))
                    // Roots spread like fins.
                    for side in [-1.0, 1] { shape([(x + lean + side * w * 0.5, ground - w * 2.2), (x + lean + side * w * 2, ground + 1), (x + lean, ground + 1)], tone.mixed(with: .black, side < 0 ? 0.05 : 0.2)) }
                    if random.chance(0.5) {
                        let far = x + pick(20, 60), sag = pick(14, 36)
                        line((0...10).map { i in let t = Double(i) / 10; return (x + (far - x) * t, 4 * sag * t * (1 - t) - 2) }, 0.7, tone.mixed(with: .black, 0.2))
                    }
                    x += pick(30, 90) * (1 + Double(layer) * 0.4)
                }
            }
            let tones = (0..<10).map { tone.mixed(with: $0 > 4 ? settings.light : .black, abs(Double($0) / 9 - 0.5) * 0.46) }
            // Crowns above and bushes below leave a hazy gap in the middle.
            for _ in 0..<Int(width / [2, 1.8, 1.9, 4][layer]) {
                let x = pick(-10, width + 10), size = pick(2.6, 6.4) * (1 + Double(layer) * 0.2), dome = Double(Noise.fractal(Float(x) / 40, seed: UInt32(layer + 40)))
                let isCrown = random.chance(layer == 3 ? 0.3 : 0.55), depth = pick(0, 1)
                let y = isCrown ? depth * (13 + 11 * dome) - 1 : ground + 1 - depth * (11 + 9 * dome) * (layer == 3 ? 0.55 : 1)
                // Sprays of leaves: pale where light comes in, dark underneath.
                let light = isCrown ? 1 - depth : depth, color = tones[min(9, max(0, Int(light * 9 + pick(-0.6, 1.4))))], tilt = pick(-0.7, 0.7)
                context.move(to: CGPoint(x: x - size, y: y + tilt * size * 0.4))
                context.addQuadCurve(to: CGPoint(x: x + size, y: y - tilt * size * 0.5), control: CGPoint(x: x - size * 0.1, y: y - size * 0.8))
                context.addQuadCurve(to: CGPoint(x: x - size, y: y + tilt * size * 0.4), control: CGPoint(x: x + size * 0.2, y: y + size * 0.75))
                context.setFillColor(color.cgColor)
                context.fillPath()
            }
            fall(CGRect(x: 0, y: ground - 34, width: width, height: 34), settings.skyLow.withAlpha(0), settings.skyLow.withAlpha(0.3 - 0.08 * Double(layer)))
        }
        // Big wet leaves close to us, some rising from the ground and some hanging in.
        var x = pick(0, 40)
        while x < width {
            let hangs = random.chance(0.3), count = random.int(4..<8), size = pick(18, 32)
            for i in 0..<count {
                let spread = (Double(i) + 0.5) / Double(count) * 2 - 1
                bigLeaf(x + spread * 3, hangs ? -4 : ground + 3, angle: (hangs ? .pi / 2 : -.pi / 2) + spread * 1.15 * (hangs ? -1 : 1), length: size * pick(0.7, 1.1), RGBA(0.06, pick(0.24, 0.4), 0.1))
            }
            x += pick(70, 210)
        }
    }

    private mutating func bigLeaf(_ x: Double, _ y: Double, angle: Double, length: Double, _ color: RGBA) {
        let bend = cos(angle) * 0.7
        func along(_ t: Double) -> (Double, Double) { let a = angle + bend * t * t; return (x + cos(a) * length * t, y + sin(a) * length * t) }
        var left: [(Double, Double)] = [], right: [(Double, Double)] = []
        for i in 0...14 {
            let t = Double(i) / 14, p = along(t), q = along(t + 0.02), d = hypot(q.0 - p.0, q.1 - p.1) + 1e-6
            let w = length * 0.17 * sin(pow(t, 0.75) * .pi) + 0.25, nx = -(q.1 - p.1) / d * w, ny = (q.0 - p.0) / d * w
            left.append((p.0 + nx, p.1 + ny))
            right.append((p.0 - nx, p.1 - ny))
        }
        let spine = (0...14).map { along(Double($0) / 14) }
        shape(left + spine.reversed(), color.mixed(with: .black, 0.35))
        shape(right + spine.reversed(), color.mixed(with: settings.light, 0.16))
        for i in stride(from: 2, to: 13, by: 1) {
            line([spine[i], left[min(14, i + 1)]], 0.3, color.mixed(with: .white, 0.12))
            line([spine[i], right[min(14, i + 1)]], 0.3, color.mixed(with: .black, 0.2))
        }
        line(spine, 0.7, color.mixed(with: settings.light, 0.5))
        // Wet shine and a drop at the tip.
        line(Array(right[4...8]), 0.6, RGBA(1, 1, 1, 0.35))
        disc(spine[14].0, spine[14].1 + 0.6, 1.2, 1.6, RGBA(0.9, 1, 0.95, 0.8))
    }

    mutating func meadow() {
        let grass = RGBA(0.07, 0.12, 0.08)
        for layer in 0..<4 {
            let haze = [0.7, 0.5, 0.28, 0.05][layer], tone = hazed(grass, haze), seed = UInt32(layer + 70)
            func hill(_ x: Double) -> Double {
                ground - [15.0, 10, 5, 0.5][layer] - [13.0, 9, 5, 1][layer] * Double(Noise.fractal(Float(x) / [90, 120, 150, 60][layer], octaves: 3, seed: seed))
            }
            let ridge = stride(from: -4.0, through: width + 4, by: 3).map { ($0, hill($0)) }
            shape([(-4, 80)] + ridge + [(width + 4, 80)], tone)
            line(ridge, 0.7, tone.mixed(with: settings.light, settings.sun ? 0.45 : 0.14))
            // Woods on the far hills, single trees nearby.
            if layer < 3 {
                for _ in 0..<Int(width / [5, 9, 34][layer]) {
                    let x = pick(0, width)
                    if layer < 2 {
                        guard Noise.fractal(Float(x) / 60, seed: seed + 9) > 0.05 else { continue }
                        let size = pick(2.5, 5.5)
                        shape([(x - size * 0.4, hill(x) + 1), (x, hill(x) - size * 1.5), (x + size * 0.4, hill(x) + 1)], tone.mixed(with: .black, 0.18))
                    } else {
                        tree(x, hill(x) + 1, pick(7, 17), hazed(RGBA(0.05, 0.1, 0.06), 0.14))
                    }
                }
            }
        }
        // A cottage with a light in the window now and then.
        var x = pick(90, 200)
        while x < width, settings.lamps > 0 {
            let y = ground - 1, tone = RGBA(0.09, 0.08, 0.1)
            box(x, y - 9, 17, 10, tone)
            shape([(x - 2, y - 8.6), (x + 3, y - 16), (x + 14, y - 16), (x + 19, y - 8.6)], tone.mixed(with: .black, 0.35))
            box(x + 12, y - 19, 2.4, 5, tone)
            for wx in [3.0, 10.5] {
                glow(x + wx + 1.6, y - 4.5, 11, RGBA(1, 0.7, 0.32), 0.55)
                box(x + wx, y - 6.5, 3.2, 3.8, RGBA(1, 0.8, 0.45))
                box(x + wx + 1.4, y - 6.5, 0.4, 3.8, tone)
            }
            x += pick(420, 900)
        }
        // Fence, then grass along the edge of the road.
        x = 0
        while x < width {
            let stretch = pick(60, 180)
            if random.chance(0.45) {
                for post in stride(from: x, to: x + stretch, by: 9) { line([(post, ground + 0.5), (post + 0.3, ground - 7.5)], 1.2, RGBA(0.07, 0.06, 0.06)) }
                for y in [6.0, 3.2] { line([(x, ground - y), (x + stretch, ground - y + 0.4)], 0.7, RGBA(0.08, 0.07, 0.07)) }
            }
            x += stretch + pick(20, 60)
        }
        for _ in 0..<Int(width * 0.9) {
            let x = pick(0, width), tall = pick(1.5, 6)
            line([(x, ground + 1), (x + pick(-1.5, 2) + settings.wind * 3, ground - tall)], 0.55, grass.mixed(with: settings.light, pick(0, settings.sun ? 0.4 : 0.16)))
        }
    }

    // MARK: Behind glass

    /// The same places out of focus: every light turns into a disc.
    mutating func lightsBehindGlass() {
        fall(CGRect(x: 0, y: 0, width: width, height: 78), settings.skyTop, settings.skyLow)
        let shade = settings.skyTop.mixed(with: .black, 0.4)
        for layer in 0..<2 {
            // Soft masses of houses or trees.
            var x = -20.0
            while x < width {
                let w = pick(24, 70), h = settings.place == .meadow ? pick(12, 26) : pick(24, 62)
                let box = CGRect(x: x, y: 74 - h * (layer == 0 ? 1 : 0.7), width: w, height: 90)
                let tone = settings.place == .jungle || settings.place == .meadow ? shade.mixed(with: RGBA(0.1, 0.3, 0.14), 0.5) : shade
                for grow in 0..<5 {
                    let inset = 12 - Double(grow) * 5
                    context.setFillColor(tone.withAlpha(0.1 + 0.04 * Double(layer)).cgColor)
                    context.addPath(CGPath(roundedRect: box.insetBy(dx: -inset, dy: -inset), cornerWidth: 5, cornerHeight: 5, transform: nil))
                    context.fillPath()
                }
                x += w * pick(0.6, 1.3)
            }
        }
        let warm = [RGBA(1, 0.72, 0.36), RGBA(1, 0.84, 0.6), RGBA(1, 0.6, 0.25), RGBA(1, 0.92, 0.8)]
        let vivid = [RGBA(1, 0.2, 0.45), RGBA(0.2, 0.75, 1), RGBA(0.3, 1, 0.65), RGBA(0.65, 0.4, 1), RGBA(1, 0.22, 0.15), RGBA(1, 0.8, 0.25)]
        let share: Float = settings.place == .neon ? 0.85 : settings.place == .city ? 0.4 : 0.15
        // Lights come in clusters: a crossing, a shop, a row of lamps.
        for _ in 0..<Int((width / 78 * 2.3 * settings.lamps * (isPreview ? 1.5 : 1)).rounded(.up)) where settings.lamps > 0 {
            let cx = pick(0, width), base = pick(20, 66), main = random.chance(share) ? vivid[random.int(0..<vivid.count)] : warm[random.int(0..<warm.count)]
            for _ in 0..<random.int(2..<8) {
                let color = random.chance(0.65) ? main : random.chance(share) ? vivid[random.int(0..<vivid.count)] : warm[random.int(0..<warm.count)]
                let r = 3.5 + 10 * pow(pick(0, 1), 1.6), x = cx + pick(-46, 46), y = min(75, max(4, base + pick(-18, 18))), alpha = pick(0.14, 0.42)
                glow(x, y, r * 2.6, color, alpha * 0.3)
                // The rim of an unfocused disc is brighter than its middle.
                disc(x, y, r * 2, r * 2, color.withAlpha(alpha))
                context.setStrokeColor(color.mixed(with: .white, 0.3).withAlpha(alpha * 0.8).cgColor)
                context.setLineWidth(0.9)
                context.strokeEllipse(in: CGRect(x: x - r + 0.4, y: y - r + 0.4, width: r * 2 - 0.8, height: r * 2 - 0.8))
            }
        }
    }
}

extension RGBA {
    fileprivate func withAlpha(_ alpha: Double) -> RGBA { RGBA(red, green, blue, alpha) }
}
