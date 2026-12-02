import Foundation
import OpenAI
import Testing
@testable import BooksHelper

@MainActor
struct OpenAITranslationTests {
    @Test func streamsStructuredTranslationsWithStableParagraphIDs() async throws {
        let events = [
            delta(#"{"translations":{"0":"第"#),
            delta(#"一段","1":"第二段"}}"#),
            try completedEvent(),
        ]
        let client = OpenAITranslation { query in
            #expect(query.model == "gpt-6-luna")
            #expect(query.store == false)
            #expect(query.stream == true)
            #expect(query.reasoning?.effort?.rawValue == "none")
            if let encoded = try? JSONEncoder().encode(query),
               let json = try? JSONSerialization.jsonObject(with: encoded) as? [String: Any] {
                let text = json["text"] as? [String: Any]
                let format = text?["format"] as? [String: Any]
                let schema = format?["schema"] as? [String: Any]
                let properties = schema?["properties"] as? [String: Any]
                let translations = properties?["translations"] as? [String: Any]
                #expect(format?["type"] as? String == "json_schema")
                #expect(format?["strict"] as? Bool == true)
                #expect(translations?["required"] as? [String] == ["0", "1"])
            } else {
                Issue.record("Failed to encode the OpenAI request")
            }
            return AsyncThrowingStream { continuation in
                for event in events { continuation.yield(event) }
                continuation.finish()
            }
        }

        var updates: [String] = []
        let result = try await client.translate(
            ["First paragraph", "Second paragraph"], source: .init(identifier: "en"),
            target: .init(identifier: "zh-Hans")
        ) { index, text, isComplete in
            updates.append("\(index):\(isComplete):\(text)")
        }
        #expect(updates == ["0:false:第", "0:true:第一段", "1:true:第二段"])
        #expect(result == ["第一段", "第二段"])
    }

    @Test func disconnectWithoutCompletionDoesNotReturnATranslation() async {
        let event = delta(#"{"translations":{"0":"第一段"}}"#)
        let client = OpenAITranslation { _ in
            AsyncThrowingStream { continuation in
                continuation.yield(event)
                continuation.finish()
            }
        }
        await #expect(throws: OpenAITranslation.Failure.incompleteResponse) {
            try await client.translate(["First paragraph"], source: nil, target: .init(identifier: "zh-Hans")) { _, _, _ in }
        }
    }

    private func delta(_ text: String) -> ResponseStreamEvent {
        .outputText(.delta(.init(
            _type: .response_outputText_delta, itemId: "msg_fixture", outputIndex: 0, contentIndex: 0,
            delta: text, sequenceNumber: 1, logprobs: []
        )))
    }

    private func completedEvent() throws -> ResponseStreamEvent {
        let json = """
            {
              "type": "response.completed", "sequence_number": 2,
              "response": {
                "id": "resp_fixture", "object": "response", "created_at": 1780000000, "model": "gpt-6-luna",
                "status": "completed", "output": [], "parallel_tool_calls": false, "tool_choice": "none", "tools": []
              }
            }
            """
        return try JSONDecoder().decode(ResponseStreamEvent.self, from: Data(json.utf8))
    }
}
