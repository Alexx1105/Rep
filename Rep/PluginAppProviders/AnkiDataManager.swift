//
//  AnkiDataManager.swift
//  Rep
//
//  Created by alex haidar on 12/20/26.
/* Data manager for anki plugin follows a
 different flow as anki zip byte data but
 be dumped, traversed, and sql must be queried */
import Foundation
import SwiftData
import CryptoKit
import SQLite3
import Compression
//TODO: add sync functionality


@MainActor
final class AnkiDataManager: ObservableObject {
    private init() {}
    
    static let shared = AnkiDataManager()
    let ankiHelper = AnkiHelper.shared
    @Published public private(set) var isPageImportedNotification: Bool = false
    
    
    func fetchFirstTimeAnkiFiles(urls: [URL], context: ModelContext) async throws {
        self.isPageImportedNotification = false
        guard !urls.isEmpty else { throw ErrorDesc.invalidUrlError }
        
        for fileUrl in urls {
            try Task.checkCancellation()
            let isAccessing: Bool = fileUrl.startAccessingSecurityScopedResource()
            defer {
                if isAccessing {
                    fileUrl.stopAccessingSecurityScopedResource()
                }
            }
            
            guard fileUrl.pathExtension.lowercased() == "apkg" else { throw ErrorDesc.fileProcessingError }
            
            let pageID: String = "anki:\(UUID().uuidString)"
            let mediaDirectory = URL.applicationSupportDirectory.appending(component: "AnkiMedia", directoryHint: .isDirectory).appending(component: pageID, directoryHint: .isDirectory)
            var didSavePage = false
            defer {
                if !didSavePage { try? FileManager.default.removeItem(at: mediaDirectory) }
            }
            
            let chunkedRows: [String] = try await parseAnkiFile(fileUrl: fileUrl, mediaDirectory: mediaDirectory)
            guard !chunkedRows.isEmpty else { throw ErrorDesc.fileProcessingError }
            let ankiFileContent: String = chunkedRows.joined(separator: "\n\n")
            
            let pageTitle: String = fileUrl.deletingPathExtension().lastPathComponent
            
            let title: AnkiPageTitle = AnkiPageTitle(pageID: pageID, text: pageTitle, emoji: nil)
            let content: AnkiPageContent = AnkiPageContent(pageID: pageID, userContentPage: ankiFileContent)
            content.fileUrlBookmark = try fileUrl.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            
            context.insert(title)
            context.insert(content)
            try context.save()
            didSavePage = true
            await AnkiLiveActivityThumbnailStore.shared.cache(pageID: pageID)
            
            Task {
                let token: String = await PushTokenManager.generatePushToken()
                for row: String in chunkedRows {
                    let contentHash: String = SHA256.hash(data: Data(row.utf8)).map { String(format: "%02x", $0) }.joined()
                    await SupabaseClientManager.shared.supabaseAnkiUpsert(token: token, pageID: pageID, title: pageTitle, content: row, contentHash: contentHash)
                }
            }
        }
        self.isPageImportedNotification = true
    }
    
    let signature: UInt32 = 0x06054b50      ///Byte signature for .zip aka EOCD
    private func parseAnkiFile(fileUrl: URL, mediaDirectory: URL) async throws -> [String] {
        let ankiByteData: Data = try Data(contentsOf: fileUrl)
        guard ankiByteData.count >= 22 else { throw ErrorDesc.parsingError }
        
        for byteOffset in stride(from: ankiByteData.count - 22, through: max(0, ankiByteData.count - 65_557), by:  -1) {
            if ankiHelper.readUInt32(data: ankiByteData, offset: byteOffset) == signature {
                let centralDirectoryOffset: Int = Int(ankiHelper.readUInt32(data: ankiByteData, offset: byteOffset + 16))
                let centralDirectorySize: Int = Int(ankiHelper.readUInt32(data: ankiByteData, offset: byteOffset + 12))
                let centralDirectoryEnd: Int = centralDirectoryOffset + centralDirectorySize
                guard centralDirectoryEnd <= byteOffset else { throw ErrorDesc.extractError }
                
                let entryOffsets: [String: Int] = try readAndTraverseFileSpecs(ankiByteData: ankiByteData, centralDirectory: centralDirectoryOffset..<centralDirectoryEnd)
                let collectionNames: [String] = ["collection.anki21b", "collection.anki21", "collection.anki2"]
                
                guard let collectionName = collectionNames.first(where: { entryOffsets[$0] != nil }), let offset = entryOffsets[collectionName] else { throw ErrorDesc.extractError }
                
                let payload: Data = try await extractZipEntry(ankiByteData: ankiByteData, entryOffset: offset)
                let isModern: Bool = collectionName == "collection.anki21b"
                let decodedData: Data = isModern ? try ankiHelper.decodeZstandard(payload) : payload
                let notes: [[String]] = try await queryAnkiSql(decodedData: decodedData)
                let rows: [String] = notes.map { fields in
                    fields.map { ankiHelper.convertHTMLToMarkdown(html: $0) }.joined(separator: "\n")
                }
                
                do {
                    try await ankiHelper.extractImages(rows: rows, entryOffsets: entryOffsets, isModern: isModern, mediaDirectory: mediaDirectory) { entryOffset in
                        try await self.extractZipEntry(ankiByteData: ankiByteData, entryOffset: entryOffset)
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    print("[anki] Media extraction failed", ErrorDesc.extractError, error)
                }
                return rows
            }
        }
        throw ErrorDesc.parsingError
    }
    
    private func readAndTraverseFileSpecs(ankiByteData: Data, centralDirectory: Range<Int>) throws -> [String: Int] {
        var advanceCursor: Int = centralDirectory.lowerBound
        var entryOffsets: [String: Int] = [:]
        
        while advanceCursor < centralDirectory.upperBound {     ///0x02014b50 is the individual file entry signature
            guard advanceCursor + 46 <= centralDirectory.upperBound, ankiHelper.readUInt32(data: ankiByteData, offset: advanceCursor) == 0x02014b50 else { throw ErrorDesc.extractError }
            
            let fileNameLength: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 28))
            let extraLengthMeta: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 30))
            let commentLengthMeta: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 32))
            
            let fileNameStart: Int = advanceCursor + 46
            let fileNameEnd: Int = fileNameStart + fileNameLength
            let nextEntry: Int = fileNameEnd + extraLengthMeta + commentLengthMeta
            guard nextEntry <= centralDirectory.upperBound else { throw ErrorDesc.extractError }
            
            let extractedFileName: String = String(decoding: ankiByteData[fileNameStart..<fileNameEnd], as: UTF8.self)
            entryOffsets[extractedFileName] = advanceCursor
            advanceCursor = nextEntry
        }
        return entryOffsets
    }
    
    private func extractZipEntry(ankiByteData: Data, entryOffset: Int) async throws -> Data {           ///byte offsets for extracting media headers for images
        let compressedSize = Int(ankiHelper.readUInt32(data: ankiByteData, offset: entryOffset + 20))
        let uncompressedSize = Int(ankiHelper.readUInt32(data: ankiByteData, offset: entryOffset + 24))
        let localHeaderOffset = Int(ankiHelper.readUInt32(data: ankiByteData, offset: entryOffset + 42))
        let compressionMethod = ankiHelper.readUInt16(data: ankiByteData, offset: entryOffset + 10)
        
        return try await getAnkiByteCollection(ankiByteData: ankiByteData,localHeaderOffset: localHeaderOffset, compressedSize: compressedSize, uncompressedSize: uncompressedSize, compressionMethod: compressionMethod)
    }
    
    private func getAnkiByteCollection(ankiByteData: Data, localHeaderOffset: Int, compressedSize: Int, uncompressedSize: Int, compressionMethod: UInt16) async throws -> Data {
        guard localHeaderOffset + 30 <= ankiByteData.count else { throw ErrorDesc.extractError }
        let fileByteContent: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: localHeaderOffset + 26))
        let fileByteExtraLength: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: localHeaderOffset + 28))
        let dataStart: Int = localHeaderOffset + 30 + fileByteContent + fileByteExtraLength
        
        guard dataStart <= ankiByteData.count, compressedSize <= ankiByteData.count - dataStart else { throw ErrorDesc.extractError }
        let compresedByteData: Data = ankiByteData.subdata(in: dataStart..<(dataStart + compressedSize))
        
        if compressionMethod == 8 {
            guard compressedSize > 0, uncompressedSize > 0 else { throw ErrorDesc.extractError }
            let destinationBuffer: UnsafeMutablePointer = UnsafeMutablePointer<UInt8>.allocate(capacity: uncompressedSize)
            defer { destinationBuffer.deallocate() }
            
            let decompressedSize: Int = compresedByteData.withUnsafeBytes { buffer in
                compression_decode_buffer(destinationBuffer, uncompressedSize, buffer.bindMemory(to: UInt8.self).baseAddress!, compresedByteData.count, nil, COMPRESSION_ZLIB)
            }
            guard decompressedSize == uncompressedSize else { throw ErrorDesc.extractError }
            let decodedData: Data = Data(bytes: destinationBuffer, count: decompressedSize)
            return decodedData
        }
        guard compressionMethod == 0 else { throw ErrorDesc.extractError }
        return compresedByteData
    }
    
    private func queryAnkiSql(decodedData: Data) async throws -> [[String]] {
        let temporaryUrl: URL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite")
        try decodedData.write(to: temporaryUrl)
        
        defer { try? FileManager.default.removeItem(at: temporaryUrl) }
        
        var database: OpaquePointer?
        var queryReference: OpaquePointer?
        
        defer { sqlite3_close(database) }
        
        let dbUrl: String = temporaryUrl.absoluteString + "?immutable=1"    ///for handling -wal sidecar file in sql
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI
        
        guard sqlite3_open_v2(dbUrl, &database, flags, nil) == SQLITE_OK else { throw ErrorDesc.sqlQueryError }
        let queryInjection: String = "SELECT flds FROM notes"
        guard sqlite3_prepare(database, queryInjection, -1, &queryReference, nil) == SQLITE_OK else { throw ErrorDesc.sqlQueryError }
        
        defer { sqlite3_finalize(queryReference) }
        
        var storeQueriedNotes: [[String]] = []
        while sqlite3_step(queryReference) == SQLITE_ROW {
            guard let queriedVal = sqlite3_column_text(queryReference, 0) else { continue }
            
            let splitContent: [String] = String(cString: queriedVal).components(separatedBy: "\u{001F}")
            storeQueriedNotes.append(splitContent)
        }
        print("[anki] Read \(storeQueriedNotes.count) notes from SQLite")
        return storeQueriedNotes
    }
}


