import Foundation
import Supabase
import SwiftUI

struct ChatGPTConnectionRoute: Identifiable {
    let id: String

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "musclememory.kimchilabs.com",
              components.user == nil, components.password == nil, components.port == nil else { return nil }

        let queryItems = components.queryItems ?? []
        switch (components.host?.lowercased(), components.path) {
        case ("callback", ""), ("callback", "/"):
            let providers = queryItems.filter { $0.name == "provider" }
            guard providers.count == 1, providers[0].value == "chatgpt" else { return nil }
        case ("oauth", "/chatgpt"):
            break
        default:
            return nil
        }

        let ids = queryItems.filter { $0.name == "authorization_id" }
        guard ids.count == 1, let id = ids[0].value, !id.isEmpty,
              id.utf8.allSatisfy({ Self.authorizationIDCharacters.contains($0) }) else { return nil }
        self.id = id
    }

    private static let authorizationIDCharacters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-".utf8)

    // Send the reviewed account's token without the shared client's automatic Authorization override.
    private static let confirmationClient = FunctionsClient(
        url: URL(string: "https://oxgumwqxnghqccazzqvw.supabase.co/functions/v1")!,
        headers: supabaseDBClient.headers
    )

    func confirm(accountID: UUID) async throws {
        let session = try await supabaseDBClient.auth.session
        do {
            try await confirm(using: session, accountID: accountID)
        } catch FunctionsError.httpError(code: 401, data: _) {
            try Task.checkCancellation()
            guard let currentSession = supabaseDBClient.auth.currentSession else { throw AuthError.sessionMissing }
            guard currentSession.user.id == accountID else {
                throw ConfirmationError.accountChanged
            }
            let refreshedSession = try await supabaseDBClient.auth.refreshSession()
            try await confirm(using: refreshedSession, accountID: accountID)
        }
    }

    private func confirm(using session: Session, accountID: UUID) async throws {
        try Task.checkCancellation()
        guard session.user.id == accountID else { throw ConfirmationError.accountChanged }

        let _: ConfirmationResponse = try await Self.confirmationClient.invoke(
            "oauth-mcp-consent",
            options: FunctionInvokeOptions(
                method: .post,
                headers: ["Authorization": "Bearer \(session.accessToken)"],
                body: ["action": "ios_confirm", "authorization_id": id]
            )
        )
    }

    private struct ConfirmationResponse: Decodable {
        enum Status: String, Decodable {
            case confirmed
            case alreadyConfirmed = "already_confirmed"
        }

        let status: Status
    }

    enum ConfirmationError: LocalizedError {
        case accountChanged

        var errorDescription: String? {
            switch self {
            case .accountChanged: "Your Rep account changed. Open Rep from the browser again to confirm the current account."
            }
        }
    }

    static func requiresSignIn(_ error: Error) -> Bool {
        guard let error = error as? AuthError else { return false }
        return [.sessionNotFound, .sessionExpired, .refreshTokenNotFound, .refreshTokenAlreadyUsed].contains(error.errorCode)
    }
}

struct ChatGPTAccountConfirmation: View {
    private struct Account {
        let id: UUID
        let email: String?
    }

    private let loadAccount: @MainActor () async throws -> Account
    private let submitConfirmation: @MainActor (UUID) async throws -> Void
    private let onSignInRequired: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var account: Account?
    @State private var message: String?
    @State private var isSubmitting = false
    @State private var isConfirmed = false
    @State private var canConfirm = true

    init(route: ChatGPTConnectionRoute, onSignInRequired: @escaping @MainActor () -> Void) {
        self.init(
            loadAccount: {
                let user = try await supabaseDBClient.auth.session.user
                return Account(id: user.id, email: user.email)
            },
            submitConfirmation: route.confirm(accountID:),
            onSignInRequired: onSignInRequired
        )
    }

    private init(
        loadAccount: @escaping @MainActor () async throws -> Account,
        submitConfirmation: @escaping @MainActor (UUID) async throws -> Void,
        onSignInRequired: @escaping @MainActor () -> Void
    ) {
        self.loadAccount = loadAccount
        self.submitConfirmation = submitConfirmation
        self.onSignInRequired = onSignInRequired
    }

    var body: some View {
        NavigationStack {
            Form {
                if isConfirmed {
                    Section {
                        Label("Account confirmed", systemImage: "checkmark.circle")
                        Text("Return to your browser to finish connecting ChatGPT with the Apple account you use in Rep.")
                            .foregroundStyle(.secondary)
                    }
                } else if let account {
                    Section("Rep account") {
                        Text(account.email ?? "Signed-in Rep account")
                        Text("Connect ChatGPT to this Rep account?")
                            .foregroundStyle(.secondary)
                    }
                    Section {
                        Button {
                            isSubmitting = true
                        } label: {
                            Group {
                                if isSubmitting {
                                    ProgressView("Confirming…")
                                } else {
                                    HStack(spacing: 8) {
                                        Text("Confirm account")
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.semibold))
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.blue)
                        .controlSize(.large)
                        .disabled(isSubmitting || !canConfirm)
                        .listRowBackground(Color.clear)
                    }
                } else if message == nil {
                    ProgressView("Loading Rep account…")
                }

                if let message {
                    Section {
                        Text(message)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Connect ChatGPT")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isConfirmed ? "Done" : "Cancel") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Text("Connect ChatGPT")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Image("openaiLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 25, height: 25)
                            .accessibilityHidden(true)
                    }
                }
            }
            .task {
                do {
                    account = try await loadAccount()
                } catch is CancellationError {
                    return
                } catch where ChatGPTConnectionRoute.requiresSignIn(error) {
                    onSignInRequired()
                } catch {
                    message = "Rep couldn’t load your account. Close this screen and try the link again."
                }
            }
            .task(id: isSubmitting) {
                guard isSubmitting, let account else { return }
                await confirm(accountID: account.id)
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    private func confirm(accountID: UUID) async {
        defer { isSubmitting = false }
        message = nil
        do {
            try await submitConfirmation(accountID)
            try Task.checkCancellation()
            isConfirmed = true
        } catch is CancellationError {
            return
        } catch let error as ChatGPTConnectionRoute.ConfirmationError {
            message = error.errorDescription
            canConfirm = false
        } catch FunctionsError.httpError(code: 401, data: _) {
            onSignInRequired()
        } catch where ChatGPTConnectionRoute.requiresSignIn(error) {
            onSignInRequired()
        } catch FunctionsError.httpError(code: 403, data: _), FunctionsError.httpError(code: 404, data: _) {
            message = "This connection request is no longer available. Start again from ChatGPT."
            canConfirm = false
        } catch FunctionsError.httpError(code: 409, data: _) {
            message = "This request was confirmed by a different Rep account. Start again from ChatGPT."
            canConfirm = false
        } catch {
            message = "Rep couldn’t confirm the connection. Try again."
        }
    }
}

#if DEBUG
extension ChatGPTAccountConfirmation {
    fileprivate static var preview: Self {
        Self(
            loadAccount: { Account(id: UUID(), email: "reader@example.com") },
            submitConfirmation: { _ in },
            onSignInRequired: {}
        )
    }
}

#Preview("ChatGPT account confirmation") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            ChatGPTAccountConfirmation.preview
        }
}
#endif
