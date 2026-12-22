import CoreGraphics
import Foundation

/// Small pictures of the garden's visitors.
@MainActor
enum GardenPictures {
    /// One pair of wings, upper and lower, hinged at the left edge with the head at the top.
    static func wings() -> SpriteSheet {
        let upper = CGPath.make {
            $0.move(to: CGPoint(x: 1, y: 34))
            $0.addCurve(to: CGPoint(x: 57, y: 5), control1: CGPoint(x: 14, y: 14), control2: CGPoint(x: 38, y: 3))
            $0.addCurve(to: CGPoint(x: 52, y: 33), control1: CGPoint(x: 65, y: 9), control2: CGPoint(x: 54, y: 22))
            $0.addCurve(to: CGPoint(x: 1, y: 37), control1: CGPoint(x: 38, y: 40), control2: CGPoint(x: 16, y: 39))
        }
        let lower = CGPath.make {
            $0.move(to: CGPoint(x: 1, y: 35))
            $0.addCurve(to: CGPoint(x: 46, y: 38), control1: CGPoint(x: 16, y: 32), control2: CGPoint(x: 40, y: 30))
            $0.addCurve(to: CGPoint(x: 28, y: 61), control1: CGPoint(x: 52, y: 50), control2: CGPoint(x: 38, y: 61))
            $0.addCurve(to: CGPoint(x: 1, y: 41), control1: CGPoint(x: 14, y: 61), control2: CGPoint(x: 6, y: 50))
        }
        // Base, inner glow, border, spots.
        let looks: [(RGBA, RGBA, RGBA, RGBA)] = [
            (RGBA(0.95, 0.45, 0.06), RGBA(1, 0.72, 0.22), RGBA(0.10, 0.05, 0.03), .white),
            (RGBA(0.10, 0.42, 0.95), RGBA(0.45, 0.85, 1), RGBA(0.03, 0.05, 0.14), RGBA(0.8, 0.92, 1)),
            (RGBA(0.98, 0.84, 0.18), RGBA(1, 0.96, 0.60), RGBA(0.80, 0.55, 0.08), RGBA(1, 0.55, 0.1)),
            (RGBA(0.93, 0.94, 0.90), RGBA(1, 1, 0.97), RGBA(0.35, 0.36, 0.38), RGBA(0.2, 0.2, 0.22)),
            (RGBA(0.70, 0.16, 0.10), RGBA(0.90, 0.36, 0.16), RGBA(0.14, 0.09, 0.08), RGBA(0.45, 0.65, 1)),
            (RGBA(0.72, 0.90, 0.74), RGBA(0.92, 1, 0.90), RGBA(0.45, 0.52, 0.50), RGBA(0.98, 0.85, 0.6)),
        ]
        return SpriteSheet(count: looks.count, width: 64, height: 64) { context, kind in
            let (base, glow, border, spots) = looks[kind]
            for (path, reach) in [(lower, 46.0), (upper, 60.0)] {
                context.fill(path, [glow, base, base.darker(0.14), border], around: CGPoint(x: 0, y: 36), radius: reach)
                context.saveGState()
                context.addPath(path)
                context.clip()
                // Veins fan out from the hinge.
                for i in 0..<9 {
                    let a = -1.0 + Double(i) * 0.28
                    context.stroke(.make { $0.move(to: CGPoint(x: 0, y: 36)); $0.addLine(to: CGPoint(x: cos(a) * 70, y: 36 + sin(a) * 58)) }, border.faded(kind == 3 || kind == 5 ? 0.25 : 0.65), width: 1.2)
                }
                context.stroke(path, border, width: kind == 0 || kind == 1 ? 7 : kind == 4 ? 5 : 2.6)
                context.restoreGState()
            }
            switch kind {
            case 0, 1:
                for (x, y) in [(55, 9), (56, 14), (55, 20), (53, 26), (50, 31), (47, 42), (46, 48), (42, 54), (36, 58), (48, 7), (43, 9)] { context.dot(CGFloat(x), CGFloat(y), 1.2, spots) }
                if kind == 0 { context.stroke(.make { $0.move(to: CGPoint(x: 36, y: 8)); $0.addLine(to: CGPoint(x: 47, y: 25)) }, border.faded(0.8), width: 3) }
            case 2: context.dot(30, 22, 2.4, spots); context.dot(28, 46, 2.4, spots)
            case 3:
                context.fill(.make { $0.addLines(between: [CGPoint(x: 44, y: 5), CGPoint(x: 62, y: 4), CGPoint(x: 56, y: 22)]); $0.closeSubpath() }, [spots.faded(0.9), spots.faded(0.4)], from: CGPoint(x: 58, y: 8), to: CGPoint(x: 46, y: 14))
                context.dot(38, 25, 2.6, spots)
            default:
                // Eye spots.
                for (x, y, r) in [(48.0, 14.0, 6.4), (31, 49, 6)] {
                    context.dot(x, y, r, kind == 4 ? RGBA(0.95, 0.82, 0.45) : spots)
                    context.dot(x, y, r * 0.74, border.darker(0.3))
                    context.dot(x + 0.6, y, r * 0.5, kind == 4 ? spots : RGBA(0.35, 0.45, 0.6))
                    context.dot(x + 1.2, y - 1.2, r * 0.18, .white)
                }
            }
        }
    }

    /// A bee that faces right, in three phases of its wing beat.
    static func bees() -> SpriteSheet {
        SpriteSheet(count: 3, width: 48, height: 40) { context, phase in
            let glass = RGBA(0.86, 0.93, 1), lift = [-1.0, -0.62, -0.18][phase]
            for (offset, length, alpha) in [(-3.0, 15.0, 0.38), (1, 18, 0.62)] {
                context.saveGState()
                context.translateBy(x: 25 + offset, y: 17)
                context.rotate(by: -.pi / 2 - 0.62 - lift * 0.9 - 0.9)
                let wing = CGPath(ellipseIn: CGRect(x: 0, y: -4.2, width: length, height: 8.4), transform: nil)
                context.fill(wing, [glass.faded(alpha), glass.faded(alpha * 0.55)], from: .zero, to: CGPoint(x: length, y: 0))
                context.stroke(wing, RGBA(1, 1, 1, alpha * 0.8), width: 0.8)
                context.restoreGState()
            }
            let amber = RGBA(0.98, 0.70, 0.12), brown = RGBA(0.20, 0.11, 0.05)
            let tail = CGPath.make {
                $0.move(to: CGPoint(x: 26, y: 17))
                $0.addCurve(to: CGPoint(x: 4, y: 27), control1: CGPoint(x: 16, y: 13), control2: CGPoint(x: 6, y: 17))
                $0.addCurve(to: CGPoint(x: 26, y: 29), control1: CGPoint(x: 9, y: 33), control2: CGPoint(x: 20, y: 34))
            }
            context.fill(tail, [amber.lighter(0.25), amber, amber.darker(0.45)], from: CGPoint(x: 0, y: 15), to: CGPoint(x: 0, y: 32))
            context.saveGState()
            context.addPath(tail)
            context.clip()
            for x in [7.0, 13, 19] { context.stroke(.make { $0.move(to: CGPoint(x: x + 1, y: 12)); $0.addQuadCurve(to: CGPoint(x: x + 1, y: 36), control: CGPoint(x: x - 3, y: 24)) }, brown, width: 3) }
            context.restoreGState()
            context.fill(CGPath(ellipseIn: CGRect(x: 21, y: 15, width: 14, height: 15), transform: nil), [RGBA(1, 0.84, 0.42), RGBA(0.86, 0.55, 0.14), RGBA(0.42, 0.24, 0.08)], around: CGPoint(x: 29, y: 19), radius: 11)
            context.fill(CGPath(ellipseIn: CGRect(x: 32, y: 17, width: 10, height: 11), transform: nil), [RGBA(0.42, 0.28, 0.16), brown], around: CGPoint(x: 38, y: 20), radius: 7)
            context.dot(39, 22, 2, RGBA(0.03, 0.03, 0.05))
            context.dot(39.6, 21.3, 0.7, .white)
            for end in [CGPoint(x: 46, y: 12), CGPoint(x: 47, y: 16)] { context.stroke(.make { $0.move(to: CGPoint(x: 39, y: 18)); $0.addQuadCurve(to: end, control: CGPoint(x: 41, y: 12)) }, brown, width: 1) }
            for x in [22.0, 27, 32] { context.stroke(.make { $0.move(to: CGPoint(x: x, y: 28)); $0.addLine(to: CGPoint(x: x - 2, y: 35)) }, brown, width: 1.3) }
        }
    }

    /// A dandelion seed under its parachute.
    static func parachute() -> SpriteSheet {
        SpriteSheet(count: 1, width: 40, height: 50) { context, _ in
            let silk = RGBA(0.97, 0.98, 1), hub = CGPoint(x: 20, y: 20)
            context.setLineCap(.round)
            context.stroke(.make { $0.move(to: hub); $0.addQuadCurve(to: CGPoint(x: 21, y: 40), control: CGPoint(x: 18, y: 30)) }, silk.faded(0.75), width: 1.3)
            context.fill(CGPath(ellipseIn: CGRect(x: 19, y: 38, width: 4, height: 9), transform: nil), [RGBA(0.62, 0.45, 0.28), RGBA(0.32, 0.2, 0.12)], from: CGPoint(x: 19, y: 38), to: CGPoint(x: 23, y: 47))
            for i in 0..<15 {
                let a = -.pi / 2 + (Double(i) / 14 - 0.5) * 2.7, end = CGPoint(x: 20 + cos(a) * 17, y: 20 + sin(a) * 15)
                context.stroke(.make { $0.move(to: hub); $0.addLine(to: end) }, silk.faded(0.62), width: 1)
                for k in [-0.6, 0.6] { context.stroke(.make { $0.move(to: end); $0.addLine(to: CGPoint(x: end.x + cos(a + k) * 3, y: end.y + sin(a + k) * 3)) }, silk.faded(0.7), width: 0.8) }
            }
        }
    }

    /// The rabbit's face, and one ear that is drawn twice.
    static func rabbit() -> SpriteSheet {
        SpriteSheet(count: 2, width: 104, height: 104) { context, part in
            let fur = RGBA(0.62, 0.47, 0.34), cream = RGBA(0.93, 0.86, 0.76)
            if part == 1 {
                let ear = CGPath.make {
                    $0.move(to: CGPoint(x: 44, y: 54))
                    $0.addCurve(to: CGPoint(x: 50, y: 3), control1: CGPoint(x: 34, y: 34), control2: CGPoint(x: 38, y: 8))
                    $0.addCurve(to: CGPoint(x: 60, y: 54), control1: CGPoint(x: 64, y: 8), control2: CGPoint(x: 66, y: 34))
                }
                context.fill(ear, [fur.darker(0.3), fur, fur.lighter(0.22)], from: CGPoint(x: 38, y: 0), to: CGPoint(x: 64, y: 0))
                let inner = CGPath.make {
                    $0.move(to: CGPoint(x: 48, y: 50))
                    $0.addCurve(to: CGPoint(x: 51, y: 10), control1: CGPoint(x: 41, y: 34), control2: CGPoint(x: 43, y: 14))
                    $0.addCurve(to: CGPoint(x: 57, y: 50), control1: CGPoint(x: 59, y: 14), control2: CGPoint(x: 60, y: 34))
                }
                context.fill(inner, [RGBA(0.95, 0.70, 0.64), RGBA(0.72, 0.44, 0.38)], from: CGPoint(x: 0, y: 8), to: CGPoint(x: 0, y: 50))
                return
            }
            let head = CGPath.make {
                $0.move(to: CGPoint(x: 52, y: 42))
                $0.addCurve(to: CGPoint(x: 78, y: 70), control1: CGPoint(x: 68, y: 42), control2: CGPoint(x: 78, y: 54))
                $0.addCurve(to: CGPoint(x: 52, y: 96), control1: CGPoint(x: 80, y: 86), control2: CGPoint(x: 66, y: 96))
                $0.addCurve(to: CGPoint(x: 26, y: 70), control1: CGPoint(x: 38, y: 96), control2: CGPoint(x: 24, y: 86))
                $0.addCurve(to: CGPoint(x: 52, y: 42), control1: CGPoint(x: 26, y: 54), control2: CGPoint(x: 36, y: 42))
            }
            context.fill(head, [fur.lighter(0.28), fur, fur.darker(0.35)], around: CGPoint(x: 60, y: 50), radius: 48)
            context.saveGState()
            context.addPath(head)
            context.clip()
            context.fill(CGPath(ellipseIn: CGRect(x: 36, y: 72, width: 32, height: 26), transform: nil), [cream, cream.faded(0.9), cream.faded(0)], around: CGPoint(x: 52, y: 84), radius: 17)
            var random = Random(seed: 9)
            for _ in 0..<130 {
                // Short hairs that follow the shape of the head.
                let x = CGFloat(random.float(24...80)), y = CGFloat(random.float(40...90))
                context.stroke(.make { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x + (x - 52) * 0.07, y: y + 4)) }, (random.chance(0.5) ? fur.lighter(0.35) : fur.darker(0.35)).faded(0.35), width: 0.9)
            }
            context.restoreGState()
            for x in [37.0, 67] {
                context.dot(x, 66, 6.2, cream.faded(0.75))
                context.dot(x, 66, 4.9, RGBA(0.09, 0.05, 0.04))
                context.dot(x + 1.6, 64, 1.5, .white)
            }
            context.fill(.make { $0.addLines(between: [CGPoint(x: 47.5, y: 77), CGPoint(x: 56.5, y: 77), CGPoint(x: 52, y: 82)]); $0.closeSubpath() }, [RGBA(0.95, 0.62, 0.60), RGBA(0.72, 0.36, 0.36)], from: CGPoint(x: 0, y: 77), to: CGPoint(x: 0, y: 82))
            context.stroke(.make { $0.move(to: CGPoint(x: 52, y: 82)); $0.addLine(to: CGPoint(x: 52, y: 86)); $0.move(to: CGPoint(x: 46, y: 88)); $0.addQuadCurve(to: CGPoint(x: 52, y: 86), control: CGPoint(x: 50, y: 90)); $0.addQuadCurve(to: CGPoint(x: 58, y: 88), control: CGPoint(x: 54, y: 90)) }, fur.darker(0.55), width: 1.3)
            for side in [-1.0, 1] { for k in 0..<3 {
                context.stroke(.make { $0.move(to: CGPoint(x: 52 + side * 9, y: 82 + Double(k))); $0.addQuadCurve(to: CGPoint(x: 52 + side * 34, y: 77 + Double(k) * 5), control: CGPoint(x: 52 + side * 22, y: 78 + Double(k) * 3)) }, RGBA(1, 1, 1, 0.45), width: 0.8)
            } }
        }
    }
}
