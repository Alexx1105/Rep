import Foundation
import Supabase
import SwiftData
import Testing
@testable import Rep

@MainActor
struct McpClientManagerTests {
    private func payload(title: String? = "Test note", content: String = "REP-MCP-UNIT-TEST") -> [String: AnyJSON] {
        var record: [String: AnyJSON] = [
            "source": .string("gpt-mcp"),
            "content": .string(content),
            "format": .string("plain"),
            "sent_at": .string("2026-11-28T16:00:00Z")
        ]
        if let title { record["title"] = .string(title) }
        return record
    }

    private func decode(_ payload: [String: AnyJSON]) throws -> RepGptNotesPayload {
        try JSONDecoder().decode(RepGptNotesPayload.self, from: JSONEncoder().encode(payload))
    }

    @Test func emptyStreamCompletes() async throws {
        let container = try ModelContainer(for: McpNotes.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let stream = AsyncStream<[String: AnyJSON]> { $0.finish() }
        try await McpClientManager().decodeServerPayload(broadcast: stream, userID: "test-user", context: container.mainContext)
    }

    @Test func secondFreeImportRequestsPaymentSheet() async throws {
        var lifetimeImportCount = 0
        let accessManager = McpAccessManager { _ in
            McpImportAccessState(hasPaidAccess: false, lifetimeImportCount: lifetimeImportCount)
        }
        var paymentSheetPresentationCount = 0
        let onPaymentRequired = { paymentSheetPresentationCount += 1 }

        let firstImportAllowed = try await accessManager.userCanImport(
            pageID: "first-page", onPaymentRequired: onPaymentRequired
        )
        #expect(firstImportAllowed)
        #expect(paymentSheetPresentationCount == 0)

        lifetimeImportCount = 1
        let secondImportAllowed = try await accessManager.userCanImport(
            pageID: "second-page", onPaymentRequired: onPaymentRequired
        )
        #expect(!secondImportAllowed)
        #expect(paymentSheetPresentationCount == 1)
    }

    @Test func acceptsPlainNoteWithSnakeCaseTimestamp() throws {
        let note = try decode(payload())
        #expect(note.sent_at == "2026-11-28T16:00:00Z")
        #expect(note.content == "REP-MCP-UNIT-TEST")
    }

    @Test func acceptsMissingOptionalTitle() throws {
        let note = try decode(payload(title: nil))
        #expect(note.title == nil)
    }

    @Test func acceptsMarkdownAndUnicode() throws {
        let content = "# Notes\n\n- Café ☕️\n- 你好"
        var record = payload(content: content)
        record["format"] = .string("markdown")
        let note = try decode(record)
        #expect(note.content == content)
        #expect(note.format == "markdown")
    }

    @Test func missingRequiredContentThrowsDecodingError() {
        var note = payload()
        note.removeValue(forKey: "content")
        #expect(throws: DecodingError.self) {
            try decode(note)
        }
    }

    @Test func numericContentThrowsDecodingError() {
        var note = payload()
        note["content"] = .integer(42)
        #expect(throws: DecodingError.self) {
            try decode(note)
        }
    }
}
