//
//  combinedDataSources.swift
//  Rep
//
//  Created by alex haidar on 5/16/26.
/* For multi data source support for
   the front-end main menu tabs */
import SwiftUI
import SwiftData


enum CombinedDataSource: Identifiable {
    case notionContent(UserPageTitle)
    case openaiChatContent(OpenAIChat)
    case repDesktopTranscription(RepDesktopTranscription)
    case repMobileTranscription(RepMobileTranscription)
    case obsidianPageTitle(ObsidianPageTitle)
    case ankiPageTitle(AnkiPageTitle)
    case googlePageTitle(GooglePageTitle)
    case mcpNotes(McpNotes)

    var pageID: String {
        switch self {
        case .notionContent(let page): return page.pageID
        case .openaiChatContent(let chat): return chat.openaiId
        case .repDesktopTranscription(let notes): return notes.userId
        case .repMobileTranscription(let notes): return notes.userId
        case .obsidianPageTitle(let page): return page.pageID
        case .ankiPageTitle(let page): return page.pageID
        case .googlePageTitle(let page): return page.pageID
        case .mcpNotes(let notes): return notes.pageID
        }
    }

    
    var id: String {            //TODO: add support for anthropic, and other data sources
        switch self {
        case .notionContent(let page):
            return "notion-\(page.pageID)"
        case .openaiChatContent(let chat):
            return "openai-\(chat.openaiId)"
        case .repDesktopTranscription(let desktopNotes):
            return "desktopNotes-\(desktopNotes.userId)"
        case .repMobileTranscription(let mobileNotes):
            return "mobileNotes-\(mobileNotes.userId)"
        case .obsidianPageTitle(let page):
            return "obsidianPageTitle-\(page.pageID)"
        case .ankiPageTitle(let page):
            return "ankiPageTitle-\(page.pageID)"
        case .googlePageTitle(let page):
            return "googlePageTitle-\(page.pageID)"
        case .mcpNotes(let notes):
            return "mcpNotes-\(notes.pageID)"
        }
    }
}

