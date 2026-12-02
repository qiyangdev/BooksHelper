import Foundation

nonisolated enum TranslationParagraphs {
    enum Failure: Error, Equatable {
        case incompleteResponse
    }

    struct Paragraph: Codable, Sendable {
        let id: Int
        let text: String
    }

    private struct TranslationResponse: Decodable {
        let translations: [String: String]
    }

    struct Stream {
        struct Update: Equatable {
            let index: Int
            let text: String
        }

        private var depth = 0
        private var inString = false
        private var escaped = false
        private var item = Data()
        private var content = Data()
        private var emitted: Set<Int> = []
        private let expectedIDs: [Int]
        private static let itemPrefix = try! NSRegularExpression(
            pattern: #"^\s*"([0-9]+)"\s*:\s*""#
        )

        init(expectedIDs: [Int]) {
            self.expectedIDs = expectedIDs
        }

        mutating func append(_ chunk: String) throws -> [Update] {
            content.append(contentsOf: chunk.utf8)
            var updates: [Update] = []
            for byte in chunk.utf8 {
                if depth == 2, inString || (byte != UInt8(ascii: ",") && byte != UInt8(ascii: "}")) {
                    item.append(byte)
                }
                if inString {
                    if escaped { escaped = false }
                    else if byte == UInt8(ascii: "\\") { escaped = true }
                    else if byte == UInt8(ascii: "\"") {
                        inString = false
                        if depth == 2, let (index, fragment) = currentTranslation() {
                            guard let text = try? JSONDecoder().decode(String.self, from: Data(("\"" + fragment).utf8)),
                                  emitted.insert(index).inserted,
                                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                                throw Failure.incompleteResponse
                            }
                            updates.append(Update(index: index, text: text))
                        }
                    }
                    continue
                }
                switch byte {
                case UInt8(ascii: "\"") where depth > 0:
                    inString = true
                case UInt8(ascii: "{"):
                    depth += 1
                case UInt8(ascii: ",") where depth == 2:
                    item.removeAll(keepingCapacity: true)
                case UInt8(ascii: "}") where depth > 0:
                    depth -= 1
                default:
                    break
                }
            }
            return updates
        }

        func finish() throws -> [String] {
            guard emitted.count == expectedIDs.count else { throw Failure.incompleteResponse }
            return try TranslationParagraphs.decodeTranslations(String(decoding: content, as: UTF8.self), expectedIDs: expectedIDs)
        }

        private func currentTranslation() -> (Int, Substring)? {
            let buffered = String(decoding: item, as: UTF8.self)
            guard let match = Self.itemPrefix.firstMatch(in: buffered, range: NSRange(buffered.startIndex..., in: buffered)),
                  let idRange = Range(match.range(at: 1), in: buffered),
                  let index = Int(buffered[idRange]), expectedIDs.contains(index),
                  let prefix = Range(match.range, in: buffered) else { return nil }
            return (index, buffered[prefix.upperBound...])
        }

        func partialUpdate() -> Update? {
            guard depth == 2, inString, let (index, fragment) = currentTranslation(),
                  !emitted.contains(index) else { return nil }
            // A chunk can end partway through an escape or a UTF-16 surrogate pair.
            for trailingCount in 0...min(12, fragment.count) {
                let json = "\"" + fragment.dropLast(trailingCount) + "\""
                if let text = try? JSONDecoder().decode(String.self, from: Data(json.utf8)),
                   !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return Update(index: index, text: text)
                }
            }
            return nil
        }
    }


    static func batches(_ paragraphs: [String]) -> [[Paragraph]] {
        var batches: [[Paragraph]] = []
        var batch: [Paragraph] = []
        var byteCount = 0
        for (id, text) in paragraphs.enumerated() where text.rangeOfCharacter(from: .letters) != nil {
            let bytes = text.utf8.count
            if !batch.isEmpty, byteCount + bytes > 4_000 {
                batches.append(batch)
                batch = []
                byteCount = 0
            }
            batch.append(Paragraph(id: id, text: text))
            byteCount += bytes
        }
        if !batch.isEmpty { batches.append(batch) }
        return batches
    }

    static func decodeTranslations(_ content: String, expectedIDs: [Int]) throws -> [String] {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let json: String
        if text.hasPrefix("```"), text.hasSuffix("```"), let newline = text.firstIndex(of: "\n") {
            let end = text.index(text.endIndex, offsetBy: -3)
            guard newline < end else { throw Failure.incompleteResponse }
            json = String(text[text.index(after: newline)..<end])
        } else {
            json = text
        }
        guard let payload = try? JSONDecoder().decode(TranslationResponse.self, from: Data(json.utf8)),
              payload.translations.count == expectedIDs.count else { throw Failure.incompleteResponse }
        let items = expectedIDs.compactMap { payload.translations[String($0)] }
        guard items.count == expectedIDs.count,
              items.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw Failure.incompleteResponse
        }
        return items
    }
}
