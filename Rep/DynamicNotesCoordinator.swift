//
//  DynamicNotesCoordinator.swift
//  Rep
//
//  Created by alex haidar on 9/25/26.
//
/* middleware coordinator for UI slider change
 operations and interacting the supabase backend */
import Foundation
import SwiftUI
import Supabase
import KimchiKit


@MainActor
public final class DynamicNotesCoordinator: ObservableObject {
    init(dataSource: CombinedDataSource) {
        self.dataSource = dataSource
    }
    
    private var currentTask: Task<Void, Never>?
    
    let supabase = SupabaseClientManager.shared
    
    let dataSource: CombinedDataSource
    var dataSourceId: String {
        switch dataSource {
        case .notionContent(let notionPage):
            return notionPage.pageID
        case .obsidianPageTitle(let obsidianPage):
            return obsidianPage.pageID
        case .ankiPageTitle(let ankiPage):
            return ankiPage.pageID
        case .googlePageTitle(let googlePage):
            return googlePage.pageID
        case .openaiChatContent(let openaiChat):
            return openaiChat.openaiId
        case .repDesktopTranscription(let desktopTranscription):
            return desktopTranscription.userId
        case .repMobileTranscription(let mobileTranscription):
            return mobileTranscription.userId
        case .mcpNotes(let notes):
            return notes.pageID
        }
    }
    
    
    var dataSourceTitle: String {
        switch dataSource {
        case .notionContent(let notion):
            return notion.text
        case .obsidianPageTitle(let obsidian):
            return obsidian.text
        case .ankiPageTitle(let anki):
            return anki.text
        case .googlePageTitle(let google):
            return google.text
        case .openaiChatContent(let openai):
            return String(openai.content.prefix(20))
        case .repDesktopTranscription(let desktopAudio):
            return String(desktopAudio.fullNotes.prefix(30))
        case .repMobileTranscription(let mobileAudio):
            return String(mobileAudio.fullNotes.prefix(30))
        case .mcpNotes(let notes):
            return notes.title ?? String(notes.content.prefix(30))
        }
    }
    
    
    let frequencyOptions: [SliderView.SliderOption] = [
        .init(label: "Off", symbolName: "multiply.circle", interval: DateComponents(minute: 1)),
        .init(label: "1hr", symbolName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90", interval: DateComponents(minute: 60)),
        .init(label: "2h 30m", symbolName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90", interval: DateComponents(hour: 2, minute: 30)),
        .init(label: "3h 40m", symbolName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90", interval: DateComponents(hour: 3, minute: 40))
    ]
    
    let hyperModeOptions: [SliderView.SliderOption] = [
        .init(label: "Off", symbolName: "multiply.circle", interval: DateComponents(minute: 1)),
        .init(label: "10m", symbolName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90", interval: DateComponents(minute: 10)),
        .init(label: "30m", symbolName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90", interval: DateComponents(minute: 30)),
        .init(label: "45m", symbolName: "clock.arrow.trianglehead.2.counterclockwise.rotate.90", interval: DateComponents(minute: 45))
    ]
    
    
    @MainActor
    func runSliderOperation(localPage: Binding<[String : Date]>, hyperToggleEnabled: Bool, storeSelectedOption: Int, storeSelectedHyperModeOption: Int) {
        let mode = hyperToggleEnabled ? hyperModeOptions : frequencyOptions
        let selectedIndex = hyperToggleEnabled ? storeSelectedHyperModeOption : storeSelectedOption
        guard selectedIndex < mode.count else { return }
        let opt = mode[selectedIndex]
        let intervalTitle = dataSourceTitle
        
        Task {
            do {
                try await Task.sleep(nanoseconds: 500_000_000)
                startIntervalActivity(label: opt.label, title: intervalTitle)
                await updateIntervalActivity(label: opt.label, title: intervalTitle)
            } catch is CancellationError {
                return
            } catch {
                print("failed to update interval activity:", ErrorDesc.liveActivityError)
            }
        }
        sliderChangeTask(sliderOption: opt, localPage: localPage)
    }
    
    
    func scheduleTask(selectedOption: SliderView.SliderOption, pageID: String, basePerPage: Date?) async {
        guard !Task.isCancelled else { return }
        
        let sliderIsOff: Bool = selectedOption.label == "Off"
        let intervalSeconds: Int? = sliderIsOff ? nil : selectedOption.interval.totalSeconds
        
        let nextRunAt: Date? = sliderIsOff ? nil : Calendar.current.date(byAdding: selectedOption.interval, to: basePerPage ?? Date())
        let scheduleNotes: ScheduleNotesInterval = ScheduleNotesInterval(nextRunAt: nextRunAt, intervalSeconds: intervalSeconds, scheduleStatus: sliderIsOff ? "paused" : "active")
        
        do {
            try await supabase.updateDynamicNotesSchedulingInterval(schedule: scheduleNotes, pageID: pageID)
            
        } catch {
            print("failed to send schedule date interval:", ErrorDesc.intervalSchedulingError)
        }
    }
    
    
    @MainActor
    func sliderChangeTask(sliderOption: SliderView.SliderOption, localPage: Binding<[String : Date]>) {
        currentTask?.cancel()
        
        localPage.wrappedValue[dataSourceId] = Date()
        let basePerPage: Date = localPage.wrappedValue[dataSourceId]!
        let pageID: String = dataSourceId
        
        currentTask = Task {
            await scheduleTask(selectedOption: sliderOption, pageID: pageID, basePerPage: basePerPage)
        }
    }
    
    
    @discardableResult
    func updateNotesCluster(batchSize: Int) async -> Bool {
        do {
            try await supabase.updateNotesClusterCards(batchSize: batchSize, pageID: dataSourceId)
            return true
        } catch {
            print("failed to update notes cluster size", ErrorDesc.callsiteError, error)
            return false
        }
    }
    
    
    func updateNotesOrdering(ordering: NotesConfig.NotesOrder) async {
        do {
            try await supabase.updateNotesOrdering(ordering: ordering, pageID: dataSourceId)
        } catch {
            print("failed to update notes ordering", ErrorDesc.callsiteError, error)
        }
    }
    
    
    func updateRepeatNotesStatus(repeatEnabled: Bool) async  {
        do {
            try await supabase.updateRepeatNotesStatus(repeatEnabled: repeatEnabled, pageID: dataSourceId)
        } catch {
            print("failed to update repeat status", ErrorDesc.callsiteError, error)
        }
    }
    
    
    func applyMcpChanges(settings: RepGptNotesSettings, inboxID: String?, sentAt: String) async throws {
        let deliveryDate = try (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(sentAt))
            ?? Date.ISO8601FormatStyle().parse(sentAt)

        try await McpSettingsPath.shared.applySettingsPath(pageID: dataSourceId, sentAt: deliveryDate) {
            try await self.applyMcpSettings(settings: settings)
        }

        if let inboxID {
            try await SupabaseClientManager.updateMcpDeliveryStatus(pageID: [inboxID], sentAt: sentAt)
        }
    }

    private func applyMcpSettings(settings: RepGptNotesSettings) async throws {
        var intervalOption: Int?
        if let schedule = settings.schedule {
            guard let option = frequencyOptions.firstIndex(where: { $0.label != "Off" && $0.interval.totalSeconds == schedule.intervalSeconds }) else { throw ErrorDesc.intervalSchedulingError }
            intervalOption = option
        }

        var clusterOption: ClusterPickerView.ClusterPicker?
        if let batchSize = settings.batchSize {
            guard let option = ClusterPickerView.ClusterPicker.allCases.first(where: { $0.batchSize == batchSize }) else { throw ErrorDesc.configError }
            clusterOption = option
        }

        if let clusterOption {
            try await supabase.updateNotesClusterCards(batchSize: clusterOption.batchSize, pageID: dataSourceId)
            UserDefaults.standard.set(clusterOption.rawValue, forKey: "notesCluster_\(dataSourceId)")
        }

        if let ordering = settings.orderingMode {
            try await supabase.updateNotesOrdering(ordering: ordering, pageID: dataSourceId)
            UserDefaults.standard.set(ordering.rawValue, forKey: "notesOrder_\(dataSourceId)")
        }

        if let intervalOption {
            let selectedOption = frequencyOptions[intervalOption]
            let nextRunAt = Calendar.current.date(byAdding: selectedOption.interval, to: Date())
            let schedule = ScheduleNotesInterval(nextRunAt: nextRunAt, intervalSeconds: selectedOption.interval.totalSeconds, scheduleStatus: "active")
            
            try await supabase.updateDynamicNotesSchedulingInterval(schedule: schedule, pageID: dataSourceId)
            
            UserDefaults.standard.set(intervalOption, forKey: "intervalOption_\(dataSourceId)")
            UserDefaults.standard.set(false, forKey: "hypermodetoggle_\(dataSourceId)")
            
            startIntervalActivity(label: selectedOption.label, title: dataSourceTitle)
            await updateIntervalActivity(label: selectedOption.label, title: dataSourceTitle)
        }
    }
}
