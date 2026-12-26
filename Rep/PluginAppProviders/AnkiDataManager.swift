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
            
            let chunkedRows: [String] = try await parseAnkiFile(fileUrl: fileUrl)
            guard !chunkedRows.isEmpty else { throw ErrorDesc.fileProcessingError }
            let ankiFileContent: String = chunkedRows.joined(separator: "\n\n")
            
            let pageTitle: String = fileUrl.deletingPathExtension().lastPathComponent
            let pageID: String = "anki:\(UUID().uuidString)"
            
            let title: AnkiPageTitle = AnkiPageTitle(pageID: pageID, text: pageTitle, emoji: nil)
            let content: AnkiPageContent = AnkiPageContent(pageID: pageID, userContentPage: ankiFileContent)
            content.fileUrlBookmark = try fileUrl.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            
            context.insert(title)
            context.insert(content)
            try context.save()
            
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
    private func parseAnkiFile(fileUrl: URL) async throws -> [String] {
        let ankiByteData: Data = try Data(contentsOf: fileUrl)
        guard ankiByteData.count >= 22 else { throw ErrorDesc.parsingError }
        
        for byteOffset in stride(from: ankiByteData.count - 22, through: max(0, ankiByteData.count - 65_557), by:  -1) {
            if ankiHelper.readUInt32(data: ankiByteData, offset: byteOffset) == signature {
                let centralDirectoryOffset: Int = Int(ankiHelper.readUInt32(data: ankiByteData, offset: byteOffset + 16))
                let decodedData: Data = try await readAndTraverseFileSpecs(ankiByteData: ankiByteData, byteOffset: centralDirectoryOffset)
                let notes: [[String]] = try await queryAnkiSql(decodedData: decodedData)
                return notes.map { fields in
                    fields.map { ankiHelper.convertHTMLToMarkdown(html: $0) }.joined(separator: "\n")
                }
            }
        }
        throw ErrorDesc.parsingError
    }
    
    private func readAndTraverseFileSpecs(ankiByteData: Data, byteOffset: Int) async throws -> Data {
        var advanceCursor: Int = byteOffset
        var entryOffset: Int?
        
        while advanceCursor + 46 <= ankiByteData.count {
            let fileNameLength: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 28))
            let extraLengthMeta: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 30))
            let commentLengthMeta: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 32))
            
            let fileNameStart: Int = advanceCursor + 46
            let extractedFileName: String = String(decoding: ankiByteData[fileNameStart..<(fileNameStart + fileNameLength)], as: UTF8.self)
            
            if extractedFileName == "collection.anki21" || extractedFileName == "collection.anki21b" {
                let compressedSize: Int = Int(ankiHelper.readUInt32(data: ankiByteData, offset: advanceCursor + 20))
                let uncompressedSize: Int = Int(ankiHelper.readUInt32(data: ankiByteData, offset: advanceCursor + 24))
                let localHeaderOffset: Int = Int(ankiHelper.readUInt32(data: ankiByteData, offset: advanceCursor + 42))
                let compressionMethod: UInt16 = UInt16(ankiHelper.readUInt16(data: ankiByteData, offset: advanceCursor + 10))
                
                let bytePayload = try await getAnkiByteCollection(ankiByteData: ankiByteData, localHeaderOffset: localHeaderOffset, compressedSize: compressedSize, uncompressedSize: uncompressedSize, compressionMethod: compressionMethod)
                
                if extractedFileName == "collection.anki21b" {      ///for newer anki deck files
                    return try ankiHelper.decodeZstandard(bytePayload)
                }
                return bytePayload
            } else {
                if extractedFileName == "collection.anki2" {
                    entryOffset = advanceCursor
                }
            }
            advanceCursor += 46 + fileNameLength + extraLengthMeta + commentLengthMeta
        }
        guard let entryOffset else { throw ErrorDesc.extractError }
        
        let compressedSize = Int(ankiHelper.readUInt32(data: ankiByteData, offset: entryOffset + 20))
        let uncompressedSize = Int(ankiHelper.readUInt32(data: ankiByteData, offset: entryOffset + 24))
        let localHeaderOffset = Int(ankiHelper.readUInt32(data: ankiByteData, offset: entryOffset + 42))
        let compressionMethod = ankiHelper.readUInt16(data: ankiByteData, offset: entryOffset + 10)

        return try await getAnkiByteCollection(ankiByteData: ankiByteData, localHeaderOffset: localHeaderOffset, compressedSize: compressedSize, uncompressedSize: uncompressedSize, compressionMethod: compressionMethod)
    }
    
    private func getAnkiByteCollection(ankiByteData: Data, localHeaderOffset: Int, compressedSize: Int, uncompressedSize: Int, compressionMethod: UInt16) async throws -> Data {
        let fileByteContent: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: localHeaderOffset + 26))
        let fileByteExtraLength: Int = Int(ankiHelper.readUInt16(data: ankiByteData, offset: localHeaderOffset + 28))
        let dataStart: Int = localHeaderOffset + 30 + fileByteContent + fileByteExtraLength
        
        guard dataStart <= ankiByteData.count, compressedSize <= ankiByteData.count - dataStart else { throw ErrorDesc.extractError }
        let compresedByteData: Data = ankiByteData.subdata(in: dataStart..<(dataStart + compressedSize))
        
        if compressionMethod == 8 {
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


