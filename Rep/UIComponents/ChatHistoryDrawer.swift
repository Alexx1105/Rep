//
//  ChatHistoryDrawer.swift
//  Rep
//
//  Created by alex haidar on 11/20/26.
//
import SwiftUI
import Foundation
import SwiftData



struct ChatHistoryDrawer: View {
    var isPresented: Bool = true
    var onClose: () -> Void
    var onSelect: (String) -> Void
    var onNewChat: () -> Void = {}
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.3)))
    private var dragOffset: CGFloat = 0
    
    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let visibility = 1 + dragOffset / width
            
            ZStack {
                if isPresented {
                    Rectangle()
                        .fill(.regularMaterial)
                        .overlay(Color.mmBackground.opacity(0.35))
                        .ignoresSafeArea()
                        .opacity(visibility)
                        .transition(.opacity)
                    
                    HistoryContent(onClose: onClose, onSelect: onSelect, onNewChat: onNewChat)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .offset(x: reduceMotion ? 0 : dragOffset)
                        .opacity(reduceMotion ? visibility : 1)
                        .simultaneousGesture(dismissGesture(width: width))
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape, onClose)
                        .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                        .zIndex(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(isPresented)
        .accessibilityHidden(!isPresented)
    }
    
    private func dismissGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .updating($dragOffset) { drag, offset, transaction in
                let horizontal = drag.translation.width
                guard horizontal < 0, -horizontal > abs(drag.translation.height) else { return }
                transaction.animation = nil
                offset = max(horizontal, -width)
            }
            .onEnded { drag in
                let horizontal = drag.translation.width
                guard horizontal < 0, -horizontal > abs(drag.translation.height) else { return }
                
                if -horizontal > width * 0.3 || (horizontal < -40 && -drag.predictedEndTranslation.width > width * 0.45) {
                    onClose()
                }
            }
    }
    
    private struct HistoryContent: View {
        var onClose: () -> Void
        var onSelect: (String) -> Void
        var onNewChat: () -> Void
        
        @Query private var existingChats: [OpenAIChat]
        
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Chats")
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.mmDark)
                        .accessibilityAddTraits(.isHeader)
                    
                    Spacer()
                    
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .foregroundStyle(Color.mmDark)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Close chat history")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
                
                if existingChats.isEmpty {
                    Text("No chats yet")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(existingChats, id: \.openaiId) { chat in
                                Button {
                                    onSelect(chat.openaiId)
                                } label: {
                                    Text(chat.content)
                                        .font(.system(size: 17, weight: .medium, design: .rounded))
                                        .foregroundStyle(Color.mmDark)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 15)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 8)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                
                HStack {
                    Spacer()
                    
                    Button(action: onNewChat) {
                        Label("New chat", systemImage: "plus")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.mmBackground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Color.mmDark)
                    .buttonBorderShape(.capsule)
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
    }
}



#Preview {
    let container: ModelContainer = {
        do {
            let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
            let container = try ModelContainer(for: OpenAIChat.self, configurations: configuration)
            let titles = [
                "Weekly planning",
                "Ideas for the next release",
                "Meeting notes and action items",
                "SwiftUI navigation patterns",
                "Research summary",
                "Project roadmap",
                "A longer chat title that should truncate neatly in the sidebar",
                "Morning brainstorm",
                "Design feedback",
                "Notes from today's lecture",
                "Preparing for the presentation",
                "API integration questions",
                "Weekend reading list",
                "Product launch checklist",
                "Customer interview takeaways",
                "Organizing my notes",
                "Performance improvements",
                "New feature ideas",
                "Team retrospective",
                "Learning SwiftData",
                "Drafting a project proposal",
                "Travel planning",
                "Monthly goals",
                "Follow-up questions"
            ]
            
            for (index, title) in titles.enumerated() {
                container.mainContext.insert(OpenAIChat(
                    content: title,
                    openaiId: "preview-chat-\(index)"
                ))
            }
            try container.mainContext.save()
            return container
        } catch {
            fatalError("Failed to create chat history preview: \(error)")
        }
    }()
    
    return ChatHistoryDrawer(onClose: {}, onSelect: { _ in })
        .modelContainer(container)
}
