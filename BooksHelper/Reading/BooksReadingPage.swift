import CoreGraphics
import CoreText
import Foundation

nonisolated struct BooksParagraph: Equatable, Sendable {
    enum Column: Equatable, Sendable {
        case left, right

        var opposite: Self { self == .left ? .right : .left }
    }

    struct Position: Equatable, Sendable {
        let column: Column
        let top: CGFloat
        let height: CGFloat
    }

    struct Font: Equatable, Hashable, Sendable {
        let name: String
        let family: String?
        let visibleName: String?
        let size: CGFloat
    }

    struct FontRun: Equatable, Sendable {
        let range: NSRange
        let font: Font
    }

    struct Typography: Equatable, Sendable {
        let runs: [FontRun]
        let primaryFont: Font?

        init(runs: [FontRun] = []) {
            self.runs = runs
            var lengths: [Font: Int] = [:]
            for run in runs { lengths[run.font, default: 0] += run.range.length }
            primaryFont = runs.max { lengths[$0.font, default: 0] < lengths[$1.font, default: 0] }?.font
        }

        private init(primaryFont: Font?) {
            runs = []
            self.primaryFont = primaryFont
        }

        var forTranslation: Self { Self(primaryFont: primaryFont) }
    }

    private(set) var text: String
    private(set) var typography: Typography
    let isCodeBlock: Bool
    var isTranslationPlaceholder = false
    var showsTranslationShimmer = false
    var translationPrefix: String?
    let position: Position
    let continuation: Position?

    init(
        text: String, top: CGFloat, height: CGFloat, column: Column = .left, continuation: Position? = nil,
        typography: Typography = .init()
    ) {
        self.text = text
        position = Position(column: column, top: top, height: height)
        self.continuation = continuation
        self.typography = typography
        isCodeBlock = Self.isCodeBlock(text, typography: typography)
    }

    var isTranslatable: Bool { !isCodeBlock && text.rangeOfCharacter(from: .letters) != nil }

    mutating func replaceWithTranslation(_ translation: String) {
        text = translation
        typography = typography.forTranslation
    }

    private static func isCodeBlock(_ text: String, typography: Typography) -> Bool {
        if text.hasPrefix("```") || text.hasPrefix("~~~") { return true }
        // Books exposes preformatted code as static text. A mixed-font prose paragraph can contain inline code.
        let runs = typography.runs
        guard !runs.isEmpty, runs.reduce(0, { $0 + $1.range.length }) == text.utf16.count else { return false }
        return Set(runs.map(\.font)).allSatisfy { font in
            let face = CTFontCreateWithName(font.name as CFString, font.size, nil)
            return CTFontGetSymbolicTraits(face).contains(.traitMonoSpace)
        }
    }
}

nonisolated enum BooksSidebarMode: Int {
    case translation, summary, vocabulary
}

nonisolated struct BooksVocabularyEntry: Decodable, Equatable, Sendable {
    let term: String
    let definition: String
}

nonisolated enum BooksPageContent: Equatable, Sendable {
    case loading
    case noText
    case paragraphs([BooksParagraph])
    case summarizing
    case summary(String)
    case extractingVocabulary
    case vocabulary([BooksVocabularyEntry])
    case translationUnavailable(String)
}

nonisolated struct BooksReadingPage: Sendable {
    let content: BooksPageContent
    let isTwoColumn: Bool?
}
