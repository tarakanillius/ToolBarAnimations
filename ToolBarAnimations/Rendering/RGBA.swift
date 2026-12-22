import AppKit
import SwiftUI

struct RGBA: Codable, Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent)
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }

    /// Blends in OKLab, so gradients between distant hues stay vivid instead of turning grey.
    func mixed(with other: RGBA, _ t: Double) -> RGBA {
        let a = oklab, b = other.oklab
        return RGBA(oklab: a + (b - a) * t, alpha: alpha + (other.alpha - alpha) * t)
    }

    private var oklab: SIMD3<Double> {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(red), g = linear(green), b = linear(blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return SIMD3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                     1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                     0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    private init(oklab c: SIMD3<Double>, alpha: Double) {
        func encoded(_ v: Double) -> Double {
            let v = v.clamped(to: 0...1)
            return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        let l = pow(c.x + 0.3963377774 * c.y + 0.2158037573 * c.z, 3)
        let m = pow(c.x - 0.1055613458 * c.y - 0.0638541728 * c.z, 3)
        let s = pow(c.x - 0.0894841775 * c.y - 1.2914855480 * c.z, 3)
        self.init(encoded(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                  encoded(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                  encoded(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s), alpha)
    }

    static let clear = RGBA(0, 0, 0, 0)
    static let white = RGBA(1, 1, 1)
    static let black = RGBA(0, 0, 0)
    static let blue = RGBA(0.04, 0.52, 1.0)
    static let cyan = RGBA(0.39, 0.82, 1.0)
    static let mint = RGBA(0.39, 0.90, 0.89)
    static let green = RGBA(0.19, 0.82, 0.35)
    static let yellow = RGBA(1.0, 0.84, 0.04)
    static let orange = RGBA(1.0, 0.62, 0.04)
    static let red = RGBA(1.0, 0.27, 0.23)
    static let pink = RGBA(1.0, 0.22, 0.47)
    static let purple = RGBA(0.75, 0.35, 0.95)
    static let indigo = RGBA(0.37, 0.36, 0.90)
}

extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}
