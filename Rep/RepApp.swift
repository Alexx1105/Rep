//
//  MuscleMemoryApp.swift
//  MuscleMemory
//
//  Created by alex haidar on 4/13/24.
//

import SwiftUI
import AuthenticationServices
import SwiftData
import BackgroundTasks


struct ContainerView: View {
    @StateObject var navigationPath = NavPath.shared
    @AppStorage("user.signedIn") private var isUserAuthed: Bool = false
    
    
    var body: some View {
        Group {
            if !isUserAuthed {
                
                AuthView()
                    .onReceive(NotificationCenter.default.publisher(for: Notification.Name("AuthDidSucceed"))) { _ in
                        Task { @MainActor in
                            print("ContainerView: received AuthDidSucceed")
                            isUserAuthed = true
                            print("Auth succeeded; switching to main app and showing MainMenu")
                            navigationPath.path = NavigationPath()
                            navigationPath.path.append(NavPathItem.home)
                        }
                    }
                
            } else {
                NavigationStack(path: $navigationPath.path) {
                    MainMenu(isUserAuthed: $isUserAuthed, pageID: "")
                        .task {
                            if navigationPath.path.isEmpty {
                                navigationPath.path.append(NavPathItem.home)
                            }
                        }
                        .navigationDestination(for: NavPathItem.self) { navigationPathItem in
                            switch navigationPathItem {
                            case .home:
                                MainMenu(isUserAuthed: $isUserAuthed, pageID: "")
                            case .settings:
                                SettingsView()
                            case .importPage:
                                NotionImportPageView()
                            case .logOut:
                                SignOutView()
                            case .importpageUser:
                                ImportedNotes(pageID: "", titleSource:
                                        .openaiChatContent(OpenAIChat(content: "Preview chat content",
                                                                      openaiId: "preview-id")))
                            case .tos:
                                TOSPage()
                            case .pluginStore:
                                PluginStoreView()
                            }
                        }
                }
                .id(isUserAuthed)
            }
        }
        .onChange(of: isUserAuthed) { oldValue, newValue in
            if newValue == true {
                Task { @MainActor in
                    print("ContainerView: isUserAuthed changed to true; seeding path -> .home")
                    navigationPath.path = NavigationPath()
                    navigationPath.path.append(NavPathItem.home)
                }
            }
        }
    }
}


@main
struct RepApp: App {
    @UIApplicationDelegateAdaptor(UserNotificationsPermissions.self) private var notifications

    init() {
        BackgroundRefresh.bgTaskRegister()
        
        if SyncController.shared.isAutoSync {
            BackgroundRefresh.bgTaskRequest()
        }
    }
    
    @MainActor
    enum AppCentralContainer {
        static let shared: ModelContainer = try! ModelContainer(for: UserEmail.self, UserPageTitle.self, UserPageContent.self,
                                                                     AuthToken.self, SyncUserContentPage.self, NotionPageMetaData.self,
                                                                     DeletedPage.self, OpenAIChat.self, OpenAIMeta.self, RepDesktopTranscription.self,
                                                                     RepMobileTranscription.self, ObsidianPageTitle.self, ObsidianPageContent.self,
                                                                     GooglePageTitle.self, GooglePageContent.self, McpNotes.self, AnkiPageTitle.self,
                                                                     AnkiPageContent.self)
    }
    
    @AppStorage("appearence.toggle") private var toggleEnabled = false
    @AppStorage("user.signedIn") private var isUserAuthed: Bool = false
    @AppStorage("mcp.pollingEnabled") private var isMcpPollingEnabled = true
    
    @StateObject private var paymentStore = PaymentStore.shared
    @StateObject var desktopNotesPoller = RepDesktopPoller.shared
    
    @State private var isPresented: Bool = false
    @State private var isCheckingSession = true
    @State private var isMcpPaymentRequired = false
    @State private var chatGPTConnection: ChatGPTConnectionRoute?
    @State private var chatGPTConnectionAwaitingSignIn: ChatGPTConnectionRoute?
    @State private var notesSettingsRoute: NotesSettingsRoute?
    @State private var pushTokenManager = PushTokenManager()

    private var shouldPollMcpInbox: Bool {
        isUserAuthed && !isCheckingSession && isMcpPollingEnabled
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isCheckingSession {
                    ProgressView()
                } else {
                    RootTabs(isUserAuthed: $isUserAuthed)
                        .disabled(!isUserAuthed)
                    if !isUserAuthed {
                        AuthView(signInMessage: chatGPTConnectionAwaitingSignIn == nil ? nil : "Sign in with Apple to continue connecting ChatGPT.")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(.systemBackground).ignoresSafeArea())
                            .transition(.opacity)
                            .zIndex(1)
                            .contentShape(Rectangle())
                            .allowsHitTesting(true)
                    }
                    PolledDesktopNotesPopover(isPresented: $desktopNotesPoller.didPollerReturnDesktopNotes)
                }
                UpgradePlanAlertSheet(isPresented: $isMcpPaymentRequired, onDismiss: {})
            }
            .onAppear {
                McpInboxPoller.shared.onPaymentRequired = { isMcpPaymentRequired = true }
            }
            .task(id: isUserAuthed) {
                guard isUserAuthed else {
                    pushTokenManager.task?.cancel()
                    pushTokenManager.task = nil
                    return
                }
                
                do {
                    let session = try await supabaseDBClient.auth.session
                    let tokenStorageKey: String = "push.lastSyncedToken.\(session.user.id.uuidString)"
                    
                    while !Task.isCancelled {
                        if let previousPushToken: String = UserDefaults.standard.string(forKey: tokenStorageKey) {
                            try Task.checkCancellation()
                            try await pushTokenManager.updatePushTokenListener(previousToken: previousPushToken)
                        }
                        try await Task.sleep(for: .seconds(3))
                    }
                    
                } catch {
                    print("failed to update user push token", ErrorDesc.callsiteError, error)
                }
            }
            .task(id: isUserAuthed) {
                guard isUserAuthed else { return }
                await PaymentStore.shared.prepareForAuthenticatedUser()
            }
            
            .task(id: isUserAuthed) {
                guard isUserAuthed else { return }
                do {
                    let mcpClient = McpClientManager()
                    mcpClient.onPaymentRequired = { isMcpPaymentRequired = true }
                    try await mcpClient.supabaseRealtimeListener(context: AppCentralContainer.shared.mainContext)
                   
                } catch {
                    print("MCP realtime listener failed:", ErrorDesc.callsiteError, error)
                }
            }
            .task {
                if isUserAuthed {
                    do {
                        _ = try await supabaseDBClient.auth.session
                    } catch {
                        print("Stored sign-in has no Supabase session:", error)
                        isUserAuthed = false
                    }
                }
                isCheckingSession = false
            }
            .task(id: shouldPollMcpInbox) {
                guard shouldPollMcpInbox else { return }
                await McpInboxPoller.shared.pollInbox(context: AppCentralContainer.shared.mainContext)
            }
            .task(id: isUserAuthed && !isCheckingSession) {
                guard isUserAuthed, !isCheckingSession else { return }
                let descriptor = FetchDescriptor<AnkiPageTitle>()
                let pageIDs = (try? AppCentralContainer.shared.mainContext.fetch(descriptor))?.map(\.pageID) ?? []
                for pageID in pageIDs where !Task.isCancelled {
                    await AnkiLiveActivityThumbnailStore.shared.cache(pageID: pageID)
                }
            }
            .task(id: isUserAuthed && !isCheckingSession ? notifications.deviceToken : nil) {
                guard isUserAuthed, !isCheckingSession, let token = notifications.deviceToken else { return }
                do {
                    try await notifications.registerMcpPushDevice(token: token)
                } catch is CancellationError {
                    return
                } catch {
                    print("failed to register MCP push device:", error)
                }
            }
            .task(id: isUserAuthed && !isCheckingSession ? notifications.pendingMcpNoteID : nil) {
                guard isUserAuthed, !isCheckingSession, let noteID = notifications.pendingMcpNoteID else { return }
                do {
                    let context = AppCentralContainer.shared.mainContext
                    let pageID = try await McpInboxPoller.shared.getQueuedMcpNotes(context: context, noteID: noteID)
                    try Task.checkCancellation()
                    if let pageID {
                        notesSettingsRoute = NotesSettingsRoute(mcpPageID: pageID)
                    }
                } catch is CancellationError {
                    return
                } catch {
                    print("failed to import MCP note from notification:", error)
                }
                if notifications.pendingMcpNoteID == noteID {
                    notifications.pendingMcpNoteID = nil
                }
            }
            .onChange(of: isUserAuthed) { _, signedIn in
                if signedIn, let pendingConnection = chatGPTConnectionAwaitingSignIn {
                    chatGPTConnectionAwaitingSignIn = nil
                    chatGPTConnection = pendingConnection
                } else if !signedIn {
                    isMcpPaymentRequired = false
                    notesSettingsRoute = nil
                    notifications.pendingMcpNoteID = nil
                }
            }
            .onOpenURL { url in
                print("Opened URL \(url.scheme ?? "")://\(url.host ?? "")\(url.path)")
                if let route = ChatGPTConnectionRoute(url: url) {
                    chatGPTConnectionAwaitingSignIn = nil
                    chatGPTConnection = route
                    return
                }
                if let route = NotesSettingsRoute(url: url) {
                    notesSettingsRoute = route
                    return
                }
                do {
                    if let handoffCode: String = try OauthProviderManager.notionHandoffCode(from: url) {
                        Task { @MainActor in
                            do {
                                try await PluginCoordinator.shared.connectPluginProvider(providerId: .notion, context: RepApp.AppCentralContainer.shared.mainContext, code: handoffCode, fileUrls: nil)
                            } catch {
                                print("failed to complete Notion connection:", ErrorDesc.oauthError, error)
                            }
                        }
                        return
                    }
                } catch {
                    print("invalid Notion callback:", ErrorDesc.oauthError)
                    return
                }
                do {
                    if let handoffCode: String = try OauthProviderManager.googleDocsHandoffCode(from: url) {
                        Task { @MainActor in
                            do {
                                try await PluginCoordinator.shared.connectPluginProvider(providerId: .googleDocs, context: RepApp.AppCentralContainer.shared.mainContext, code: handoffCode, fileUrls: nil)
                            } catch {
                                print("failed to complete Google connection:", ErrorDesc.oauthError, error)
                            }
                        }
                        return
                    }
                } catch {
                    print("invalid Google callback:", ErrorDesc.oauthError)
                    return
                }
            }
            .sheet(item: Binding(
                get: { isUserAuthed && !isCheckingSession ? chatGPTConnection : nil },
                set: { chatGPTConnection = $0 }
            )) { route in
                ChatGPTAccountConfirmation(route: route) {
                    chatGPTConnectionAwaitingSignIn = route
                    chatGPTConnection = nil
                    isUserAuthed = false
                }
                .id(route.id)
            }
            .sheet(item: Binding(
                get: { isUserAuthed && !isCheckingSession ? notesSettingsRoute : nil },
                set: { notesSettingsRoute = $0 }
            )) { route in
                NavigationStack {
                    if route.opensMcpNote {
                        McpNotificationDestination(pageID: route.id)
                    } else {
                        NotesSettingsDestination(pageID: route.id)
                    }
                }
            }
            .preferredColorScheme(toggleEnabled ? .dark : .light)
        }
        .modelContainer(RepApp.AppCentralContainer.shared)
        .environmentObject(paymentStore)
    }
}

private struct NotesSettingsRoute: Identifiable {
    let id: String
    let opensMcpNote: Bool

    init(mcpPageID: String) {
        id = mcpPageID
        opensMcpNote = true
    }
    
    init?(url: URL) {
        guard url.scheme?.lowercased() == "musclememory.kimchilabs.com",
              url.host == "dynamic-notes", url.path == "/settings",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let pageIDs = components.queryItems?.filter { $0.name == "pageID" } ?? []
        guard pageIDs.count == 1, let pageID = pageIDs.first?.value, !pageID.isEmpty else { return nil }
        id = pageID
        opensMcpNote = false
    }
}

private struct McpNotificationDestination: View {
    let pageID: String
    @Query private var notes: [McpNotes]

    init(pageID: String) {
        self.pageID = pageID
        _notes = SwiftData.Query(filter: #Predicate<McpNotes> { $0.pageID == pageID })
    }

    var body: some View {
        if let note = notes.first {
            ImportedNotes(pageID: pageID, titleSource: .mcpNotes(note))
        } else {
            ContentUnavailableView("Notes unavailable", systemImage: "note.text")
        }
    }
}

private struct NotesSettingsDestination: View {
    let pageID: String
    @Query private var notionPages: [UserPageTitle]
    @Query private var chats: [OpenAIChat]
    @Query private var desktopNotes: [RepDesktopTranscription]
    @Query private var mobileNotes: [RepMobileTranscription]
    @Query private var obisidanPages: [ObsidianPageTitle]
    @Query private var ankiPages: [AnkiPageTitle]
    @Query private var googlePages: [GooglePageTitle]
    @Query private var mcpNotes: [McpNotes]
    @Environment(\.dismiss) private var dismiss
    
    private var matchingSources: [CombinedDataSource] {
        notionPages.filter { $0.pageID == pageID }.map { .notionContent($0) }
        + chats.filter { $0.openaiId == pageID }.map { .openaiChatContent($0) }
        + desktopNotes.filter { $0.userId == pageID }.map { .repDesktopTranscription($0) }
        + mobileNotes.filter { $0.userId == pageID }.map { .repMobileTranscription($0) }
        + obisidanPages.filter { $0.pageID == pageID }.map { .obsidianPageTitle($0) }
        + ankiPages.filter { $0.pageID == pageID }.map { .ankiPageTitle($0) }
        + googlePages.filter { $0.pageID == pageID }.map { .googlePageTitle($0) }
        + mcpNotes.filter { $0.pageID == pageID }.map { .mcpNotes($0) }
    }
    
    var body: some View {
        if matchingSources.count == 1, let source = matchingSources.first {
            DynamicRepControlsView(pageID: pageID, dataSource: source)
        } else {
            ContentUnavailableView("Notes unavailable", systemImage: "note.text",
                                   description: Text("This note page could not be found on this device."))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}



#Preview {
    ContainerView()
}
