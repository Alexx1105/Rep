//
//  McpClient.swift
//  Rep
//
//  Created by alex haidar on 11/26/26.
/* Handle supabase realtime subscription
   and recieving notes from rep mcp client */
import Foundation
import Supabase
import SwiftData


@MainActor
class McpClientManager {
    var onPaymentRequired: (() -> Void)?

    func supabaseRealtimeListener(context: ModelContext) async throws {
        let session: Session = try await supabaseDBClient.auth.session
        let userID: String = session.user.id.uuidString.lowercased()
        let realtimeChannel: RealtimeChannelV2 = supabaseDBClient.channel("user:\(userID)") { config in
            config.isPrivate = true
        }
        let broadcast = realtimeChannel.broadcastStream(event: "rep-gpt-notes")
        
        try await realtimeChannel.subscribeWithError()
        try await decodeServerPayload(broadcast: broadcast, userID: userID, context: context)
    }
    
    
    func decodeServerPayload(broadcast: AsyncStream<[String: AnyJSON]>, userID: String, context: ModelContext) async throws {
        for await notes in broadcast {
            guard let payload: AnyJSON = notes["payload"] else { continue }
            
            do {
                let encoder = try JSONEncoder().encode(payload)
                let decoder = JSONDecoder()
            
                let decodeNotes = try decoder.decode(RepGptNotesPayload.self, from: encoder)
                let mcpNotesTitle: String = (decodeNotes.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let mcpNotesContent: String = decodeNotes.content
                let pageID: String = decodeNotes.note_id ?? UUID().uuidString
                var settings: RepGptNotesSettings?
                
                do {
                    settings = try Self.decodeSettingsControlPayload(data: encoder)
                } catch {
                    print("failed to decode MCP settings", ErrorDesc.decodeError, error)
                }
                
                do {
                    guard try await McpAccessManager.shared.userCanImport(
                        pageID: pageID, onPaymentRequired: onPaymentRequired
                    ) else {
                        continue
                    }

                    let existingNote = FetchDescriptor<McpNotes>(predicate: #Predicate { $0.pageID == pageID })
                    let mcpContent: McpNotes
                    if let existingContent = try context.fetch(existingNote).first {
                        mcpContent = existingContent
                        
                        if !mcpNotesContent.isEmpty {
                            guard !mcpNotesTitle.isEmpty || !(mcpContent.title ?? "").isEmpty else { continue }
                            if !mcpNotesTitle.isEmpty {
                                mcpContent.title = mcpNotesTitle
                            }
                            mcpContent.content = mcpNotesContent
                        }
                        
                    } else {
                        guard !mcpNotesTitle.isEmpty && !mcpNotesContent.isEmpty else { continue }
                        mcpContent = McpNotes(pageID: pageID, title: mcpNotesTitle, content: mcpNotesContent)
                        context.insert(mcpContent)
                    }
                    try context.save()

                    let coordinator = DynamicNotesCoordinator(dataSource: .mcpNotes(mcpContent))
                    let decodedSettings = settings
                    McpNotesUpsert.retryUpsert(pageID: mcpContent.pageID, title: mcpContent.title ?? "", content: mcpNotesContent) {
                        if let decodedSettings {
                            try await coordinator.applyMcpChanges(
                                settings: decodedSettings, inboxID: decodeNotes.note_id, sentAt: decodeNotes.sent_at
                            )
                        }
                    }
                    
                } catch {
                    print("failed to cache content locally", ErrorDesc.persistenceError, error)
                }
                
            } catch {
                print("print failed to decode notes", ErrorDesc.decodeError, error)
            }
        }
    }
    
    
    static func decodeSettingsControlPayload(data: Data) throws -> RepGptNotesSettings {
        let decodedTools: RepGptNotesSettings = try JSONDecoder().decode(RepGptNotesSettings.self, from: data)
        return decodedTools
    }
}

