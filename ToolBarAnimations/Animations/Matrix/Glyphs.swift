import AppKit

/// The writing systems the rain can be made of.
enum GlyphSet: String, Codable, CaseIterable, Sendable {
    case katakana, mixed, latin, digits, binary, hex, symbols, runes, blocks

    var characters: [Character] {
        let halfWidth = "ｦｱｳｴｵｶｷｹｺｻｼｽｾｿﾀﾂﾃﾅﾆﾇﾈﾊﾋﾎﾏﾐﾑﾒﾓﾔﾕﾗﾘﾜ"
        return switch self {
        case .katakana: Array(halfWidth + "012345789:・=*+-<>|ç")
        case .mixed: Array(halfWidth + "0123456789ABCDEFGHKMNPRSTXZΔΣΩλπ#%&$@+=<>*")
        case .latin: Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabdeghkmnqrtxyz")
        case .digits: Array("0123456789")
        case .binary: Array("01")
        case .hex: Array("0123456789ABCDEF")
        case .symbols: Array("+-*/=<>≠≈∞∑∏∫√∂∆◊○●□■△▽◇#%&@$§¶†‡[]{}|~^")
        case .runes: Array("ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ")
        case .blocks: Array("▖▗▘▙▚▛▜▝▞▟▀▄▌▐■▪")
        }
    }
}

/// One picture per glyph: first the rain, then the letters that hidden words are spelled with.
@MainActor
struct GlyphAtlas {
    /// The glyph fills the middle half of its picture, which leaves room for its glow.
    private static let side = 64
    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.!?'-")

    let sheet: SpriteSheet
    let rainCount: Int

    init(_ set: GlyphSet, bold: Bool) {
        let rain = set.characters, all = rain + Self.letters
        rainCount = rain.count
        let side = CGFloat(Self.side)
        let latin = NSFont.monospacedSystemFont(ofSize: 34, weight: bold ? .bold : .medium)
        let kana = NSFont(name: bold ? "HiraginoSans-W7" : "HiraginoSans-W5", size: 33) ?? latin
        sheet = SpriteSheet(count: all.count, width: Self.side, height: Self.side) { context, i in
            let isKana = all[i].unicodeScalars.first!.value >= 0xFF00
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(all[i]), attributes: [
                .font: isKana ? kana : latin, .foregroundColor: NSColor.white,
            ]))
            let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            guard box.width > 0, box.height > 0 else { return }
            // Oversized symbols shrink to fit; narrow kana are widened to fill their column.
            let fit = min(1, 27 / box.width, 32 / box.height), stretch = isKana ? min(1.35, 26 / (box.width * fit)) : 1
            context.translateBy(x: side / 2, y: side / 2)
            context.scaleBy(x: fit * max(1, stretch), y: -fit)
            context.textPosition = CGPoint(x: -box.midX, y: -(isKana || box.height > 20 ? box.midY : 12))
            CTLineDraw(line, context)
        }
    }

    /// Pictures that spell `word`; -1 is a space.
    func spell(_ word: String) -> [Int32] {
        word.uppercased().map { letter in
            Self.letters.firstIndex(of: letter).map { Int32(rainCount + $0) } ?? -1
        }
    }
}
