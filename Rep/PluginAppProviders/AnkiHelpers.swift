//
//  AnkiHelpers.swift
//  Rep
//
/* Helpers for reading APKG ZIP metadata, compression handling,
   image extraction, and converting Anki HTML fields into Markdown
   via node tree-traversal for Rep's imported notes and Live Activities. */
import Foundation
import libxml2
import CZstd
import KimchiKit
import ImageIO
import UniformTypeIdentifiers


final class AnkiHelper {
    init() {}
   
    static let shared = AnkiHelper()

    
    func readUInt32(data: Data, offset: Int) -> UInt32 {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)}.littleEndian
    }

    func readUInt16(data: Data, offset: Int) -> UInt16 {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self)}.littleEndian
    }
    
    func decodeZstandard(_ compressed: Data) throws -> Data {
        guard let stream = ZSTD_createDStream() else { throw ErrorDesc.extractError }
        defer { _ = ZSTD_freeDStream(stream) }

        guard ZSTD_isError(ZSTD_initDStream(stream)) == 0 else { throw ErrorDesc.extractError }

        return try compressed.withUnsafeBytes { source in
            var input = ZSTD_inBuffer(src: source.baseAddress, size: source.count, pos: 0)
            var buffer = [UInt8](repeating: 0, count: ZSTD_DStreamOutSize())
            var decoded = Data()

            while true {
                let previousPosition = input.pos
                let (status, bytesWritten) = buffer.withUnsafeMutableBytes { chunk in
                    var output = ZSTD_outBuffer(dst: chunk.baseAddress, size: chunk.count, pos: 0)
                    let status = ZSTD_decompressStream(stream, &output, &input)
                    return (status, output.pos)
                }

                guard ZSTD_isError(status) == 0 else { throw ErrorDesc.extractError }
                decoded.append(contentsOf: buffer.prefix(bytesWritten))

                if status == 0 && input.pos == input.size { return decoded }
                guard input.pos > previousPosition || bytesWritten > 0 else {
                    throw ErrorDesc.extractError
                }
            }
        }
    }

    @MainActor
    func extractImages(rows: [String], entryOffsets: [String: Int], isModern: Bool, mediaDirectory: URL, extractEntry: (Int) async throws -> Data) async throws {
        guard let manifestOffset = entryOffsets["media"] else { return }
    
        let imageLines = rows.lazy.filter { $0.contains("![") }.flatMap { $0.components(separatedBy: .newlines) }
        let referencedNames: Set<String> = Set(imageLines.filter { $0.contains("![") }.flatMap { line in
            InlineMarkdown.parse(line).runs.compactMap { run -> String? in
                
                guard let source = run.imageURL, source.scheme == nil, source.host == nil, source.path == source.lastPathComponent else { return nil }
                return source.lastPathComponent
            }
        })
        
        guard !referencedNames.isEmpty else { return }

        let manifest = try await extractEntry(manifestOffset)
        let filenames = isModern ? try decodeModernMediaManifest(manifest) : try JSONDecoder().decode([String: String].self, from: manifest)
        let images = filenames.filter { referencedNames.contains($0.value) && isMediaFilename($0.value) }
        
        guard !images.isEmpty else { return }

        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        for (entryName, filename) in images {
            try Task.checkCancellation()
            guard let offset = entryOffsets[entryName] else { continue }
            do {
                let payload = try await extractEntry(offset)
                let imageData = isModern ? try decodeZstandard(payload) : payload
                let imageURL = mediaDirectory.appending(component: filename, directoryHint: .notDirectory)
                try imageData.write(to: imageURL, options: .atomic)
            } catch {
                print("[anki] Image extraction failed: \(error)")
            }
        }
    }

    func isMediaFilename(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." &&
        !name.contains("/") && !name.contains("\\") && name.rangeOfCharacter(from: .controlCharacters) == nil
    }

    func decodeModernMediaManifest(_ compressed: Data) throws -> [String: String] {
        let entries = try mediaFields(in: decodeZstandard(compressed), number: 1)
        var filenames: [String: String] = [:]
        for (index, entry) in entries.enumerated() {
            guard let bytes = try mediaFields(in: entry, number: 1).first,
                  let name = String(data: bytes, encoding: .utf8) else { throw ErrorDesc.extractError }
            filenames[String(index)] = name
        }
        return filenames
    }

    
    private func mediaFields(in data: Data, number: UInt64) throws -> [Data] {
        var cursor = 0
        var fields: [Data] = []

        func readVarint() throws -> UInt64 {
            var value: UInt64 = 0
            for shift in stride(from: 0, through: 63, by: 7) {
                guard cursor < data.count else { throw ErrorDesc.extractError }
                let byte = data[cursor]
                cursor += 1
                guard shift < 63 || byte <= 1 else { throw ErrorDesc.extractError }
                value |= UInt64(byte & 0x7F) << shift
                if byte < 0x80 { return value }
            }
            throw ErrorDesc.extractError
        }

        while cursor < data.count {
            let tag = try readVarint()
            guard tag >> 3 != 0 else { throw ErrorDesc.extractError }
            let length: Int
            switch tag & 7 {
            case 0:
                _ = try readVarint()
                continue
            case 1:
                length = 8
            case 2:
                guard let count = Int(exactly: try readVarint()) else { throw ErrorDesc.extractError }
                length = count
            case 5:
                length = 4
            default:
                throw ErrorDesc.extractError
            }
            guard length <= data.count - cursor else { throw ErrorDesc.extractError }
            let end = cursor + length
            if tag >> 3 == number, tag & 7 == 2 {
                fields.append(data.subdata(in: cursor..<end))
            }
            cursor = end
        }
        return fields
    }

    func convertHTMLToMarkdown(html: String) -> String {
        guard html.contains("<") || html.contains("&"),
              let byteCount: Int32 = Int32(exactly: html.utf8.count) else { return html }

        let options: Int32 = Int32(HTML_PARSE_RECOVER.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue | HTML_PARSE_NONET.rawValue)
        guard let document = html.withCString({ htmlReadMemory($0, byteCount, nil, "UTF-8", options) }) else { return html }
        defer { xmlFreeDoc(document) }

        guard let root = xmlDocGetRootElement(document) else { return "" }
        return renderNode(root).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func renderNode(_ node: xmlNodePtr) -> String {
        if node.pointee.type == XML_TEXT_NODE || node.pointee.type == XML_CDATA_SECTION_NODE {
            guard let content = node.pointee.content else { return "" }
            let text: String = String(cString: content).replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: #"[ \t\r\n\f]+"#, with: " ", options: .regularExpression)
            return escapeMarkdown(text)
        }

        guard node.pointee.type == XML_ELEMENT_NODE, let name = node.pointee.name else { return "" }
        let tag: String = String(cString: name)

        switch tag {
        case "head", "script", "style", "iframe", "template":
            return ""
        case "br":
            return "\n"
        case "hr":
            return "\n\n---\n\n"
        case "ul", "ol":
            return renderList(node, ordered: tag == "ol")
        case "img":
            let alt = escapeMarkdown((attribute("alt", node: node) ?? "").components(separatedBy: .newlines).joined(separator: " "))
            guard let source = attribute("src", node: node) else { return alt }
            let filename = source.removingPercentEncoding ?? source
            let filenameCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
            guard isMediaFilename(filename), let destination = filename.addingPercentEncoding(withAllowedCharacters: filenameCharacters) else { return alt }
            return "![\(alt)](\(destination))"
        case "pre":
            let text: String = textContent(node)
            let delimiter: String = codeDelimiter(text, minimumLength: 3)
            return "\n\n\(delimiter)\n\(text)\(text.hasSuffix("\n") ? "" : "\n")\(delimiter)\n\n"
        case "code", "kbd", "samp":
            let text: String = textContent(node)
            guard !text.isEmpty else { return "" }
            let delimiter: String = codeDelimiter(text, minimumLength: 1)
            let padding: String = text.hasPrefix("`") || text.hasSuffix("`") || (text.hasPrefix(" ") && text.hasSuffix(" ")) ? " " : ""
            return "\(delimiter)\(padding)\(text)\(padding)\(delimiter)"
        default:
            break
        }

        let content: String = renderChildren(node)
        switch tag {
        case "b", "strong":
            return wrapInline(content, marker: "**")
        case "i", "em":
            return wrapInline(content, marker: "*")
        case "s", "strike", "del":
            return wrapInline(content, marker: "~~")
        case "h1", "h2", "h3", "h4", "h5", "h6":
            let level: Int = Int(tag.dropFirst()) ?? 1
            return block(String(repeating: "#", count: level) + " " + content.trimmingCharacters(in: .whitespacesAndNewlines))
        case "p", "section", "article":
            return block(content)
        case "div":
            return block(content, separator: "\n")
        case "blockquote":
            let quote = content.trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
            return block(quote)
        case "a":
            guard let href = attribute("href", node: node),
                  let url = URL(string: href), let scheme = url.scheme?.lowercased(),
                  ["http", "https", "mailto"].contains(scheme) else { return content }
            let destination = url.absoluteString.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
            // Swift's Markdown parser drops the image URL when the image is nested inside a link.
            if content.contains("![") { return "\(content) [Open link](\(destination))" }
            return "[\(content)](\(destination))"
        case "span", "font":
            return renderInlineStyle(content, style: attribute("style", node: node) ?? "")
        default:
            return content
        }
    }

    private func renderChildren(_ node: xmlNodePtr) -> String {
        var markdown: String = ""
        var child = node.pointee.children
        while let current = child {
            var fragment: String = renderNode(current)
            if markdown.hasSuffix("\n") || markdown.hasSuffix(" ") {
                if fragment.hasPrefix(" ") { fragment.removeFirst() }
            }
            if fragment.hasPrefix("\n"), markdown.hasSuffix(" ") { markdown.removeLast() }

            let trailingBreaks = markdown.reversed().prefix(while: { $0 == "\n" }).count
            let leadingBreaks = fragment.prefix(while: { $0 == "\n" }).count
            if fragment != "\n" {
                fragment = String(fragment.dropFirst(min(trailingBreaks, leadingBreaks)))
            }
            markdown += fragment
            child = current.pointee.next
        }
        return markdown
    }

    private func renderList(_ node: xmlNodePtr, ordered: Bool) -> String {
        var items: [String] = []
        var number: Int = Int(attribute("start", node: node) ?? "") ?? 1
        var child = node.pointee.children
        while let current = child {
            if current.pointee.type == XML_ELEMENT_NODE, let name = current.pointee.name, String(cString: name) == "li" {
                let content = renderChildren(current).trimmingCharacters(in: .whitespacesAndNewlines)
                if !content.isEmpty {
                    let prefix = ordered ? "\(number). " : "- "
                    let indent = String(repeating: " ", count: prefix.count)
                    items.append(prefix + content.replacingOccurrences(of: "\n", with: "\n" + indent))
                }
                if number < Int.max { number += 1 }
            }
            child = current.pointee.next
        }
        return block(items.joined(separator: "\n"))
    }

    private func renderInlineStyle(_ content: String, style: String) -> String {
        var properties: [String: String] = [:]
        for declaration in style.split(separator: ";") {
            let pair = declaration.split(separator: ":", maxSplits: 1)
            guard pair.count == 2 else { continue }
            properties[pair[0].trimmingCharacters(in: .whitespaces).lowercased()] = pair[1].trimmingCharacters(in: .whitespaces).lowercased()
        }

        var markdown: String = content
        if let weight = properties["font-weight"], weight == "bold" || weight == "bolder" || (Int(weight) ?? 0) >= 600 {
            markdown = wrapInline(markdown, marker: "**")
        }
        if let style = properties["font-style"], style == "italic" || style.hasPrefix("oblique") {
            markdown = wrapInline(markdown, marker: "*")
        }
        if let decoration = properties["text-decoration"], decoration.contains("line-through") {
            markdown = wrapInline(markdown, marker: "~~")
        }
        return markdown
    }

    private func block(_ content: String, separator: String = "\n\n") -> String {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "" : separator + text + separator
    }

    private func wrapInline(_ content: String, marker: String) -> String {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return content }
        let leadingWhitespace = String(content.prefix(while: { $0.isWhitespace }))
        let trailingWhitespace = String(content.reversed().prefix(while: { $0.isWhitespace }).reversed())
        return leadingWhitespace + marker + text + marker + trailingWhitespace
    }

    private func escapeMarkdown(_ text: String) -> String {
        let specialCharacters: Set<Character> = ["\\", "*", "_", "`", "[", "]", "<", ">", "~"]
        var escaped: String = ""
        for character in text {
            if specialCharacters.contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return escaped
    }

    private func codeDelimiter(_ text: String, minimumLength: Int) -> String {
        var longestRun: Int = 0
        var currentRun: Int = 0
        for character in text {
            currentRun = character == "`" ? currentRun + 1 : 0
            longestRun = max(longestRun, currentRun)
        }
        return String(repeating: "`", count: max(minimumLength, longestRun + 1))
    }

    private func attribute(_ name: String, node: xmlNodePtr) -> String? {
        guard let value = xmlGetProp(node, name) else { return nil }
        defer { xmlFree(value) }
        return String(cString: value)
    }

    private func textContent(_ node: xmlNodePtr) -> String {
        guard let value = xmlNodeGetContent(node) else { return "" }
        defer { xmlFree(value) }
        return String(cString: value)
    }
}

actor AnkiLiveActivityThumbnailStore {
    static let shared = AnkiLiveActivityThumbnailStore()

    func cache(pageID: String) {
        guard let directory = AnkiLiveActivityMedia.directory(for: pageID) else { return }
        let originals = URL.applicationSupportDirectory
            .appending(component: "AnkiMedia", directoryHint: .isDirectory)
            .appending(component: pageID, directoryHint: .isDirectory)
        guard let files = try? FileManager.default.contentsOfDirectory(at: originals, includingPropertiesForKeys: nil),
              !files.isEmpty else { return }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for file in files {
                try Task.checkCancellation()
                let thumbnail = directory.appending(component: file.lastPathComponent)
                guard !FileManager.default.fileExists(atPath: thumbnail.path),
                      let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: Int(AnkiLiveActivityMedia.thumbnailHeight * 3)
                      ] as CFDictionary) else { continue }

                let data = NSMutableData()
                guard let encoder = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { continue }
                CGImageDestinationAddImage(encoder, image, nil)
                if CGImageDestinationFinalize(encoder) {
                    try (data as Data).write(to: thumbnail, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                }
            }
        } catch is CancellationError {
            return
        } catch {
            print("[anki] Live Activity thumbnail caching failed", error)
        }
    }

    func remove(pageIDs: Set<String>) {
        for pageID in pageIDs {
            if let directory = AnkiLiveActivityMedia.directory(for: pageID) {
                try? FileManager.default.removeItem(at: directory)
            }
        }
    }
}
