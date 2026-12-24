import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import KimchiKit
import ActivityKit


struct MainMenuTab: View {
    @Environment(\.colorScheme) var colorScheme
    private var elementOpacityDark: Double { colorScheme == .dark ? 0.1 : 0.5 }
    private var textOpacity: Double { colorScheme == .dark ? 0.8 : 0.8 }
    
    let userPageTitle: UserPageTitle?
    let openaiChatTitle: OpenAIChat?
    let repDesktopAudioTitle: RepDesktopTranscription?
    let repMobileAudioTitle: RepMobileTranscription?
    var obsidianPageTitle: ObsidianPageTitle? = nil
    var ankiPageTitle: AnkiPageTitle? = nil
    var googlePageTitle: GooglePageTitle? = nil
    var mcpNotes: McpNotes? = nil
    let dataSource: CombinedDataSource
    
    
    var body: some View {
        VStack(alignment: .center) {
            HStack(spacing: 20) {
                
                Menu {
                    Text("DynamicRep Settings")
                        .fontWeight(.medium)
                        .foregroundStyle(Color.white)
                        .opacity(0.5)
                    
                    NavigationLink(destination: DynamicRepControlsView(pageID: userPageTitle?.pageID ?? obsidianPageTitle?.pageID ?? ankiPageTitle?.pageID ?? googlePageTitle?.pageID ?? openaiChatTitle?.openaiId ?? repDesktopAudioTitle?.userId ?? repMobileAudioTitle?.userId ?? mcpNotes?.pageID ?? "", dataSource: dataSource)) {
                        Label("Live activities", systemImage: "clock.badge")
                    }
                    
                    } label: {
                        Image(systemName: "clock.arrow.2.circlepath")
                            .foregroundStyle(Color.mmDark)
                            .opacity(0.8)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                
                
                HStack(spacing: 10) {
                    if let emoji: String = userPageTitle?.emoji {
                        Text(emoji)
                    }
                    
                    if openaiChatTitle?.content != nil {
                        if openaiChatTitle?.isAppleFoundationModel == true {
                            Image(systemName: "apple.intelligence")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Color.mmDark)
                                .opacity(textOpacity)
                                .accessibilityLabel("Apple Intelligence")
                        } else {
                            Image("openaiLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 25, height: 25)
                                .opacity(textOpacity)
                        }
                        
                        Text(openaiChatTitle?.content ?? "OpenAI Chat")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    
                    if let mcpNotes {
                        Image("mcpLogo")
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(Color.mmDark)
                            .frame(width: 25, height: 25)
                            .opacity(textOpacity)

                        Text(mcpNotes.title ?? mcpNotes.content)
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }

                    if userPageTitle?.text != nil {
                        Image("notionLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .opacity(textOpacity)
                        
                        Text(userPageTitle?.text ?? "")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    
                    if obsidianPageTitle?.text != nil {
                        Image("obsidian")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .opacity(textOpacity)
                        
                        Text(obsidianPageTitle?.text ?? "")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    
                    if ankiPageTitle?.text != nil {
                        Image("anki")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .opacity(textOpacity)
                        
                        Text(ankiPageTitle?.text ?? "")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    
                    if googlePageTitle?.text != nil {
                        Image("googleDocs")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 18, height: 18)
                            .opacity(textOpacity)
                        
                        Text(googlePageTitle?.text ?? "")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    
                    if repDesktopAudioTitle?.fullNotes != nil {
                        Image(systemName: "waveform.mid").font(.system(size: 25))
                            .foregroundStyle(Color.mmDark)
                        
                        Text(repDesktopAudioTitle?.fullNotes ?? "")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                    
                    if repMobileAudioTitle?.fullNotes != nil {
                        Image(systemName: "waveform.mid").font(.system(size: 25))
                            .foregroundStyle(Color.mmDark)
                        
                        Text(repMobileAudioTitle?.fullNotes ?? "")
                            .fontWeight(.medium)
                            .foregroundStyle(Color.mmDark)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                    }
                }
                
                Spacer()
                
                if let duration = repMobileAudioTitle?.duration {
                    Text(Duration.seconds(duration), format: .time(pattern: .minuteSecond))
                        .font(.system(size: 14, weight: .regular, design: .monospaced))
                        .foregroundStyle(Color.mmDark).opacity(0.5)
                        .fixedSize()
                }
                
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.mmDark)
                    .opacity(0.8)
                    .padding(.trailing)
                
            }
            .padding(.leading)
            
            Divider()
                .foregroundStyle(Color.mmDark)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 57)
    }
}

#Preview {
    MainMenuTab(
        userPageTitle: UserPageTitle(pageID: "page ID", text: "title", emoji: "😄"),
        openaiChatTitle: OpenAIChat(content: "", openaiId: ""),
        repDesktopAudioTitle: nil,
        repMobileAudioTitle: nil,
        dataSource: .notionContent(UserPageTitle(pageID: "", text: ""))
    )
}
