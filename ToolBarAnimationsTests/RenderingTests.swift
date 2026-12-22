import XCTest
@testable import ToolBarAnimations

@MainActor
final class RenderingTests: XCTestCase {
    func testShapesCoverTheRightPixels() throws {
        let stage = Stage(.test(40, 20))
        let pixels = try XCTUnwrap(stage.draw { frame in
            frame.shapes([
                Shape(center: SIMD2(10, 10), halfSize: SIMD2(5, 5), color: SIMD4(1, 0, 0, 1)),
                .disc(30, 10, 4, SIMD4(0, 0, 1, 1)),
            ])
        })
        XCTAssertEqual(pixels[10 * 40 + 10], SIMD4(0, 0, 255, 255))
        XCTAssertEqual(pixels[10 * 40 + 30], SIMD4(255, 0, 0, 255))
        XCTAssertEqual(pixels[10 * 40 + 20], .zero)
        XCTAssertEqual(pixels[5 * 40 + 5], SIMD4(0, 0, 255, 255), "The top left pixel of the box is fully covered")
        XCTAssertEqual(pixels[4 * 40 + 4], .zero)
    }

    func testColorsWithoutAlphaAddLight() throws {
        let stage = Stage(.test(20, 20))
        let pixels = try XCTUnwrap(stage.draw { frame in
            let box = Shape(center: SIMD2(10, 10), halfSize: SIMD2(8, 8), color: SIMD4(0.2, 0, 0, 1))
            var light = box
            light.color = SIMD4(0.4, 0, 0, 0)
            frame.shapes([box, light])
        })
        XCTAssertEqual(Int(pixels[210].z), 153, accuracy: 1)
        XCTAssertEqual(pixels[210].w, 255)
    }

    func testSpritesKeepTheirOrientation() throws {
        // Red at the top, green at the bottom.
        let sheet = SpriteSheet(count: 1, width: 8, height: 8) { context, _ in
            context.setFillColor(RGBA(1, 0, 0).cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 4))
            context.setFillColor(RGBA(0, 1, 0).cgColor)
            context.fill(CGRect(x: 0, y: 4, width: 8, height: 4))
        }
        let pixels = try XCTUnwrap(Stage(.test(16, 16)).draw { $0.sprites(sheet, [Sprite(center: SIMD2(8, 8), halfSize: SIMD2(4, 4))]) })
        XCTAssertEqual(pixels[5 * 16 + 8], SIMD4(0, 0, 255, 255))
        XCTAssertEqual(pixels[10 * 16 + 8], SIMD4(0, 255, 0, 255))
    }

    func testLargeBatchesOutgrowScratchMemory() throws {
        let shapes = [Shape](repeating: .disc(10, 10, 5, SIMD4(1, 1, 1, 1)), count: 9_000)
        let pixels = try XCTUnwrap(Stage(.test(20, 20)).draw { frame in
            for _ in 0..<3 { frame.shapes(shapes) }
        })
        XCTAssertEqual(pixels[210], SIMD4(repeating: 255))
    }

    func testClipsPlayBackToBackFromSeparatePictures() {
        let player = ScenePlayer(), kind = Catalog.kind("snow")
        player.configure(kind: kind, settings: kind.defaults, size: CGSize(width: 300, height: 39), scale: 2)
        for tick in 0..<8 {
            // Ticks arrive a little early or late.
            let now = 100 + Double(tick) / 15 + (tick % 2 == 0 ? 0.002 : -0.002)
            GPU.shared.batch { player.update(in: $0, now: now, horizon: now + 1 / 15 + 0.033, fps: 120, input: SceneInput()) }
        }
        let clips = player.layer.animationKeys()!.compactMap { player.layer.animation(forKey: $0) as? CAAnimationGroup }.sorted { $0.beginTime < $1.beginTime }
        XCTAssertEqual(clips.count, 3)
        for (a, b) in zip(clips, clips.dropFirst()) { XCTAssertEqual(a.beginTime + a.duration, b.beginTime, accuracy: 1e-6) }
        let lastTwo = clips.suffix(2).flatMap { ($0.animations![0] as! CAKeyframeAnimation).values! as [AnyObject] }
        XCTAssertEqual(Set(lastTwo.map(ObjectIdentifier.init)).count, lastTwo.count, "A picture must not be redrawn while it is on screen")
    }

    func testNothingIsQueuedAtRest() {
        let player = ScenePlayer(), kind = Catalog.kind("sound")
        player.configure(kind: kind, settings: kind.defaults, size: CGSize(width: 300, height: 39), scale: 2)
        GPU.shared.batch { player.update(in: $0, now: 1, horizon: 1.1, fps: 60, input: SceneInput()) }
        XCTAssertTrue(player.isAtRest)
        let keys = player.layer.animationKeys()
        GPU.shared.batch { player.update(in: $0, now: 2, horizon: 2.1, fps: 60, input: SceneInput()) }
        XCTAssertEqual(player.layer.animationKeys(), keys)
    }
}
