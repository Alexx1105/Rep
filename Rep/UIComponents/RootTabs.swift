import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import KimchiKit
import ActivityKit


struct RootTabs: View {
    @State private var showImportToast: Bool = false
    @State private var showPluginToast: Bool = false
    @State private var pluginToastTrigger: UUID?
    
    @ObservedObject private var pluginCoordinator = PluginCoordinator.shared
    
    @State private var showGeneratedChat: Bool = false
    @State private var showAudioTranscriptionView: Bool = false
    @State private var selectedTab: Int = 0
    @State private var previousTab: Int = 0
    
    @StateObject private var importManager = NotionDataManager.shared
    @StateObject private var chatGenerationManager = AIRequestManager.shared
    @StateObject private var obsidianImportManager = ObsidianDataManager.shared
    @StateObject private var ankiImportManager = AnkiDataManager.shared
    @StateObject private var googleImportManager = GoogleDocsDataManager.shared
    
    @Binding var isUserAuthed: Bool
    
    
    var body: some View {
        NavigationStack {
            ZStack {
                TabView(selection: $selectedTab) {
                    Tab("Menu", systemImage: "list.bullet", value: 0) {
                        MainMenu(isUserAuthed: $isUserAuthed, pageID: "pageID")
                    }
                    Tab("Settings", systemImage: "gear", value: 1) {
                        SettingsView()
                    }
                    Tab("Import", systemImage: "plus.app", value: 2) {
                        NotionImportPageView()
                    }
                    
                    if #available(iOS 27.0, *) {
                        Tab("", systemImage: "waveform.circle.fill", value: 3, role: .prominent) {
                            Color.clear
                        }
                    }
                }
                .tabBarMinimizeBehavior(.never)
                .onChange(of: selectedTab) { _, newValue in
                    if newValue == 3 {
                        selectedTab = previousTab
                        showAudioTranscriptionView = true
                    } else {
                        previousTab = newValue
                    }
                }
                .sheet(isPresented: $showAudioTranscriptionView) {
                    VoiceTranscriptionView(idempotentKey: UUID())
                }
                .overlay(alignment: .top) {
                    if showImportToast {                                ///for notion imports
                        withAnimation(.easeInOut(duration: 0.2)) {
                            ToastNotification()
                                .transition(.move(edge: .top).combined(with: .blurReplace))
                                .allowsHitTesting(false)
                                .fixedSize(horizontal: false, vertical: false)
                                .ignoresSafeArea(edges: .top).padding(.top, 1)
                        }
                    }
                    
                    if showGeneratedChat {                              /// for AI generated notes
                        withAnimation(.easeInOut(duration: 0.2)) {
                            ChatDialogToast()
                                .transition(.move(edge: .top).combined(with: .blurReplace))
                                .allowsHitTesting(false)
                                .fixedSize(horizontal: false, vertical: false)
                                .ignoresSafeArea(edges: .top).padding(.top, 1)
                        }
                    }
                }
            }
            .navigationDestination(for: NavPathItem.self) { route in
                if route == .pluginStore {
                    PluginStoreView()
                }
            }
        }
        .overlay(alignment: .top) {
            if showPluginToast {
                PluginAddedToast()
                    .transition(.move(edge: .top).combined(with: .blurReplace))
                    .allowsHitTesting(false)
                    .fixedSize(horizontal: false, vertical: false)
                    .ignoresSafeArea(edges: .top).padding(.top, 1)
            }
        }
        .onChange(of: pluginCoordinator.addedPluginId) { oldValue, newValue in
            guard !newValue.subtracting(oldValue).isEmpty else { return }
            pluginToastTrigger = UUID()
        }
        .task(id: pluginToastTrigger) {
            guard pluginToastTrigger != nil else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                showPluginToast = true
            }
            do {
                try await Task.sleep(for: .seconds(3.5))
            } catch {
                return
            }
            withAnimation(.easeInOut(duration: 0.2)) {
                showPluginToast = false
            }
        }
        .task(id: importManager.isPageImportedNotification) {
            Task { @MainActor in
                guard self.importManager.isPageImportedNotification else { return }
                await Toast.shared.callToastOnPageLoad($showImportToast)
            }
        }
        
        .task(id: chatGenerationManager.isNotesGenerated) {
            Task { @MainActor in
                guard self.chatGenerationManager.isNotesGenerated else { return }
                await Toast.shared.callToastOnPageLoad($showGeneratedChat)
            }
        }
        
        .task(id: obsidianImportManager.isPageImportedNotification) {
            Task { @MainActor in
                guard self.obsidianImportManager.isPageImportedNotification else { return }
                await Toast.shared.callToastOnPageLoad($showImportToast)
            }
        }
        
        .task(id: ankiImportManager.isPageImportedNotification) {
            Task { @MainActor in
                guard self.ankiImportManager.isPageImportedNotification else { return }
                await Toast.shared.callToastOnPageLoad($showImportToast)
            }
        }
        
        .task(id: googleImportManager.isPageImportedNotification) {
            Task { @MainActor in
                guard self.googleImportManager.isPageImportedNotification else { return }
                await Toast.shared.callToastOnPageLoad($showImportToast)
            }
        }
    }
}



#Preview {
    RootTabs(isUserAuthed: .constant(true))
}
