/* custom UI elements, markdown, bullets, headings,
 and list custom rendering styles for AI chat
 and trasncription notes defined here */
import SwiftUI
import Foundation
import KimchiKit



struct AINotesContentView: View {
    let text: String
    var rendersMarkdown = false
    var stripsLeadingBullets = false
    var usesLazyStack = false
    var showsMarkdownLinkIcons = false
    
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

    private func markdownText(_ content: String) -> Text {
        let markdown = InlineMarkdown.parse(content)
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

    private func bullet(_ text: Text) -> some View {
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
                    markdownText(heading.title)
                        .font(heading.level == 1 ? .title : heading.level == 2 ? .title2 : .headline)
                        .fontWeight(.semibold)
                        .accessibilityAddTraits(.isHeader)
                } else if ["- ", "* ", "+ ", "• "].contains(where: { textLine.hasPrefix($0) }) {
                    bullet(markdownText(String(textLine.dropFirst(2))))
                } else {
                    markdownText(textLine)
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


