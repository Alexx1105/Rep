//
//  DynamicNotesUiHelpers.swift
//  Rep
//
//  Created by alex haidar on 12/11/26.
/* Helpers for markdown, plain and other custom
   rendering for dynamic notes LiveActivities */
import Foundation
import SwiftUI
import KimchiKit
import UIKit
#if DEBUG
import WidgetKit
#endif


var rendersMarkdown = true

public func isMarkdownDivider(_ line: String) -> Bool {
    line.trimmingCharacters(in: .whitespaces) == "---"
}

private func markdownRows(_ lines: [String]) -> [String] {
    var rows: [String] = []
    var paragraph: [String] = []
    
    for line in lines {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if isMarkdownDivider(trimmed) {
            if !paragraph.isEmpty {
                rows.append(paragraph.joined(separator: " "))
                paragraph.removeAll(keepingCapacity: true)
            }
            rows.append(trimmed)
        } else if !trimmed.isEmpty {
            paragraph.append(trimmed)
        }
    }
    
    if !paragraph.isEmpty {
        rows.append(paragraph.joined(separator: "\n"))
    }
    return rows
}

@ViewBuilder
public func noteText(_ lines: [String]) -> some View {
    if rendersMarkdown {
        let rows = markdownRows(lines)
        
        Grid(alignment: .leading, verticalSpacing: 3) {
            ForEach(rows.indices, id: \.self) { index in
                let textLine = rows[index]
                
                if isMarkdownDivider(textLine) {
                    Rectangle()
                        .fill(.white.opacity(0.45))
                        .frame(height: 1)
                        .gridCellUnsizedAxes(.horizontal)
                } else {
                    let formatted = InlineMarkdown.parse(textLine)
                    
                    ViewThatFits(in: .horizontal) {
                        Text(formatted)
                            .fixedSize(horizontal: true, vertical: true)
                        
                        Text(formatted)
                        
                            .fixedSize(horizontal: true, vertical: true)
                        
                        Text(formatted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, maxHeight: 160, alignment: .leading)
                    .font(.system(size: rendersMarkdown ? 12 : 14, design: .rounded)).padding(.bottom, rendersMarkdown ? 8 : 12)
                }
            }
        }
    } else {
        Text(lines.joined(separator: "\n"))
    }
}


struct RichCodeMarkdownView: View {
    let markdown: String
    @Environment(\.colorScheme) private var colorScheme
    private let lockScreenBlocks: [Block]?
    
    private struct Block {
        let id: Int?
        let isCode: Bool
        let language: String?
        var text: AttributedString
    }

    init(markdown: String) {
        self.markdown = markdown
        lockScreenBlocks = nil
    }

    init?(lockScreenLines: [String]) {
        let source = lockScreenLines.joined(separator: "\n")
        guard let blocks = Self.lockScreenBlocks(in: source) else { return nil }
        markdown = source
        lockScreenBlocks = blocks
    }
    
    private enum SyntaxColor {
        case comment, keyword, literal, string, variable, attribute, name, error
        
        func color(in scheme: ColorScheme) -> Color {
            let palette: (light: UInt32, dark: UInt32) = switch self {
            case .comment: (0x4F4F4F, 0xB9B9B9)
            case .keyword: (0xAB4F7A, 0xF8A6C8)
            case .literal: (0xAC4F23, 0xF1A275)
            case .string: (0x3A843F, 0x83D197)
            case .variable: (0x643CAE, 0xB897F4)
            case .attribute: (0xB8802B, 0xF9DC78)
            case .name: (0x1F4E94, 0x63A8F8)
            case .error: (0xBA2623, 0xFF8583)
            }
            let hex = scheme == .dark ? palette.dark : palette.light
            return Color(
                red: Double((hex >> 16) & 0xFF) / 255,
                green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255
            )
        }
    }
    
    var body: some View {
        if let lockScreenBlocks {
            lockScreenContent(lockScreenBlocks)
        } else {
            previewContent
        }
    }

    private var previewContent: some View {
        let blocks = parseBlocks()
        
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(blocks.indices, id: \.self) { index in
                let block = blocks[index]
                if block.isCode {
                    codeBlock(block)
                } else {
                    Text(block.text)
                }
            }
        }
        .font(.system(size: 13, design: .rounded))
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lockScreenContent(_ blocks: [Block]) -> some View {
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(blocks.indices, id: \.self) { index in
                    let block = blocks[index]
                    if block.isCode {
                        codeBlock(block)
                    } else {
                        noteText(String(block.text.characters).components(separatedBy: .newlines))
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if let firstCode = blocks.first(where: \.isCode) {
                codeBlock(firstCode, lineLimit: 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 80, alignment: .topLeading)
    }

    private static func lockScreenBlocks(in source: String) -> [Block]? {
        guard source.contains("```"),
              let document = try? AttributedString(markdown: source, options: .init(appliesSourcePositionAttributes: true))
        else { return nil }

        var blocks: [Block] = []
        var cursor = source.startIndex
        for run in document.runs {
            guard case .codeBlock(let language)? = run.presentationIntent?.components.first?.kind,
                  let position = run.markdownSourcePosition,
                  let range = Range(position, in: source),
                  range.lowerBound >= cursor,
                  isClosedBacktickFence(source[range])
            else { continue }

            let prose = String(source[cursor..<range.lowerBound])
            if !prose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks.append(Block(id: nil, isCode: false, language: nil, text: AttributedString(prose)))
            }
            blocks.append(Block(id: nil, isCode: true, language: language, text: AttributedString(document[run.range])))
            cursor = range.upperBound
        }
        guard !blocks.isEmpty else { return nil }

        let remainder = String(source[cursor...])
        if !remainder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blocks.append(Block(id: nil, isCode: false, language: nil, text: AttributedString(remainder)))
        }
        return blocks
    }

    private static func isClosedBacktickFence(_ source: Substring) -> Bool {
        let lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard lines.count >= 2, let first = lines.first, let last = lines.last else { return false }
        let openCount = first.prefix(while: { $0 == "`" }).count
        let close = last.trimmingCharacters(in: .whitespaces)
        return openCount >= 3 && close.count >= openCount && close.allSatisfy { $0 == "`" }
    }
    
    private func parseBlocks() -> [Block] {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .full)
        guard let document = try? AttributedString(markdown: markdown, options: options) else {
            return [Block(id: nil, isCode: false, language: nil, text: AttributedString(markdown))]
        }
        
        var blocks: [Block] = []
        for run in document.runs {
            let intent = run.presentationIntent?.components.first
            let text = AttributedString(document[run.range])
            
            if let last = blocks.indices.last, blocks[last].id == intent?.identity {
                blocks[last].text += text
            } else if case .codeBlock(let language)? = intent?.kind {
                blocks.append(Block(id: intent?.identity, isCode: true, language: language, text: text))
            } else {
                blocks.append(Block(id: intent?.identity, isCode: false, language: nil, text: text))
            }
        }
        return blocks
    }
    
    
    private func codeBlock(_ block: Block, lineLimit: Int? = nil) -> some View {
        let rawCode = String(block.text.characters)
        let code = rawCode.hasSuffix("\n") ? String(rawCode.dropLast()) : rawCode
        
        return VStack(alignment: .leading, spacing: 4) {
            Text(block.language ?? "Code")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
            
            Text(highlightedCode(code, language: block.language))
                .font(.system(size: 12, design: .monospaced))
                .lineLimit(lineLimit)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.primary)
        .background(Color(white: colorScheme == .dark ? 0.11 : 0.96), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.primary.opacity(0.14))
        }
    }
    
    private static let swiftTokens = try? NSRegularExpression(
        pattern: #"(//[^\n]*|/\*[\s\S]*?\*/)|("(?:\\.|[^"\\])*")|(@[A-Za-z_]\w*)|(\b(?:true|false|nil)\b|\b\d+(?:\.\d+)?\b)|(\b(?:let|var|func|return|if|else|for|in|import|guard|struct|class|enum|case|switch|private|public|throws|try|await|async)\b|[-+*/%=!<>?&|^~]+)|(#[A-Za-z_]\w*)|(\b[A-Za-z_]\w*\b|\$\d+)"#
    )
    
    private static let diffTokens = try? NSRegularExpression(
        pattern: #"(?m)^(?:(---[ \t][^\n]*|\+\+\+[ \t][^\n]*|@@[^\n]*)|(\+[^\n]*)|(-[^\n]*))"#
    )
    
    private func highlightedCode(_ code: String, language: String?) -> AttributedString {
        let tokens: NSRegularExpression?
        let roles: [SyntaxColor]
        switch language?.lowercased() {
        case "swift":
            tokens = Self.swiftTokens
            roles = [.comment, .string, .attribute, .literal, .keyword, .name, .variable]
        case "diff":
            tokens = Self.diffTokens
            roles = [.name, .string, .error]
        default:
            return AttributedString(code)
        }
        guard let tokens else { return AttributedString(code) }
        
        var result = AttributedString()
        var cursor = code.startIndex
        for match in tokens.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
            guard let range = Range(match.range, in: code) else { continue }
            result += AttributedString(String(code[cursor..<range.lowerBound]))
            var styled = AttributedString(String(code[range]))
            if let role = roles.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }) {
                styled.foregroundColor = roles[role].color(in: colorScheme)
            }
            result += styled
            cursor = range.upperBound
        }
        result += AttributedString(String(code[cursor...]))
        return result
    }
}

#if DEBUG
private struct RichCodeLockScreenPreview: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DynamicRepAttributes.self) { context in
            RichCodeMarkdownView(markdown: context.state.userContentPage.joined(separator: "\n"))
                .foregroundStyle(.white)
                .padding(12)
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(.black)
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { EmptyView() }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                EmptyView()
            } minimal: {
                EmptyView()
            }
        }
    }
}

#Preview("Rich Code Markdown · Lock Screen", as: .content, using: DynamicRepAttributes(activityID: "code-preview")) {
    RichCodeLockScreenPreview()
} contentStates: {
    DynamicRepAttributes.ContentState(
        plainText: "Swift review",
        userContentPage: [
            "**Swift review:** Use `map` to transform each value.",
            "",
            "```swift",
            "let values = [1, 2, 3]",
            "let doubled = values.map { $0 * 2 }",
            "// [2, 4, 6]",
            "```"
        ]
    )
    DynamicRepAttributes.ContentState(
        plainText: "Diff review",
        userContentPage: [
            "**Diff review:** Compare the two settings.",
            "",
            "```diff",
            "@@ Review interval @@",
            "- let interval = 10",
            "+ let interval = 15",
            "```"
        ]
    )
}
#endif

struct NoteBodyGradient: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [.clear, Color.mmBackground],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 18)
            
            Color.mmBackground
        }
        .padding(.top, -14)
    }
}

struct LiveActivityImageNoteView: View {
    private enum Row {
        case text([String])
        case image(UIImage, String)
    }

    private let rows: [Row]
    private let firstImage: Row
    private let showsFencedCode: Bool
    private let maxHeight: CGFloat
    private let imageHeight: CGFloat

    init?(lines: [String], pageID: String?, previewImage: UIImage?, showsFencedCode: Bool = false,
          maxHeight: CGFloat, imageHeight: CGFloat = AnkiLiveActivityMedia.thumbnailHeight) {
        let mediaDirectory = pageID.flatMap { AnkiLiveActivityMedia.directory(for: $0) }
        guard mediaDirectory != nil || previewImage != nil else { return nil }

        var rows: [Row] = []
        var textLines: [String] = []
        var firstImage: Row?
        var isInCodeFence = false
        for line in lines.flatMap({ $0.components(separatedBy: .newlines) }) {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                isInCodeFence.toggle()
            }
            guard !isInCodeFence, line.contains("![") else {
                textLines.append(line)
                continue
            }

            let markdown = InlineMarkdown.parse(line)
            let images: [Row] = markdown.runs[\.imageURL].compactMap { source, range in
                guard let source, source.scheme == nil, source.host == nil,
                      source.path == source.lastPathComponent else { return nil }
                let filename = source.lastPathComponent
                guard !filename.isEmpty, filename != ".", filename != ".." else { return nil }
                let image: UIImage?
                if filename == "preview.png", let previewImage {
                    image = previewImage
                } else if let mediaDirectory,
                          let data = try? Data(contentsOf: mediaDirectory.appending(component: filename)) {
                    image = UIImage(data: data, scale: 3)
                } else {
                    image = nil
                }
                guard let image else { return nil }
                let alt = String(markdown[range].characters).replacingOccurrences(of: "\u{FFFC}", with: "")
                return .image(image, alt.isEmpty ? "Anki image" : alt)
            }
            guard !images.isEmpty else {
                textLines.append(line)
                continue
            }
            if !textLines.isEmpty {
                rows.append(.text(textLines))
                textLines.removeAll(keepingCapacity: true)
            }
            if firstImage == nil { firstImage = images.first }
            rows.append(contentsOf: images)
        }
        if !textLines.isEmpty { rows.append(.text(textLines)) }
        guard let firstImage else { return nil }
        self.rows = rows
        self.firstImage = firstImage
        self.showsFencedCode = showsFencedCode
        self.maxHeight = maxHeight
        self.imageHeight = imageHeight
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(rows.indices, id: \.self) { index in
                    rowView(rows[index])
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            rowView(firstImage)
        }
        .frame(maxWidth: .infinity, maxHeight: maxHeight, alignment: .topLeading)
    }

    @ViewBuilder
    private func rowView(_ row: Row) -> some View {
        switch row {
        case .text(let lines):
            if showsFencedCode, let code = RichCodeMarkdownView(lockScreenLines: lines) {
                code
            } else {
                noteText(lines)
            }
        case .image(let image, let alt):
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: imageHeight)
                .clipShape(.rect(cornerRadius: 6))
                .padding(.top, 6)
                .accessibilityLabel(Text(alt))
        }
    }
}

struct ExpandedIslandNoteView: View {
    let lines: [String]
    let rendersMarkdown: Bool
    var pageID: String? = nil
    var previewImage: UIImage? = nil
    
    var body: some View {
        if rendersMarkdown, let imageNote = LiveActivityImageNoteView(
            lines: lines, pageID: pageID, previewImage: previewImage, maxHeight: 72, imageHeight: 56
        ) {
            imageNote.foregroundStyle(.white)
        } else {
            textContent
        }
    }

    private var textContent: some View {
        let rows = rendersMarkdown ? markdownRows(lines) : [lines.joined(separator: "\n")]
        let paragraphs = rows.filter { !rendersMarkdown || !isMarkdownDivider($0) }
        let firstParagraph = paragraphs.first ?? ""
        let preview = paragraphs.count > 1 ? firstParagraph + " …" : firstParagraph
        
        return ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(paragraphs.indices, id: \.self) { index in
                    noteParagraph(paragraphs[index])
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            
            noteParagraph(preview)
                .lineLimit(3)
        }
        .font(.system(size: 14, design: .rounded))
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .lineSpacing(2)
        .frame(maxWidth: .infinity, maxHeight: 72, alignment: .topLeading)
    }
    
    private func noteParagraph(_ text: String) -> Text {
        rendersMarkdown ? Text(InlineMarkdown.parse(text)) : Text(verbatim: text)
    }
}

let lockScreenCardMaxHeight: CGFloat = 160

func card(title: String, settingsURL: URL?, lines: [String], compact: Bool, showsFencedCode: Bool = false,
          pageID: String? = nil, previewImage: UIImage? = nil) -> some View {
    let headerTopInset: CGFloat = 16
    let headerBottomInset: CGFloat = compact ? 6 : 4
    let headerButtonHeight: CGFloat = 35
    let spacing: CGFloat = compact ? 2 : 4
    let bodyBottomInset: CGFloat = compact ? 10 : 18
    let bodyMaxHeight = lockScreenCardMaxHeight - headerTopInset - headerButtonHeight - headerBottomInset - spacing - bodyBottomInset
    
    return VStack(alignment: .leading, spacing: spacing) {
        HStack {
            Text(title)
                .font(.system(size: rendersMarkdown ? 12 : 14, design: .rounded))
                .lineLimit(1)
                .foregroundStyle(Color.intervalBlue)
                .padding(.horizontal, compact ? 12 : 10)
                .padding(.vertical, compact ? 4 : 8)
                .background(Color.intervalBlue.opacity(0.2), in: Capsule())
            
            Spacer(minLength: 8)
            
            if let settingsURL {
                Link(destination: settingsURL) {
                    Image(systemName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90")
                        .foregroundStyle(Color.mmBackground)
                        .frame(width: 52, height: headerButtonHeight)
                        .background(Color.kimchilabs.opacity(0.8), in: Capsule())
                        .contentShape(Capsule())
                        .scaleEffect(compact ? 0.8 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open this page’s note settings")
            }
        }
        .padding(.top, headerTopInset)
        .padding(.bottom, headerBottomInset)
        .padding(.horizontal, compact ? 6 : 4)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
        .zIndex(1)
        
        Group {
            if let imageNote = LiveActivityImageNoteView(lines: lines, pageID: pageID, previewImage: previewImage,
                                                         showsFencedCode: showsFencedCode, maxHeight: bodyMaxHeight) {
                imageNote
            } else if showsFencedCode, let richNote = RichCodeMarkdownView(lockScreenLines: lines) {
                richNote
            } else {
                ViewThatFits(in: .vertical) {
                    noteText(lines)
                        .fixedSize(horizontal: false, vertical: true)

                    let preview = lines.filter { !rendersMarkdown || !isMarkdownDivider($0) }.joined(separator: "\n")
                    Group {
                        if rendersMarkdown {
                            Text(InlineMarkdown.parse(preview))
                        } else {
                            Text(verbatim: preview)
                        }
                    }
                    .font(.system(size: rendersMarkdown ? 12 : 14, design: .rounded))
                    .lineLimit(5)
                }
            }
        }
            .font(.system(
                size: 14,
                design: .rounded
            ))
            .multilineTextAlignment(.leading)
            .lineSpacing(2)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: bodyMaxHeight, alignment: .topLeading)
            .clipped()
            .padding(.bottom, bodyBottomInset)
            .background {
                NoteBodyGradient()
                    .ignoresSafeArea(.container, edges: .bottom)
            }
    }
}
