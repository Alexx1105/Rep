//
//  DynamicRepLiveActivity.swift
//  DynamicRep/Users/alexhaidar/Documents/Developer/MuscleMemory/DynamicRepExtension.entitlements
//
//  Created by alex haidar on 3/26/25.
//

import ActivityKit
import WidgetKit
import SwiftUI
import KimchiKit
import UIKit


struct AppLogo: View {
    var body: some View {
        
        Image("appicon")
            .resizable()
            .scaledToFit()
        
    }
}

struct DynamicRepLiveActivity: Widget {
    var rendersMarkdown = true
    var previewImage: UIImage? = nil
    private let expandedHeaderInset: CGFloat = 22
    
    enum CodingKeys: String, CodingKey {
        case plainText = "plain_text"
        case userContentPage
    }
    
    
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DynamicRepAttributes.self) { context in
            ViewThatFits(in: .vertical) {
                
                if rendersMarkdown {
                    card(title: context.state.plainText, settingsURL: context.attributes.notesSettingsURL,
                         lines: context.state.userContentPage, compact: true, showsFencedCode: true,
                         pageID: context.attributes.notesPageID, previewImage: previewImage)
                    .fixedSize(horizontal: false, vertical: false)
                    
                } else {
                    card(title: context.state.plainText, settingsURL: context.attributes.notesSettingsURL,
                         lines: context.state.userContentPage, compact: false)
                    .fixedSize(horizontal: true, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: lockScreenCardMaxHeight, alignment: .topLeading)
            .activityBackgroundTint(Color.black)
            .activitySystemActionForegroundColor(Color.black)
            
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(alignment: .top) {
                        Text(context.state.plainText)
                            .minimumScaleFactor(0.9)
                            .lineLimit(1)
                            .fontWeight(.medium)
                            .font(.system(size: 14)).fontDesign(.rounded)
                            .foregroundStyle(Color.intervalBlue)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 5)
                            .background(Capsule().foregroundStyle(Color.intervalBlue).opacity(0.2))
                        
                    }.frame(alignment: .leading)
                        .padding(.leading, expandedHeaderInset)
                }
                
                DynamicIslandExpandedRegion(.center) {}    ///Empty for now
                
                DynamicIslandExpandedRegion(.trailing) {
                    if let url = context.attributes.notesSettingsURL {
                        Link(destination: url) {
                            Image(systemName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90")
                                .foregroundStyle(Color.mmBackground)
                                .frame(width: 52, height: 30)
                                .background {
                                    Capsule().foregroundStyle(Color.kimchilabs.opacity(0.8))
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open this page’s note settings")
                        .padding(.top, 2)
                        .padding(.trailing, expandedHeaderInset)
                    }
                }
                
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedIslandNoteView(
                        lines: context.state.userContentPage,
                        rendersMarkdown: rendersMarkdown,
                        pageID: context.attributes.notesPageID,
                        previewImage: previewImage
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .background {
                        NoteBodyGradient()
                            .ignoresSafeArea(.container, edges: [.bottom, .leading, .trailing])
                    }
                }
            } compactLeading: {
                AppLogo()
            } compactTrailing: {
                HStack {
                    ZStack {
                        Capsule()
                            .foregroundStyle(Color.white)
                            .opacity(0.8)
                        
                        Text(context.state.plainText)
                            .fontWeight(.medium)
                            .foregroundStyle(Color.black)
                            .minimumScaleFactor(0.9)
                            .padding(.horizontal, 5)
                            .lineLimit(1)
                    }
                }
                
            } minimal: {}
                .keylineTint(Color.white)
                .contentMargins([.leading, .trailing, .bottom], 0, for: .expanded)
        }
    }
}


extension DynamicRepAttributes {
    fileprivate static var preview: DynamicRepAttributes {
        DynamicRepAttributes(activityID: "preview-page-0-0-1")
        
    }
}

extension DynamicRepAttributes.ContentState {
    fileprivate static var markdownDividerExample: Self {
        Self(
            plainText: "Divider test",
            userContentPage: [
                "**Recall:** Close your notes.",
                "Write down one key idea.",
                "",
                "---",
                "",
                "**Check:** Compare it with your notes.",
                "*Fix* anything you missed.",
                "",
                "---",
                "",
                "**Repeat:** Try again tomorrow."
            ]
        )
    }
    
    fileprivate static var denseMarkdownExample: Self {
        Self(
            plainText: "Dense divider test",
            userContentPage: [
                "**Recall:** Close your notes and explain the main idea in your own words.",
                "Write down one example from the lecture and why it matters.",
                "",
                "---",
                "",
                "**Check:** Compare your answer with the notes and mark one detail you missed.",
                "*Fix it:* Rewrite that detail as a question you can answer tomorrow.",
                "",
                "---",
                "",
                "**Repeat:** Practice again in `1 day`, then revisit the hardest question."
            ]
        )
    }
    
    fileprivate static var markdownWrappingExample: Self {
        Self(
            plainText: "Wrapping test",
            userContentPage: [
                "**Active recall:** Close your notes and explain the main idea in your own words. Then check what you missed and turn that detail into a question for tomorrow."
            ]
        )
    }

    fileprivate static var markdownExample: Self {
        Self(
            plainText: "Markdown review",
            userContentPage: [
                "**Active recall:** Test yourself before rereading.",
                "*Try it:* Explain the idea in one sentence.",
                "Use `1 day` as your first review interval."
            ]
        )
    }
    
    fileprivate static var titleName: DynamicRepAttributes.ContentState {
        DynamicRepAttributes.ContentState(
            plainText: "Biology review",
            userContentPage: [
                "Plants use sunlight to turn water and carbon dioxide into sugars. Those sugars store energy the plant can use to grow, and oxygen is released along the way."
            ]
        )
    }
    
    fileprivate static var contentBody: DynamicRepAttributes.ContentState {
        DynamicRepAttributes.ContentState(
            plainText: "Biology review",
            userContentPage: [
                "Chlorophyll absorbs mostly red and blue wavelengths.",
                "Light-dependent reactions produce ATP and NADPH.",
                "The Calvin cycle uses them to build glucose",
                "Light-dependent reactions produce ATP and NADPH.",
                "Light-dependent reactions produce ATP and NADPH.",
            ]
        )
    }
}



#Preview("Lock Screen", as: .content, using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity()
} contentStates: {
    DynamicRepAttributes.ContentState.titleName
    DynamicRepAttributes.ContentState.contentBody
}

#Preview("Dynamic Island", as: .dynamicIsland(.expanded), using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity()
} contentStates: {
    DynamicRepAttributes.ContentState.titleName
    DynamicRepAttributes.ContentState.contentBody
}

#Preview("Dynamic Island Compact", as: .dynamicIsland(.compact), using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity()
} contentStates: {
    DynamicRepAttributes.ContentState(plainText: "Biology", userContentPage: [])
    DynamicRepAttributes.ContentState.titleName
    DynamicRepAttributes.ContentState(plainText: "Cellular respiration and energy", userContentPage: [])
}

#Preview("Markdown · Lock Screen", as: .content, using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity(rendersMarkdown: true)
} contentStates: {
    DynamicRepAttributes.ContentState.markdownWrappingExample
    DynamicRepAttributes.ContentState.markdownExample
    DynamicRepAttributes.ContentState.markdownDividerExample
    DynamicRepAttributes.ContentState.denseMarkdownExample
    DynamicRepAttributes.ContentState(
        plainText: "Swift review",
        userContentPage: [
            "Double each value with `map`.",
            "```swift",
            "let values = [1, 2, 3]",
            "let doubled = values.map { $0 * 2 }",
            "```"
        ]
    )
}

#Preview("Markdown · Dynamic Island", as: .dynamicIsland(.expanded), using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity(rendersMarkdown: true)
} contentStates: {
    DynamicRepAttributes.ContentState.markdownExample
    DynamicRepAttributes.ContentState.markdownDividerExample
    DynamicRepAttributes.ContentState.denseMarkdownExample
}

extension DynamicRepAttributes.ContentState {
    fileprivate static var imageExample: Self {
        Self(plainText: "Anki image review", userContentPage: [
            "**Identify this logo.**",
            "![Rep logo](preview.png)",
            "**Answer:** Rep."
        ])
    }
}

private func ankiPreviewImage() -> UIImage? {
    guard let logo = UIImage(named: "repMini") else { return nil }
    let size = CGSize(width: AnkiLiveActivityMedia.thumbnailHeight, height: AnkiLiveActivityMedia.thumbnailHeight)
    return UIGraphicsImageRenderer(size: size).image { _ in
        logo.draw(in: CGRect(origin: .zero, size: size))
    }
}

#Preview("Anki Image · Lock Screen", as: .content, using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity(previewImage: ankiPreviewImage())
} contentStates: {
    DynamicRepAttributes.ContentState.imageExample
}

#Preview("Anki Image · Dynamic Island", as: .dynamicIsland(.expanded), using: DynamicRepAttributes.preview) {
    DynamicRepLiveActivity(previewImage: ankiPreviewImage())
} contentStates: {
    DynamicRepAttributes.ContentState.imageExample
}
