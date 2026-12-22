import CoreGraphics
import Foundation

/// Paints what stands in the rain. The whole panorama is one picture without a sky, so the
/// shader can move clouds behind it, mirror it in the ground and blur it behind glass.
struct RainArt {
    /// Where the ground begins, as a part of the height.
    static let horizon = 0.77

    let picture: SpriteSheet
    let people: SpriteSheet, umbrella: SpriteSheet
    static let steps = 8, coats = 4, scale = 2.0

    @MainActor
    init(_ settings: RainSettings, _ layout: Layout) {
        let width = max(1, Int(layout.width)), height = max(1, Int(layout.height))
        // The notch hides its middle, so a picture that is wider than high is never empty.
        picture = SpriteSheet(count: 1, width: width, height: height) { context, _ in
            guard settings.view != .rainOnly else { return }
            var painter = RainPainter(context: context, settings: settings, width: Double(width) / (Double(height) / 78), isPreview: layout.isPreview)
            context.scaleBy(x: Double(height) / 78, y: Double(height) / 78)
            if settings.view == .window { painter.lightsBehindGlass() } else { painter.landscape() }
        }
        people = SpriteSheet(count: Self.steps * Self.coats, width: Int(30 * Self.scale), height: Int(36 * Self.scale)) { context, i in
            context.scaleBy(x: Self.scale, y: Self.scale)
            RainPainter.walker(context, step: Double(i % Self.steps) / Double(Self.steps), coat: i / Self.steps, settings)
        }
        umbrella = SpriteSheet(count: 1, width: Int(72 * Self.scale), height: Int(56 * Self.scale)) { context, _ in
            context.scaleBy(x: Self.scale, y: Self.scale)
            RainPainter.openUmbrella(context)
        }
    }
}
