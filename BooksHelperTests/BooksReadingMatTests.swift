import AppKit
import CoreGraphics
import QuartzCore
import Testing
@testable import BooksHelper

@MainActor
struct BooksReadingMatTests {
    @Test func vocabularyTabDisplaysTheCurrentPageAndItsEmptyState() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 320, height: 516))
        view.rightWidth = 320
        let translation = BooksTranslation()
        translation.startForUITests()
        view.onSelectMode = { translation.selectMode($0) }
        translation.onOutputChange = { view.show($0) }
        translation.update(.paragraphs([BooksParagraph(text: "Cache", top: 0, height: 50)]))
        view.layout()

        let picker = try #require(view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let segment = BooksSidebarMode.vocabulary.rawValue
        #expect(picker.label(forSegment: segment) == "Key Vocabulary")
        #expect(view.bounds.contains(picker.frame))
        picker.selectedSegment = segment
        #expect(picker.sendAction(picker.action, to: picker.target))
        view.layout()

        let notes = try #require(view.subviews.compactMap { $0 as? NSScrollView }
            .first { !$0.isHidden }?.documentView as? NSTextView)
        #expect(notes.string == "Cache\nA definition for the fixture term.")
        translation.update(.paragraphs([BooksParagraph(text: "Latency", top: 0, height: 50)]))
        view.layout()
        #expect(notes.string == "Latency\nA definition for the fixture term.")

        view.show(.vocabulary([]))
        view.layout()
        let status = try #require(view.subviews.compactMap { $0 as? NSTextField }.first)
        #expect(!status.isHidden)
        #expect(status.stringValue == "No key vocabulary found on this page.")
    }

    @Test func rightEdgeIsAResizeHandleAndTextStaysInTheExposedArea() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 8, height: 516))
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        view.layout()
        let collapsedEdge = try #require(view.hitTest(CGPoint(x: 4, y: 258)))
        collapsedEdge.updateTrackingAreas()
        #expect(collapsedEdge.trackingAreas.contains {
            $0.options.contains([.activeAlways, .mouseEnteredAndExited, .mouseMoved])
        })
        #expect(collapsedEdge.acceptsFirstMouse(for: nil))
        #expect(!collapsedEdge.needsPanelToBecomeKey)
        #expect(collapsedEdge.accessibilityRole() == .splitter)
        #expect(!collapsedEdge.accessibilityPerformPress())
        #expect(!view.hasRoomForText)
        #expect(reader.isHidden)

        view.rightWidth = 320
        view.setFrameSize(CGSize(width: 320, height: 516))
        view.show(.paragraphs([BooksParagraph(text: "Current Books page", top: 0, height: 50)]))
        view.layout()
        let expandedEdge = try #require(view.hitTest(CGPoint(x: 316, y: 258)))
        #expect(expandedEdge === collapsedEdge)
        #expect(view.hasRoomForText)
        #expect(!reader.isHidden)
        #expect(reader.frame == CGRect(x: 16, y: 16, width: 288, height: 451))
        #expect(reader.frame.maxX < expandedEdge.frame.minX)
        #expect((reader.documentView?.subviews.first as? NSTextView)?.string == "Current Books page")

        let originalReaderFrame = reader.frame
        view.rightWidth = 319
        view.setFrameSize(CGSize(width: 319, height: 516))
        view.show(.paragraphs([BooksParagraph(text: "Next Books page", top: 0, height: 50)]))
        view.layout()
        #expect(reader.isHidden)
        #expect(reader.frame == originalReaderFrame)
        #expect((reader.documentView?.subviews.first as? NSTextView)?.string == "Current Books page")

        view.rightWidth = 420
        view.setFrameSize(CGSize(width: 420, height: 516))
        view.layout()
        #expect(!reader.isHidden)
        #expect(reader.frame.width == originalReaderFrame.width + 100)
        #expect((reader.documentView?.subviews.first as? NSTextView)?.string == "Next Books page")

        view.rightWidth = 360
        view.setFrameSize(CGSize(width: 360, height: 516))
        view.layout()
        #expect(!reader.isHidden)
        #expect(reader.frame.width == originalReaderFrame.width + 40)

        view.show(nil)
        view.layout()
        #expect(reader.isHidden)
    }

    @Test func translationStatusIsCenteredInPlaceOfParagraphs() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 320, height: 516))
        view.rightWidth = 320
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(reader.documentView)
        let status = try #require(view.subviews.compactMap { $0 as? NSTextField }.first)
        let indicator = try #require(view.subviews.compactMap { $0 as? NSProgressIndicator }.first)

        view.show(.paragraphs([BooksParagraph(text: "Previous translation", top: 0, height: 50)]))
        view.layout()
        view.show(.loading)
        view.layout()
        #expect(reader.isHidden)
        #expect(!status.isHidden)
        #expect(status.stringValue == String(localized: "Translating…"))
        #expect(status.alignment == .center)
        #expect(status.frame.midX == view.bounds.midX)
        #expect(!indicator.isHidden)
        #expect(indicator.style == .spinning && indicator.isIndeterminate)
        #expect(indicator.frame.midX == view.bounds.midX)
        #expect(status.frame.union(indicator.frame).midY == view.bounds.midY - 16.5)
        view.show(.translationUnavailable("The required language packs aren’t ready."))
        view.layout()
        #expect(reader.isHidden)
        #expect(status.isHidden)
        #expect(indicator.isHidden)

        view.show(.paragraphs([BooksParagraph(text: "Current translation", top: 0, height: 50)]))
        view.layout()
        #expect(status.isHidden)
        #expect(indicator.isHidden)
        #expect(!reader.isHidden)
        #expect((document.subviews.first as? NSTextView)?.string == "Current translation")
    }

    @Test func translatedParagraphsFollowSourcePositionsAndAvoidOverlap() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        view.rightWidth = 320
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(reader.documentView)
        let longText = String(repeating: "This paragraph is long enough to wrap. ", count: 20)
        view.show(.paragraphs([
            BooksParagraph(text: "Short translation", top: 48, height: 35),
            BooksParagraph(text: longText, top: 96, height: 24),
            BooksParagraph(text: "Following translation", top: 124, height: 35),
        ]))
        view.layout()

        let blocks = document.subviews.compactMap { $0 as? NSTextView }
        try #require(blocks.count == 3)
        #expect(blocks[0].frame.minY == 7)
        #expect(blocks[0].frame.height == 35)
        #expect(blocks[1].frame.minY == 55)
        #expect(blocks[1].frame.height == 24)
        #expect(blocks[2].frame.minY == 83)
        #expect(blocks[2].frame.minY >= blocks[1].frame.maxY)
        #expect(document.frame.height >= blocks[2].frame.maxY)
        #expect(document.frame.height == reader.contentSize.height)
    }

    @Test func replacingAPlaceholderKeepsBothColumnsInPlace() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 640, height: 200))
        view.rightWidth = 640
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(reader.documentView)
        var paragraphs = [
            BooksParagraph(text: "First paragraph", top: 20, height: 40),
            BooksParagraph(text: "Second paragraph", top: 48, height: 40, column: .right),
        ]
        paragraphs[0].isTranslationPlaceholder = true
        view.show(.paragraphs(paragraphs))
        view.layout()
        let blocks = document.subviews.compactMap { $0 as? NSTextView }
        try #require(blocks.count == 2)
        let frames = blocks.map(\.frame)

        func textColor(_ block: NSTextView) -> NSColor? {
            block.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        }
        #expect(textColor(blocks[0]) == .secondaryLabelColor)
        #expect(textColor(blocks[1]) == .labelColor)

        paragraphs[0].translationPrefix = "译"
        view.show(.paragraphs(paragraphs))
        view.layout()
        let overlay = try #require(document.subviews.compactMap { $0 as? NSTextView }.first { $0.string == "译" })
        let source = blocks[0]
        let layout = try #require(source.layoutManager)
        let lastWord = ("First " as NSString).length
        #expect(source.string == "First paragraph")
        #expect(source.frame == overlay.frame)
        #expect(textColor(source) == .secondaryLabelColor)
        #expect(textColor(overlay) == .labelColor)
        #expect(layout.temporaryAttribute(.foregroundColor, atCharacterIndex: 4, effectiveRange: nil) as? NSColor == .clear)
        #expect(layout.temporaryAttribute(.foregroundColor, atCharacterIndex: lastWord, effectiveRange: nil) == nil)
        let lastWordGlyph = layout.glyphIndexForCharacter(at: lastWord)
        let lastWordPosition = layout.location(forGlyphAt: lastWordGlyph)

        paragraphs[0].translationPrefix = "译文"
        view.show(.paragraphs(paragraphs))
        view.layout()
        #expect(source.string == "First paragraph")
        #expect(overlay.string == "译文")
        #expect(layout.location(forGlyphAt: lastWordGlyph) == lastWordPosition)

        paragraphs[0].translationPrefix = nil
        paragraphs[0].isTranslationPlaceholder = false
        view.show(.paragraphs(paragraphs))
        view.layout()
        let updated = document.subviews.compactMap { $0 as? NSTextView }
        #expect(updated == blocks)
        #expect(updated.map(\.frame) == frames)
        #expect(updated.map(\.string) == paragraphs.map(\.text))
        #expect(textColor(updated[0]) == .labelColor)
    }

    @Test func streamingUpdatesReplaceTheActiveLocalFade() async throws {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        view.rightWidth = 320
        let window = NSWindow(
            contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.contentView = view
        window.alphaValue = 0
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }

        var paragraph = BooksParagraph(text: "Some source words stay visible", top: 24, height: 44)
        paragraph.isTranslationPlaceholder = true
        view.show(.paragraphs([paragraph]))
        view.layout()
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(reader.documentView)

        func fades() -> [CALayer] {
            document.subviews.flatMap { $0.layer?.sublayers ?? [] }
                .filter { $0.animation(forKey: "replacement") != nil }
        }
        paragraph.translationPrefix = "译"
        view.show(.paragraphs([paragraph]))
        view.layout()
        let initialFades = fades()
        #expect(initialFades.count == 2)

        paragraph.translationPrefix = "译文"
        view.show(.paragraphs([paragraph]))
        view.layout()
        #expect(initialFades.allSatisfy { $0.superlayer == nil })
        #expect(!fades().isEmpty)
        let texts = document.subviews.compactMap { ($0 as? NSTextView)?.string }
        #expect(texts.contains("译文"))

        paragraph.replaceWithTranslation("译文已完成。")
        paragraph.translationPrefix = nil
        paragraph.isTranslationPlaceholder = false
        view.show(.paragraphs([paragraph]))
        view.layout()
        let blocks = document.subviews.compactMap { $0 as? NSTextView }
        #expect(blocks.map(\.string) == ["译文已完成。"])
        #expect(fades().isEmpty)
        let finishing = try #require(blocks.first?.layer?.sublayers?.first {
            $0.animation(forKey: "sourceCompletion") != nil
        })
        #expect(finishing.opacity == 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(finishing.superlayer == nil)
    }

    @Test func originalFontRunsSurviveNewlinesAndTranslationUsesThePrimaryFont() throws {
        let document = BooksParagraphDocument()
        let viewport = CGSize(width: 280, height: 160)
        let normal = BooksParagraph.Font(name: "Times Roman", family: "Times", visibleName: nil, size: 19.5)
        let bold = BooksParagraph.Font(name: "Times Bold", family: "Times", visibleName: nil, size: 19.5)
        let source = "📚 Source\n\nBold"
        let boldRange = (source as NSString).range(of: "Bold")
        var paragraph = BooksParagraph(text: source, top: 0, height: 100, typography: .init(runs: [
            .init(range: NSRange(location: 0, length: boldRange.location), font: normal),
            .init(range: boldRange, font: bold),
        ]))

        func storage(for text: String) throws -> NSTextStorage {
            let view = document.subviews.compactMap { $0 as? NSTextView }.first { $0.string == text }
            return try #require(view?.textStorage)
        }

        paragraph.isTranslationPlaceholder = true
        paragraph.translationPrefix = "A 译文"
        _ = document.show([paragraph], viewport: viewport, topOffset: 0)
        let original = try storage(for: "📚 Source Bold")
        let originalBoldRange = (original.string as NSString).range(of: "Bold")
        let originalFont = try #require(original.attribute(.font, at: 3, effectiveRange: nil) as? NSFont)
        let boldFont = try #require(original.attribute(.font, at: originalBoldRange.location, effectiveRange: nil) as? NSFont)
        #expect(originalFont.familyName == "Times")
        #expect(originalFont.pointSize == 19.5)
        #expect(NSFontManager.shared.traits(of: boldFont).contains(.boldFontMask))
        let prefix = try storage(for: "A 译文")
        #expect(prefix.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == originalFont)
        let fallbackFont = try #require(prefix.attribute(.font, at: 2, effectiveRange: nil) as? NSFont)
        #expect(fallbackFont.pointSize == originalFont.pointSize)

        paragraph.replaceWithTranslation("A 完整译文")
        paragraph.isTranslationPlaceholder = false
        paragraph.translationPrefix = nil
        _ = document.show([paragraph], viewport: viewport, topOffset: 0)
        let translated = try storage(for: "A 完整译文")
        #expect(translated.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == originalFont)
        #expect(translated.attribute(.font, at: 2, effectiveRange: nil) as? NSFont == fallbackFont)
    }

    @Test func wideningSidebarRemovesTruncationWithoutMovingSourceAnchor() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 320, height: 516))
        view.rightWidth = 320
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(reader.documentView)
        view.show(.paragraphs([
            BooksParagraph(
                text: "A readable translation should remain on its original lines\nwhen the sidebar grows a little wider.",
                top: 48,
                height: 45
            ),
        ]))
        view.layout()

        let block = try #require(document.subviews.first as? NSTextView)
        let layout = try #require(block.layoutManager)
        let container = try #require(block.textContainer)
        func truncated() -> Bool {
            layout.ensureLayout(for: container)
            var hasEllipsis = false
            layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, glyphs, _ in
                hasEllipsis = hasEllipsis || layout.truncatedGlyphRange(inLineFragmentForGlyphAt: glyphs.location).length > 0
            }
            return hasEllipsis
        }

        #expect(truncated())
        let initialFrame = block.frame

        view.rightWidth = 520
        view.setFrameSize(CGSize(width: 520, height: 516))
        view.layout()

        #expect(!truncated())
        #expect(block.frame.minY == initialFrame.minY)
        #expect(block.frame.height == initialFrame.height)
        #expect(document.frame.height == reader.contentSize.height)
    }

    @Test func translationContinuesIntoTheRightColumnWithoutMovingItsNextParagraph() throws {
        let view = BooksReadingMat(frame: CGRect(x: 0, y: 0, width: 640, height: 200))
        view.rightWidth = 640
        let reader = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try #require(reader.documentView)
        view.show(.paragraphs([
            BooksParagraph(text: "Left opening", top: 20, height: 40),
            BooksParagraph(
                text: String(repeating: "The translation continues on the next page. ", count: 8),
                top: 100, height: 40, continuation: .init(column: .right, top: 20, height: 60)
            ),
            BooksParagraph(text: "Right following", top: 100, height: 40, column: .right),
        ]))
        view.layout()

        let blocks = document.subviews.compactMap { $0 as? NSTextView }
        try #require(blocks.count == 4)
        #expect(blocks[0].frame.minY == blocks[2].frame.minY)
        #expect(blocks[1].frame.minY == blocks[3].frame.minY)
        #expect(blocks[0].frame.maxX < blocks[2].frame.minX)
        let firstContainer = try #require(blocks[1].textContainer)
        let secondContainer = try #require(blocks[2].textContainer)
        let layout = try #require(blocks[1].layoutManager)
        #expect(blocks[2].layoutManager === layout)
        let firstRange = layout.glyphRange(for: firstContainer)
        let secondRange = layout.glyphRange(for: secondContainer)
        #expect(firstRange.length > 0)
        #expect(secondRange.length > 0)
        #expect(NSMaxRange(firstRange) == secondRange.location)
    }
}
