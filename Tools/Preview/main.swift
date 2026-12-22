// Draws a scene without the app: measures it and writes a picture of several moments.
// Run it with Tools/preview.sh.
import AppKit
import ImageIO
import Metal
import UniformTypeIdentifiers

@MainActor
func run() {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard arguments.count >= 2 else {
        print("usage: preview.sh <scene | all> [theme number | all] [card]")
        return
    }
    let output = URL(fileURLWithPath: arguments[0]), isCard = arguments.contains("card")
    if arguments[1] == "gallery" {
        Gallery.write(to: output, frames: output.appendingPathComponent(".frames"))
        return
    }
    let kinds = arguments[1] == "all" ? Catalog.all : Catalog.all.filter { $0.id == arguments[1] }
    if kinds.isEmpty { print("unknown scene; choose from:", Catalog.all.map(\.id).joined(separator: " ")) }
    for kind in kinds { kind.preview(arguments.dropFirst(2).first ?? "0", isCard, output) }
}

/// A texture the tool can read back.
@MainActor
final class Page {
    let texture: MTLTexture

    init(_ layout: Layout) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(layout.width), height: Int(layout.height), mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        texture = GPU.shared.device.makeTexture(descriptor: descriptor)!
    }

    var image: CGImage {
        let context = CGContext(data: nil, width: texture.width, height: texture.height, bitsPerComponent: 8, bytesPerRow: texture.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        texture.getBytes(context.data!, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return context.makeImage()!
    }
}

@MainActor
extension SceneKind {
    func preview(_ theme: String, _ isCard: Bool, _ directory: URL) {
        let indices = theme == "all" ? Array(themeNames.indices) : [Int(theme) ?? 0]
        for index in indices { render(index, isCard, directory) }
    }

    private func render(_ index: Int, _ isCard: Bool, _ directory: URL) {
        let settings = themeSettings(index), traits = traits(settings)
        // A 16-inch MacBook Pro menu bar, or a card in the panel.
        let fullWidth: Float = isCard ? 344 : 4112, isMirrored = traits.isMirrored && !isCard
        let layout = Layout(width: isMirrored ? 1836 : fullWidth, height: isCard ? 92 : 78, scale: 2,
                            notch: isCard || isMirrored ? nil : 1836...2276, isDark: true, isPreview: isCard)
        // Eight frames per command buffer, like the app.
        let pages = (0..<8).map { _ in Page(layout) }

        let started = CACurrentMediaTime()
        let scene = make(settings, layout)
        let setup = CACurrentMediaTime() - started

        let demo = DemoSignal(), analyzer = SignalAnalyzer()
        var input = SceneInput(), cpu: [Double] = [], gpu: [Double] = [], pictures: [CGImage] = []
        let dt: Float = 1 / 120, moments = isCard ? 6 : 4, batches = 180
        var info = FrameInfo(size: SIMD2(layout.width, layout.height), pointer: SIMD2(repeating: -1e5),
                             notch: layout.notch.map { SIMD2($0.lowerBound, $0.upperBound) } ?? .zero, scale: 2, time: 0)
        for batch in 0..<batches {
            if traits.usesAudio {
                demo.advance(by: 1 / 15)
                analyzer.capture(from: demo.ring)
                input.signal = analyzer
                input.signalID += 1
                input.signalSpan = 1 / 15
            }
            // The pointer passes through during the last third.
            let sweep = Float(batch - batches * 2 / 3) / Float(batches / 3)
            input.pointer = sweep > 0 ? SIMD2(sweep * layout.width * 0.5, layout.height * 0.6) : nil
            info.pointer = input.pointer ?? SIMD2(repeating: -1e5)
            let start = CACurrentMediaTime()
            let commands = GPU.shared.batch { batch in
                for page in pages {
                    info.time += dt
                    scene.step(dt, input)
                    batch.draw(into: page.texture, info: info, scene.draw)
                }
            }
            cpu.append((CACurrentMediaTime() - start) / 8 * 1e6)
            commands.waitUntilCompleted()
            if let error = commands.error { print("GPU error:", error) }
            gpu.append((commands.gpuEndTime - commands.gpuStartTime) / 8 * 1e6)
            if (batch + 1) % (batches / moments) == 0 { pictures.append(frame(pages[7].image, Int(fullWidth), isMirrored)) }
        }
        // The fast end is what the scene costs; the rest is other programs getting in the way.
        let cpuCost = cpu.sorted()[batches / 5], gpuCost = gpu.sorted()[batches / 10]
        let verdict = isCard ? "" : cpuCost <= 35 && gpuCost <= 200 ? "OK" : cpuCost <= 60 && gpuCost <= 350 ? "HEAVY" : "TOO SLOW"
        print(String(format: "%@ / %@: CPU %.0f µs, GPU %.0f µs per frame, setup %.0f ms  ", self.info.title, themeNames[index], cpuCost, gpuCost, setup * 1e3) + verdict)
        write(sheet(pictures, isCard), directory.appendingPathComponent("\(id)-\(index)\(isCard ? "-card" : "").png"))
    }

    /// Puts the picture on a dark menu bar.
    private func frame(_ picture: CGImage, _ width: Int, _ isMirrored: Bool) -> CGImage {
        let height = picture.height, rect = CGRect(x: 0, y: 0, width: picture.width, height: height)
        let bar = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        bar.setFillColor(CGColor(gray: 0.05, alpha: 1))
        bar.fill(CGRect(x: 0, y: 0, width: width, height: height))
        bar.setAlpha(width > 1000 ? info.opacity : 1)
        bar.draw(picture, in: rect)
        if isMirrored {
            bar.translateBy(x: CGFloat(width), y: 0)
            bar.scaleBy(x: -1, y: 1)
            bar.draw(picture, in: rect)
        }
        return bar.makeImage()!
    }

    /// Stacks the moments. Menu bars are cut in half at the notch so they stay readable.
    private func sheet(_ pictures: [CGImage], _ isCard: Bool) -> CGImage {
        let height = pictures[0].height, gap = 6, rows = isCard ? pictures.count : pictures.count * 2
        let width = isCard ? pictures[0].width : pictures[0].width / 2
        let context = CGContext(data: nil, width: width, height: rows * (height + gap), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
        context.setFillColor(CGColor(gray: 0.35, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        for row in 0..<rows {
            let source = isCard ? pictures[row] : pictures[row / 2].cropping(to: CGRect(x: row % 2 * width, y: 0, width: width, height: height))!
            let y = context.height - (row + 1) * (height + gap) + gap / 2
            context.draw(source, in: CGRect(x: 0, y: y, width: width, height: height))
            guard !isCard, row % 2 == 0 else { continue }
            // Menu text, to judge how readable it stays.
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Finder    File    Edit    View    Go    Window    Help", attributes: [
                .font: NSFont.systemFont(ofSize: 26, weight: .medium), .foregroundColor: NSColor.white,
            ]))
            context.textPosition = CGPoint(x: 90, y: y + 28)
            CTLineDraw(line, context)
        }
        return context.makeImage()!
    }

    private func write(_ image: CGImage, _ url: URL) {
        let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(output, image, nil)
        CGImageDestinationFinalize(output)
        print("  \(url.path)")
    }
}

MainActor.assumeIsolated { run() }
