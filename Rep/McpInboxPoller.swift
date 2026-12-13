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
    var onPaymentRequired: (() -> Void)?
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
    
    func stopPollingNotes() { 
        task?.cancel()
        task = nil
    }
    
    
    @discardableResult
    func getQueuedMcpNotes(context: ModelContext, noteID: String? = nil) async throws -> String? {
        let polled = try await SupabaseClientManager.shared.queryQueuedMcpInboxNotes(noteID: noteID)
        var importedPageID: String?
        
        for notes in polled {
            try Task.checkCancellation()
            let mcpNotesTitle: String = (notes.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let mcpNotesContent: String = notes.content
            let pageID: String = notes.note_id ?? notes.id.uuidString.lowercased()
            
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
                importedPageID = pageID
                didPollerReturnMcpNotes = true
                
                let coordinator = DynamicNotesCoordinator(dataSource: .mcpNotes(mcpContent))
                McpNotesUpsert.retryUpsert(pageID: pageID, title: mcpContent.title ?? "", content: mcpNotesContent) {
                    try await coordinator.applyMcpChanges(
                        settings: settings, inboxID: notes.id.uuidString.lowercased(), sentAt: notes.sent_at
                    )
                }
            } catch {
                print("failed to cache MCP inbox content locally", ErrorDesc.persistenceError, error)
            }
        }
        return importedPageID
    }
}

