/* custom UI elements, markdown, bullets, headings,
 and list custom rendering styles for AI chat
 and trasncription notes defined here */
import SwiftUI
import Foundation
import KimchiKit
import UIKit



struct CustomNotesRenderingView: View {
    let text: String
    var rendersMarkdown = false
    var stripsLeadingBullets = false
    var usesLazyStack = false
    var showsMarkdownLinkIcons = false
    var loadMarkdownImage: ((URL) -> UIImage?)? = nil

    static func loadAnkiImage(_ source: URL, pageID: String) -> UIImage? {
        let filename = source.lastPathComponent
        guard source.scheme == nil, source.host == nil, source.path == filename,
              !filename.isEmpty, filename != ".", filename != ".." else { return nil }

        let fileURL = URL.applicationSupportDirectory
            .appending(component: "AnkiMedia", directoryHint: .isDirectory)
            .appending(component: pageID, directoryHint: .isDirectory)
            .appending(component: filename, directoryHint: .notDirectory)
        return UIImage(contentsOfFile: fileURL.path)
    }
    
    private var lines: [String] {
        text.components(separatedBy: .newlines).compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let content = stripsLeadingBullets ? trimmed.replacingOccurrences(of: #"^(?:•[ \t]*)+"#, with: "", options: .regularExpression) : rendersMarkdown ? trimmed : line
            return trimmed.isEmpty || content.isEmpty ? nil : content
        }
    }
    
    private func markdownHeading(_ line: String) -> (level: Int, title: String)? {
        let level = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(level), line.dropFirst(level).first?.isWhitespace == true else { return nil }
        let title = line.dropFirst(level).trimmingCharacters(in: .whitespaces)
        return (level, title)
    }
    
    private func markdownText(_ markdown: AttributedString) -> Text {
        guard showsMarkdownLinkIcons else { return Text(markdown) }
        
        var text = Text("")
        for (link, range) in markdown.runs[\.link] {
            let segment = Text(AttributedString(markdown[range]))
            if link != nil {
                let icon = Text(Image(systemName: "link.circle"))
                    .foregroundStyle(.tint)
                
                let gap = Text("\u{2060}").tracking(5)
                text = Text("\(text)\(segment)\(gap) \(icon)")
            } else {
                text = Text("\(text)\(segment)")
            }
        }
        return text
    }
    
    @ViewBuilder
    private func markdownRow(_ content: String) -> some View {
        let markdown = InlineMarkdown.parse(content)
        if let loadMarkdownImage, markdown.runs.contains(where: { $0.imageURL != nil }) {
            let segments = Array(markdown.runs[\.imageURL])
            VStack(alignment: .leading, spacing: 8) {
                ForEach(segments.indices, id: \.self) { index in
                    let (source, range) = segments[index]
                    let segment = AttributedString(markdown[range])
                    if let source {
                        ImportedNoteImage(
                            image: loadMarkdownImage(source),
                            altText: String(segment.characters).replacingOccurrences(of: "\u{FFFC}", with: "")
                        )
                    } else if !String(segment.characters).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        markdownText(segment)
                    }
                }
            }
        } else {
            markdownText(markdown)
        }
    }
    
    private func bullet(_ text: some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle()
                .frame(width: 8, height: 8)
                .foregroundStyle(Color.mmDark)
            text
        }
    }
    
    private var noteRows: some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { index, textLine in
            if rendersMarkdown {
                if textLine == "---" {
                    Divider()
                } else if let heading = markdownHeading(textLine) {
                    markdownRow(heading.title)
                        .font(heading.level == 1 ? .title : heading.level == 2 ? .title2 : .headline)
                        .fontWeight(.semibold)
                        .accessibilityAddTraits(.isHeader)
                } else if ["- ", "* ", "+ ", "• "].contains(where: { textLine.hasPrefix($0) }) {
                    bullet(markdownRow(String(textLine.dropFirst(2))))
                } else {
                    markdownRow(textLine)
                }
            } else if index == 0 {
                Text(textLine)
                    .fontWeight(.bold)
                    .padding(.vertical, 6)
            } else {
                bullet(Text(textLine))
            }
        }
    }
    
    var body: some View {
        Group {
            if usesLazyStack {
                LazyVStack(alignment: .leading, spacing: 20) {
                    noteRows
                }
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    noteRows
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.vertical)
        .font(.system(size: 16))
        .lineSpacing(7)
        .fontWeight(.medium)
        .fontDesign(.rounded)
        .lineLimit(nil)
        .textSelection(.enabled)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
}


