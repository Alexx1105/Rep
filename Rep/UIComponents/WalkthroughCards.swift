//
//  walkthroughCards.swift
//  Rep
//
//  Created by alex haidar on 12/6/26.
//
import SwiftUI

private let walkthroughCardTint = Color.gray.opacity(0.1)
private let walkthroughCardBorder = Color.mmDark.opacity(0.12)

struct WalkthroughAction: OptionSet {
    let rawValue: Int
    
    static let importNote = Self(rawValue: 1 << 0)
    static let generateChatNote = Self(rawValue: 1 << 1)
    static let generateTranscription = Self(rawValue: 1 << 2)
    static let receiveMcpNote = Self(rawValue: 1 << 4)
    static let all: Self = [
        .importNote, .generateChatNote, .generateTranscription, .receiveMcpNote
    ]
}

struct WalkthroughSuggestions: View {
    @State private var walkthroughExpanded: Bool
    private let pendingActions: WalkthroughAction
    private let onCollapse: () -> Void
    
    init(
        initiallyExpanded: Bool = true,
        pendingActions: WalkthroughAction = .all,
        onCollapse: @escaping () -> Void = {}
    ) {
        _walkthroughExpanded = State(initialValue: initiallyExpanded)
        self.pendingActions = pendingActions
        self.onCollapse = onCollapse
    }
    
    var body: some View {
        VStack(spacing: 12) {
            if walkthroughExpanded {
                if pendingActions.contains(.importNote) {
                    importWalkthroughCard()
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if pendingActions.contains(.receiveMcpNote) {
                    ConnectChatGPTWalkthroughCard()
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if pendingActions.contains(.generateChatNote) {
                    aiChatWalkthroughCard()
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if pendingActions.contains(.generateTranscription) {
                    audioTranscriptionWalkthroughCard()
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        walkthroughExpanded = false
                    }
                    onCollapse()
                } label: {
                    Label("Show less", systemImage: "chevron.up")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.mmDark.opacity(0.6))
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        walkthroughExpanded = true
                    }
                } label: {
                    HStack(spacing: 14) {
                        ImportAppIconCluster()
                            .accessibilityHidden(true)
                        
                        Text("Ways to add notes")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.mmDark)
                    .padding(20)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 25)
                        shape.fill(walkthroughCardTint)
                            .background(Color.mmBackground, in: shape)
                            .overlay {
                                shape.strokeBorder(walkthroughCardBorder, lineWidth: 1)
                            }
                    }
                    .background {
                        RoundedRectangle(cornerRadius: 25)
                            .fill(walkthroughCardTint)
                            .padding(.horizontal, 10)
                            .offset(y: 10)
                    }
                    .padding(.bottom, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Explore ways to add notes")
                .accessibilityHint("Shows the remaining guides")
                .transition(.opacity)
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

struct importWalkthroughCard: View {
    var body: some View {
        WalkthroughCard(
            title: "Import Notes from the apps\nyou already use",
            description: "Start reviewing, lectures, meetings, and notes passively throughout the day"
        ) {
            ImportAppIconCluster()
        } action: {
            NavigationLink(value: NavPathItem.pluginStore) {
                WalkthroughActionLabel(title: "Add your first plugin")
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ImportAppIconCluster: View {
    var body: some View {
        HStack(spacing: -5) {
            Image("notionLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 25, height: 25)
                .rotationEffect(.degrees(-12))
                .offset(y: 2)
            Image("obsidian")
                .resizable()
                .scaledToFit()
                .frame(width: 35, height: 35)
                .zIndex(1)
            Image("googleDocs")
                .resizable()
                .scaledToFit()
                .frame(width: 25, height: 25)
                .rotationEffect(.degrees(12))
                .offset(y: 2)
        }
    }
}

struct aiChatWalkthroughCard: View {
    @State private var showChatView = false
    
    var body: some View {
        WalkthroughCard(
            title: "Upload your docs into Rep AI",
            description: "Condensed docs or transcripts, remember more of what matters. Keep lessons and meeting takeaways fresh."
        ) {
            Image(systemName: "text.line.3.summary")
                .font(.system(size: 24))
        } action: {
            Button {
                showChatView = true
            } label: {
                WalkthroughActionLabel(title: "Turn Your docs into your first flashcard-style notes")
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $showChatView) {
            ChatView()
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

struct audioTranscriptionWalkthroughCard: View {
    @State private var showAudioTranscription = false
    
    var body: some View {
        WalkthroughCard(
            title: "Record once. Review all day",
            description: "Record a lecture or meeting. Highlights become Live Activity flashcards you can gradually review on your Lock Screen throughout the day."
        ) {
            Image(systemName: "waveform.mid")
                .font(.system(size: 24))
                .accessibilityHidden(true)
        } action: {
            Button {
                showAudioTranscription = true
            } label: {
                WalkthroughActionLabel(title: "Record your first transcript")
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $showAudioTranscription) {
            VoiceTranscriptionView(idempotentKey: UUID())
        }
    }
}


private struct ConnectChatGPTWalkthroughCard: View {
    private let pluginListingURL: URL = URL(string: "https://chatgpt.com/plugins/plugin_asdk_app_6b159d2aaa9c819183b3845e102f5ea6")!
    
    var body: some View {
        WalkthroughCard(
            title: "Connect Rep to ChatGPT",
            description: "Open the Rep plugin in ChatGPT and tap Connect. Then ask ChatGPT to turn your notes or conversations into flashcards and send them straight to Rep. You can adjust your review schedule right from the chat."
        ) {
            Image("openaiLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        } action: {
            Link(destination: pluginListingURL) {
                WalkthroughActionLabel(title: "Open Rep in ChatGPT")
            }
            .buttonStyle(.plain)
        }
    }
}

private struct WalkthroughCard<Icon: View, Action: View>: View {
    let title: String
    let description: String
    let icon: Icon
    let action: Action
    
    init(title: String, description: String, @ViewBuilder icon: () -> Icon, @ViewBuilder action: () -> Action) {
        self.title = title
        self.description = description
        self.icon = icon()
        self.action = action()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    icon
                }
                
                Text(description)
                    .font(.system(size: 16, weight: .medium))
                    .lineSpacing(1)
                    .opacity(0.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            action
        }
        .foregroundStyle(Color.mmDark)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 25)
            shape.fill(walkthroughCardTint)
                .overlay {
                    shape.strokeBorder(walkthroughCardBorder, lineWidth: 1)
                }
        }
    }
}


private struct WalkthroughActionLabel: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.mmDark)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 45)
            .background {
                Capsule(style: .continuous)
                    .strokeBorder(Color.gray, lineWidth: 1)
            }
            .contentShape(Capsule(style: .continuous))
    }
}

private struct WalkthroughSuggestionsPreview: View {
    let initiallyExpanded: Bool
    
    var body: some View {
        NavigationStack {
            ScrollView {
                WalkthroughSuggestions(initiallyExpanded: initiallyExpanded)
                    .padding()
            }
            .background(Color.mmBackground)
            .navigationDestination(for: NavPathItem.self) { route in
                if route == .pluginStore {
                    PluginStoreView()
                }
            }
        }
    }
}

#Preview("Walkthrough · Collapsed") {
    WalkthroughSuggestionsPreview(initiallyExpanded: false)
}

#Preview("Walkthrough · Expanded") {
    WalkthroughSuggestionsPreview(initiallyExpanded: true)
}
