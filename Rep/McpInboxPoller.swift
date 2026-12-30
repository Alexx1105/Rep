//
//  McpInboxPoller.swift
//  Rep
//
//  Created by alex haidar on 11/29/26.
/* Polls the durable inbox for notes sent by MCP. */
import Supabase
import SwiftData
import Foundation


@MainActor
final class McpInboxPoller: ObservableObject {
    private init() {}
    
    static let shared = McpInboxPoller()
    @Published var didPollerReturnMcpNotes: Bool = false
    var onPaymentRequired: (() -> Void)?
    
    func pollInbox(context: ModelContext) async {
        while !Task.isCancelled {
            do {
                try await getQueuedMcpNotes(context: context)
            } catch is CancellationError {
                return
            } catch {
                print("failed to poll MCP inbox", ErrorDesc.taskError, error)
            }

            try? await Task.sleep(for: .seconds(3))
        }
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
                let canImport = try await McpAccessManager.shared.userCanImport(
                    pageID: pageID, onPaymentRequired: onPaymentRequired
                )
                try Task.checkCancellation()
                guard canImport else { continue }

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
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                print("failed to cache MCP inbox content locally", ErrorDesc.persistenceError, error)
            }
        }
        return importedPageID
    }
}

