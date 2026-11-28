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


class McpClientManager {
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
                let mcpNotesTitle: String = decodeNotes.title ?? ""
                let mcpNotesContent: String = decodeNotes.content
                
                do {
                    let mcpContent = McpNotes(pageID: UUID().uuidString, title: decodeNotes.title, content: mcpNotesContent)
                    context.insert(mcpContent)
                    try context.save()

                    McpNotesUpsert.retryUpsert(pageID: mcpContent.pageID, title: mcpNotesTitle, content: mcpNotesContent)
                    
                } catch {
                    print("failed to cache content locally", ErrorDesc.persistenceError, error)
                }
                
            } catch {
                print("print failed to decode", ErrorDesc.decodeError, error)
            }
        }
    }
}

