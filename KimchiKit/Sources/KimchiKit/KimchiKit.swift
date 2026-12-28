import ActivityKit
import Foundation

public enum InlineMarkdown {
    public static func parse(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}


private enum DynamicRepError: Error {
    case activitiesDisabled
}

@available(iOS 17.0, *)
public struct DynamicRepAttributes: ActivityAttributes {
    
    public struct ContentState: Codable, Hashable {
        public var plainText: String
        public var userContentPage: [String]
        
        enum CodingKeys: String, CodingKey {
            case plainText = "plain_text"
            case userContentPage
        }
        
        public init(plainText: String, userContentPage: [String]) {
            self.plainText = plainText
            self.userContentPage = userContentPage
        }
    }
    
    public var activityID: String   ///future use (maybe)
    
    public init(activityID: String) {
        self.activityID = activityID
    }

    /// rep_apns-dev emits pageID-cycle-cursor-card, with three numeric suffixes.
    public var notesPageID: String? {
        let parts = activityID.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count > 3,
              parts.suffix(3).allSatisfy({ Int($0).map { $0 >= 0 } == true }) else { return nil }
        let pageID = parts.dropLast(3).joined(separator: "-")
        return pageID.isEmpty ? nil : pageID
    }

    public var notesSettingsURL: URL? {
        guard let pageID = notesPageID else { return nil }
        var components = URLComponents()
        components.scheme = "MuscleMemory.KimchiLabs.com"
        components.host = "dynamic-notes"
        components.path = "/settings"
        components.queryItems = [URLQueryItem(name: "pageID", value: pageID)]
        return components.url
    }
}

public enum AnkiLiveActivityMedia {
    public static let thumbnailHeight: CGFloat = 64

    public static func directory(for pageID: String) -> URL? {
        guard pageID.hasPrefix("anki:"), UUID(uuidString: String(pageID.dropFirst(5))) != nil else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.KimchiContainer")?
            .appendingPathComponent("AnkiLiveActivityMedia", isDirectory: true)
            .appendingPathComponent(pageID, isDirectory: true)
    }
}


@available(iOS 18.0, *)
public struct IntervalLiveActivityAttributes: ActivityAttributes {
    
    public struct ContentState: Codable, Hashable {
        public var plainText: String
        public var selectedInterval: String
        
        public init(plainText: String, selectedInterval: String) {
            self.plainText = plainText
            self.selectedInterval = selectedInterval
        }
    }
    
    public init() {}
}


@available(iOS 18.0, *)
public struct TranscriptionLiveActivityAttributes: ActivityAttributes {
    
    public struct ContentState: Codable, Hashable {
        public var isRecording: Bool
        public var isPaused: Bool
        
        public var audioLevel: CGFloat
        public var startedAt: Date
        
        public init(isRecording: Bool, isPaused: Bool, audioLevel: CGFloat, startedAt: Date) {
            self.isRecording = isRecording
            self.isPaused = isPaused
            self.audioLevel = audioLevel
            self.startedAt = startedAt
        }
    }
    public init() {}
}



@available(iOS 18.0, *)
public actor IntervalLiveActivityUpdateManager {
    public static let shared = IntervalLiveActivityUpdateManager()
    
    nonisolated(unsafe) ///manually syncronize to prevent data race
    private var activity: Activity<IntervalLiveActivityAttributes>?
    
    public func setActivity(activity: Activity<IntervalLiveActivityAttributes>) {
        self.activity = activity
    }
    
    
    public func update(label: String, title: String) async {
        guard let activity else { return }
        
        let state = IntervalLiveActivityAttributes.ContentState(plainText: title, selectedInterval: label)
        await activity.update(ActivityContent(state: state, staleDate: nil, relevanceScore: 1.0), alertConfiguration: .init(title: "", body: "", sound: .default))
        
        print("Live Activity updated ✅: \(label)")
    }
}


@available(iOS 18.0, *)
public actor TranscriptionLiveActivityManager {
    public static let shared = TranscriptionLiveActivityManager()
    
    nonisolated(unsafe)
    private var activity: Activity<TranscriptionLiveActivityAttributes>?
    
    public func setActivity(activity: Activity<TranscriptionLiveActivityAttributes>) {
        self.activity = activity
    }
    
    public func update(isRecording: Bool, isPaused: Bool, audioLevel: CGFloat, startedAt: Date) async throws {
        guard let activity else {
            print("transcription Live Activity update skipped: no registered activity")
            return
        }
        
        let state = TranscriptionLiveActivityAttributes.ContentState(isRecording: isRecording, isPaused: isPaused, audioLevel: audioLevel, startedAt: startedAt)
        await activity.update(ActivityContent(state: state, staleDate: nil, relevanceScore: 1.0), alertConfiguration: nil)
    }
}


@available(iOS 18.0, *)
public func startIntervalActivity(label: String, title: String) {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    
    Task {
        do {
            let attributes = IntervalLiveActivityAttributes()
            let state = IntervalLiveActivityAttributes.ContentState(plainText: title, selectedInterval: label)
            
            let activity = try Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil, relevanceScore: 1.0), pushType: nil, style: .transient)
            
            await IntervalLiveActivityUpdateManager.shared.setActivity(activity: activity)
            print("Live Activity started 🔄")
            
            try await Task.sleep(for: .seconds(7))
            for activity in Activity<IntervalLiveActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .default)
                print("activity ended")
            }
            
        } catch {
            print("Failed to start Live Activity ❌:", error.localizedDescription)
        }
    }
}


@available(iOS 18.0, *)
public func updateIntervalActivity(label: String, title: String) async {
    await IntervalLiveActivityUpdateManager.shared.update(label: label, title: title)
}



@available(iOS 18.0, *)
public func debugStartIntervalLiveActivity() {          ///for manaully debugging/changing UI
    startIntervalActivity(label: "10m", title: "Debug Mode 🧪")
}



@available(iOS 18.0, *)
public func startTranscriptionLiveActivity(isRecording: Bool, isPaused: Bool, audioLevel: CGFloat, startedAt: Date) async throws {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

    let attributes = TranscriptionLiveActivityAttributes()
    let state = TranscriptionLiveActivityAttributes.ContentState(isRecording: isRecording, isPaused: isPaused, audioLevel: audioLevel, startedAt: startedAt)
    
    let activity = try Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil, relevanceScore: 1.0), pushType: nil, style: .standard)
    
    await TranscriptionLiveActivityManager.shared.setActivity(activity: activity)
    print("Live Activity started 🔄")
}


@available(iOS 18.0, *)
public func updateTranscriptionLiveActivity(isRecording: Bool, isPaused: Bool, audioLevel: CGFloat, startedAt: Date) async throws {
    do {
        try await TranscriptionLiveActivityManager.shared.update(isRecording: isRecording, isPaused: isPaused, audioLevel: audioLevel, startedAt: startedAt)
        print("successfully updated transcription live activity")
    } catch {
        print("error updting transcription live activity", error.localizedDescription)
    }
}



@available(iOS 18.0, *)
public func debugTranscriptionLiveActivity() {          ///for manaully debugging/changing UI
    startIntervalActivity(label: "10m", title: "Debug Mode 🧪")
}

