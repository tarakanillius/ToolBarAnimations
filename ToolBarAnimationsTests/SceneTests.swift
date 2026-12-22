import XCTest
@testable import ToolBarAnimations

/// Rules that every animation in the catalog has to follow.
@MainActor
final class SceneTests: XCTestCase {
    func testCatalogIsConsistent() {
        XCTAssertEqual(Set(Catalog.all.map(\.id)).count, Catalog.all.count)
        for kind in Catalog.all {
            XCTAssertGreaterThanOrEqual(kind.themeNames.count, 5, kind.id)
            XCTAssertEqual(Set(kind.themeNames).count, kind.themeNames.count, kind.id)
            XCTAssertTrue(kind.isEqual(kind.themeSettings(0), kind.defaults), "\(kind.id): the first theme should be the default look")
            XCTAssertNotNil(NSImage(systemSymbolName: kind.info.symbol, accessibilityDescription: nil), "\(kind.id): unknown symbol")
        }
    }

    func testEveryThemeDraws() throws {
        for kind in Catalog.all {
            for (i, name) in kind.themeNames.enumerated() {
                let stage = Stage(.test(notch: 500...700))
                let pixels = try XCTUnwrap(stage.play(kind.make(kind.themeSettings(i), stage.layout), frames: 40, input: sound(kind)), "\(kind.id) \(name)")
                XCTAssertGreaterThan(pixels.filter { $0 != .zero }.count, 200, "\(kind.id) \(name) is blank")
            }
        }
    }

    /// Frames share pictures, so a shader must not depend on where in the picture it draws.
    func testEveryThemeLooksTheSameInEveryRow() throws {
        let layout = Layout.test(600), rows = ScenePlayer.rows
        let sheet = Stage(.test(600, layout.height * Float(rows)))
        for kind in Catalog.all {
            for theme in kind.themeNames.indices {
                let scene = kind.make(kind.themeSettings(theme), layout)
                for _ in 0..<30 { scene.step(1 / 120, SceneInput()) }
                let pixels = try XCTUnwrap(sheet.drawRows(rows, of: layout, scene.draw)), count = pixels.count / rows
                let offs = zip(pixels.prefix(count), pixels.suffix(count)).map { a, b in (0..<4).map { abs(Int(a[$0]) - Int(b[$0])) }.max()! }
                // The GPU rounds the edge of a turned sprite differently here and there.
                let wrong = offs.count { $0 > 3 }
                XCTAssertLessThan(wrong, count / 400, "\(kind.id), \(kind.themeNames[theme]): off by up to \(offs.max()!)")
            }
        }
    }

    func testScenesMove() throws {
        for kind in Catalog.all {
            let stage = Stage(.test()), scene = kind.make(kind.defaults, stage.layout)
            let first = try XCTUnwrap(stage.play(scene, frames: 5, input: sound(kind)))
            let second = try XCTUnwrap(stage.play(scene, frames: 60, input: sound(kind)))
            XCTAssertNotEqual(first, second, kind.id)
        }
    }

    func testAnySizeIsSafe() {
        for kind in Catalog.all {
            for layout in [Layout.test(9, 9), .test(60, 48), .test(344, 92, isPreview: true), .test(5120, 48, isDark: false), .test(400, 78, notch: 100...300)] {
                let stage = Stage(layout), scene = kind.make(kind.defaults, layout)
                XCTAssertNotNil(stage.play(scene, frames: 20, input: sound(kind)), "\(kind.id) at \(layout.width) x \(layout.height)")
            }
        }
    }

    func testEveryControlWorksAtBothEnds() {
        for kind in Catalog.all { checkControls(kind.type, sound(kind)) }
    }

    private func checkControls<Scene: ToolbarScene>(_ type: Scene.Type, _ input: SceneInput) {
        var lowest = Scene.Settings(), highest = lowest, variants: [(String, Scene.Settings)] = []
        for control in type.controls.flatMap(\.controls) {
            switch control.kind {
            case .slider(let path, let range, _, _):
                XCTAssertTrue(range.contains(lowest[keyPath: path]), "\(type.info.id): default of \(control.title) is outside its slider")
                lowest[keyPath: path] = range.lowerBound
                highest[keyPath: path] = range.upperBound
            case .toggle(let path):
                var flipped = Scene.Settings()
                flipped[keyPath: path].toggle()
                variants.append((control.title, flipped))
            case .choice(let options, let get, let set):
                for i in options.indices {
                    var chosen = Scene.Settings()
                    set(&chosen, i)
                    XCTAssertEqual(get(chosen), i)
                    variants.append(("\(control.title) \(options[i])", chosen))
                }
            case .color:
                break
            }
        }
        for (name, settings) in variants + [("lowest", lowest), ("highest", highest)] {
            let stage = Stage(.test(900)), scene = type.init(settings: settings, layout: stage.layout)
            var input = input
            input.pointer = SIMD2(450, 50)
            XCTAssertNotNil(stage.play(scene, frames: 30, input: input), "\(type.info.id) \(name)")
        }
    }

    private lazy var tone = analyzer(playing: sine(440))

    private func sound(_ kind: SceneKind) -> SceneInput {
        guard kind.traits(kind.defaults).usesAudio else { return SceneInput() }
        return SceneInput(signal: tone, signalID: 1, signalSpan: 0.1)
    }
}
