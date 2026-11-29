//
//  McpInboxPoller.swift
//  Rep
//
//  Created by alex haidar on 11/29/26.
/* Polling function to fetch durable
 stored notes send from mcp on appear */
import Supabase
import SwiftData
import Foundation


@MainActor
final class McpInboxPoller: ObservableObject {
    private init() {}
    
    static let shared = McpInboxPoller()
    @Published var didPollerReturnMcpNotes: Bool = false
    private var task: Task<Void, Never>?
    
    func startPollingInbox(context: ModelContext) {
        task?.cancel()
        
        task = Task {
            while !Task.isCancelled {
                do {
                    try await getQueuedMcpNotes(context: context)
                    try? await Task.sleep(for: .seconds(10))
                } catch {
                    print("failed to start polling", ErrorDesc.taskError, error)
                    try? await Task.sleep(for: .seconds(10))
                }
            }
        }
    }
    
    func stopPollingNotes() {  //TODO: call downstream
        task?.cancel()
        task = nil
    }
    
    
    func getQueuedMcpNotes(context: ModelContext) async throws {
        let polled = try await SupabaseClientManager.shared.queryQueuedMcpInboxNotes()
        print("[MCP inbox] fetched \(polled.count) ready notes")
        
        for notes in polled {
            let mcpNotesTitle: String = notes.title ?? ""
            let mcpNotesContent: String = notes.content
            let pageID: String = notes.id.uuidString.lowercased()
            
            let mcpSchedule: RepGptNotesSettings.RepGptNotesSchedule? = notes.schedule.map {
                RepGptNotesSettings.RepGptNotesSchedule(intervalSeconds: $0.interval_seconds)
            }
            
            let mcpBatchSize: Int? = notes.batch_size
            let mcpOrderingMode: NotesConfig.NotesOrder? = notes.ordering_mode.flatMap {
                NotesConfig.NotesOrder(rawValue: $0)
            }
            
            if notes.ordering_mode != nil && mcpOrderingMode == nil {
                print("invalid MCP inbox ordering mode", ErrorDesc.configError)
                continue
            }
            
            let settings = RepGptNotesSettings(schedule: mcpSchedule, batchSize: mcpBatchSize, orderingMode: mcpOrderingMode)
            
            do {
                let existingNote = FetchDescriptor<McpNotes>(predicate: #Predicate { $0.pageID == pageID })
                let mcpContent: McpNotes
                if let existingContent = try context.fetch(existingNote).first {
                    mcpContent = existingContent
                    mcpContent.title = notes.title
                    mcpContent.content = mcpNotesContent
                    
                } else {
                    mcpContent = McpNotes(pageID: pageID, title: notes.title, content: mcpNotesContent)
                    context.insert(mcpContent)
                }
                try context.save()
                didPollerReturnMcpNotes = true
                
                let coordinator = DynamicNotesCoordinator(dataSource: .mcpNotes(mcpContent))
                McpNotesUpsert.retryUpsert(pageID: pageID, title: mcpNotesTitle, content: mcpNotesContent) {
                    try await coordinator.applyMcpChanges(settings: settings)
                }
            } catch {
                print("failed to cache MCP inbox content locally", ErrorDesc.persistenceError, error)
            }
        }
    }
}

