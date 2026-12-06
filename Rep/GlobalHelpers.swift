//
//  GlobalHelpers.swift
//  Rep
//
//  Created by alex haidar on 3/13/26.
//
/* General utility helpers */
import Foundation
import SwiftData
import Supabase


@MainActor
final class FetchAuth {
    static public func fetchAuthToken(providerId: String) throws -> String {
        let context = OauthProviderManager.shared.modelContext
        let fetchDescriptor: FetchDescriptor<AuthToken> = FetchDescriptor<AuthToken>(predicate: #Predicate { $0.providerId == providerId })
        let authToken = try context?.fetch(fetchDescriptor)
        
        guard let token = authToken?.first?.accessToken else { throw ErrorDesc.authTokenError }
        return token
    }
}


final class FetchSynced {
    static func fetchSyncPg(pageID: String, context: ModelContext) throws -> NotionPageMetaData? {             ///query synced page
        let fetchSyncPg = FetchDescriptor<NotionPageMetaData>(predicate: #Predicate {$0.pageID == pageID})
        print("all ids: \(pageID)")
        return try context.fetch(fetchSyncPg).first
    }
}

final class LastEdited: ObservableObject {
    @Published public var lastEdited: Date?
    static let shared = LastEdited()
}

final class FetchUnsynced {
    static public func fetchPg(pageID: String, context: ModelContext) throws -> UserPageTitle? {                     ///query un-synced page
        let fetchPg = FetchDescriptor<UserPageTitle>(predicate: #Predicate { $0.pageID == pageID })
        return try context.fetch(fetchPg).first
    }
}

final class ImportedNotesFetch {
    
    @MainActor
    static public func fetchPageContent(context: ModelContext, pageID: String) throws -> [UserPageContent] {
        let descriptor = FetchDescriptor<UserPageContent>(predicate: #Predicate { $0.userPageId == pageID }, sortBy: [SortDescriptor(\.id, order: .forward)])
        let result = try context.fetch(descriptor)
        
        guard !result.isEmpty else { throw ErrorDefinition.emptyContent }
        return result
    }
}


public struct QueryExisting: Codable {
    let page_id: String
}


public struct AppStoreUrl: Codable {
    let value: String?
}


public final class FetchAppStoreUrl {
    public static func fetchDesktopUrl() async -> String? {
        do {
            let query: AppStoreUrl = try await supabaseDBClient.from("app_config").select("value").eq("key", value: "rep_desktop_app_store_url").limit(1).execute().value
            return query.value
        } catch {
            print("no app store url")
            return nil
        }
    }
}


@MainActor
public final class RunSignOutFlow {
    let paymentStore: PaymentStore
    
    init(paymentStore: PaymentStore) {
        self.paymentStore = paymentStore
    }
    
    public func runSignOut() async {
        paymentStore.resetForSignOut()
        UserDefaults.standard.set(false, forKey: "user.signedIn")
        
        do {
            try await supabaseDBClient.auth.signOut()
        } catch {
            print("failed to sign out user", ErrorDesc.logoutError, error)
        }
        
    }
}


final class McpNotesUpsert {
    @MainActor
    static func retryUpsert(pageID: String, title: String, content: String, onSuccess: (@MainActor () async throws -> Void)? = nil) {
        if !pageID.isEmpty && !title.isEmpty {
            
            Task {
                while !Task.isCancelled {
                    do {
                        if !content.isEmpty {
                            try await SupabaseClientManager.shared.upsertMcpNotes(pageID: pageID, title: title, content: content)
                        }
                        try await onSuccess?()
                        break
                        
                    } catch is CancellationError {
                        return
                    } catch {
                        print("failed to upsert MCP notes or apply settings", SupabaseError.upsertError, error)
                        do {
                            try await Task.sleep(for: .milliseconds(300))
                        } catch {
                            return
                        }
                    }
                }
            }
        }
    }
}


@MainActor
final class McpSettingsPath {
    static let shared = McpSettingsPath()
    
    private var inFlight: [String: Task<Void, Error>] = [:]
    private var lastApplied: [String: Date] = [:]
    
    
    func applySettingsPath(pageID: String, sentAt: Date, onApply: @escaping @MainActor () async throws -> Void) async throws {
        while let pendingSettings = inFlight[pageID] {
            _ = await pendingSettings.result
            try Task.checkCancellation()
        }
        
        if let previousSettings = lastApplied[pageID], sentAt <= previousSettings { return }
        
        let task = Task { @MainActor in
            defer { inFlight.removeValue(forKey: pageID) }
            try Task.checkCancellation()
            try await onApply()
            lastApplied[pageID] = sentAt
        }
        
        inFlight[pageID] = task
        try await task.value
        
    }
}
