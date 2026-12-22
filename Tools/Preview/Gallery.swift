import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Makes the pictures in the README: one image per animation, and frames for the moving header.
@MainActor
enum Gallery {
    private static let header = ["garden", "ocean", "city", "aquarium", "aurora", "train"]
    private static let gap = 10

    static func write(to directory: URL, frames: URL) {
        for kind in Catalog.all {
            let count = min(4, kind.themeNames.count)
            var strips = (0..<count).map { Strip(kind, theme: $0) }
            for i in strips.indices { strips[i].play(seconds: 9) }
            save(stack(strips.map(\.image)), directory.appendingPathComponent("\(kind.id).png"))
            print(kind.info.title)
        }
        try? FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        var strips = header.map { Strip(Catalog.kind($0), theme: 0) }
        for i in strips.indices { strips[i].play(seconds: 6) }
        for frame in 0..<75 {
            for i in strips.indices { strips[i].play(seconds: 1 / 15) }
            save(stack(strips.map(\.image)), frames.appendingPathComponent(String(format: "%03d.png", frame)))
        }
    }

    /// The right half of a menu bar, from the notch to the edge.
    @MainActor
    private struct Strip {
        let kind: SceneKind
        let layout: Layout
        let scene: any ToolbarScene
        let page: Page
        let demo = DemoSignal(), analyzer = SignalAnalyzer()
        var time: Float = 0
        var input = SceneInput()

        init(_ kind: SceneKind, theme: Int) {
            self.kind = kind
            layout = Layout(width: 1836, height: 78, scale: 2, notch: nil)
            scene = kind.make(kind.themeSettings(theme), layout)
            page = Page(layout)
        }

        mutating func play(seconds: Float) {
            for step in 0..<Int((seconds * 120).rounded()) {
                if step % 6 == 0, kind.traits(kind.defaults).usesAudio {
                    demo.advance(by: 1 / 20)
                    analyzer.capture(from: demo.ring)
                    input.signal = analyzer
                    input.signalID += 1
                    input.signalSpan = 1 / 20
                }
                time += 1 / 120
                scene.step(1 / 120, input)
            }
            let info = FrameInfo(size: SIMD2(layout.width, layout.height), pointer: SIMD2(repeating: -1e5), notch: .zero, scale: 2, time: time)
            GPU.shared.batch { $0.draw(into: page.texture, info: info, scene.draw) }.waitUntilCompleted()
        }

        var image: CGImage { page.image }
    }

    private static func stack(_ strips: [CGImage]) -> CGImage {
        let width = strips[0].width, height = strips[0].height
        let context = CGContext(data: nil, width: width, height: strips.count * (height + gap) - gap, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        for (i, strip) in strips.enumerated() {
            let rect = CGRect(x: 0, y: (strips.count - 1 - i) * (height + gap), width: width, height: height)
            context.saveGState()
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 14, cornerHeight: 14, transform: nil))
            context.clip()
            context.setFillColor(CGColor(gray: 0.06, alpha: 1))
            context.fill(rect)
            context.draw(strip, in: rect)
            context.restoreGState()
        }
        return context.makeImage()!
    }

    private static func save(_ image: CGImage, _ url: URL) {
        let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(output, image, nil)
        CGImageDestinationFinalize(output)
    }
}
