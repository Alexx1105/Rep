//
//  McpClientStructs.swift
//  Rep
//
//  Created by alex haidar on 11/26/26.
//
import Foundation


struct RepGptNotesPayload: Decodable {
    let source: String
    let title: String?
    let content: String
    let format: String
    let sent_at: String
    let note_id: String?
}

struct RepGptNotesSettings: Decodable {  ///mcp tool calls for controlling settings
    let schedule: RepGptNotesSchedule?
    let batchSize: Int?
    let orderingMode: NotesConfig.NotesOrder?

    enum CodingKeys: String, CodingKey {
        case schedule
        case batchSize = "batch_size"
        case orderingMode = "ordering_mode"
    }
    
    struct RepGptNotesSchedule: Decodable {
        let intervalSeconds: Int

        enum CodingKeys: String, CodingKey {
            case intervalSeconds = "interval_seconds"
        }
    }
}
