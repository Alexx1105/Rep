//
//  PaymentStoreMcpAccessManager.swift
//  Rep
//
//  Created by alex haidar on 12/12/26.
/* Central manager for the user's current mcp feature access status.
 Supabase remains authoritative for reserving and consuming credits. */
import Foundation


struct McpImportAccessState {
    let hasPaidAccess: Bool
    let lifetimeImportCount: Int
}


@MainActor
final class McpAccessManager {
    init(loadAccessStatus: @escaping (String) async throws -> McpImportAccessState) {
        self.loadAccessStatus = loadAccessStatus
    }
    
    public let loadAccessStatus: (String) async throws -> McpImportAccessState
    static let shared = McpAccessManager { _ in
        let paymentStore = PaymentStore.shared
        try await paymentStore.refreshResolvedEntitlement()

        if paymentStore.hasPaidAccess {
            return McpImportAccessState(hasPaidAccess: paymentStore.hasPaidAccess, lifetimeImportCount: 0)
        }

        guard let consumed = paymentStore.usage?.consumed else { throw CreditBucketError.noCurrentBucket }
        let importCount: Int = NSDecimalNumber(decimal: consumed).intValue
        return McpImportAccessState(hasPaidAccess: paymentStore.hasPaidAccess, lifetimeImportCount: importCount)
    }
    
    func userCanImport(pageID: String, onPaymentRequired: (() -> Void)?) async throws -> Bool {
        let accessStatus = try await loadAccessStatus(pageID)
        guard accessStatus.hasPaidAccess || accessStatus.lifetimeImportCount < 1 else {
            onPaymentRequired?()
            return false
        }
        return true
    }
}
