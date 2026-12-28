//
//  TranscriptionLiveActivity.swift
//  Rep
//
//  Created by alex haidar on 6/27/26.
//
import ActivityKit
import WidgetKit
import KimchiKit
import SwiftUI



struct TranscriptionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TranscriptionLiveActivityAttributes.self) { context in
            VStack {
                HStack(alignment: .center, spacing: 15) {
                    Image("repMini")
                        .resizable()
                        .frame(width: 30, height: 30)
                    
                    Spacer()
                    
                    LiveActivityWaveformExpanded(audioLevel: context.state.audioLevel, isRecording: context.state.isRecording, isPaused: context.state.isPaused)
                    
                    Rectangle()
                        .frame(maxWidth: 100, maxHeight: 47.5)
                        .foregroundStyle(Color.red).opacity(0.2)
                        .clipShape(RoundedRectangle(cornerRadius: 17.5))
                        .padding(1)
                        .padding(.leading)
                    
                        .overlay {
                            HStack {
                                Spacer(minLength: 47)
                                Text(
                                    timerInterval: context.state.startedAt...context.state.startedAt.addingTimeInterval(8 * 60 * 60),
                                    countsDown: false,
                                    showsHours: true
                                )
                                    .font(Font.system(size: 14))
                                    .fontDesign(.monospaced)
                                    .fontWeight(.regular)
                                    .foregroundStyle(Color.red)
                                
                            }.frame(maxWidth: .infinity)
                        }
                }.padding(.horizontal)
            }.activityBackgroundTint(Color.black)
            
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    LiveActivityWaveformExpanded(audioLevel: context.state.audioLevel, isRecording: context.state.isRecording, isPaused: context.state.isPaused)
                }
                
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .center) {
                        
                        Spacer(minLength: 2)
                        Rectangle()
                            .frame(maxWidth: .infinity, maxHeight: 47.5)
                            .foregroundStyle(Color.red).opacity(0.2)
                            .clipShape(RoundedRectangle(cornerRadius: 17.5))
                            .padding(1)
                        
                        
                            .overlay {
                                HStack {
                                    Spacer(minLength: 10)
                                    Text(context.state.startedAt, style: .timer).font(Font.system(size: 14))
                                        .fontDesign(.monospaced)
                                        .fontWeight(.regular)
                                        .foregroundStyle(Color.red)
                                    
                                }.frame(maxWidth: .infinity)
                                    .padding(.leading)
                            }
                        
                    }.padding(.leading)
                    
                }
                
            } compactLeading: {
                HStack {
                    Image("appicon")
                        .resizable()
                        .renderingMode(.original)
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                }
                
            } compactTrailing: {
                HStack(spacing: 1) {
                    LiveActivityWaveformMinimal(audioLevel: context.state.audioLevel, isRecording: context.state.isRecording, isPaused: context.state.isPaused)
                }
                
                
            } minimal: {
                Image(systemName: "microphone.circle").opacity(0.8)
                
            }.keylineTint(Color.white)
        }
    }
}


@available(iOS 18.0, *)
private extension TranscriptionLiveActivityAttributes.ContentState {
    static var recordingPreview: Self {
        Self(isRecording: true, isPaused: false, audioLevel: 0.65, startedAt: Date().addingTimeInterval(-125))
    }

    static var longRecordingPreview: Self {
        Self(isRecording: true, isPaused: false, audioLevel: 0.65, startedAt: Date().addingTimeInterval(-3725))
    }

    static var pausedPreview: Self {
        Self(isRecording: true, isPaused: true, audioLevel: 0.0, startedAt: Date().addingTimeInterval(-125))
    }
}

@available(iOS 18.0, *)
#Preview("Lock Screen", as: .content, using: TranscriptionLiveActivityAttributes()) {
    TranscriptionLiveActivity()
} contentStates: {
    TranscriptionLiveActivityAttributes.ContentState.recordingPreview
    TranscriptionLiveActivityAttributes.ContentState.longRecordingPreview
}

@available(iOS 18.0, *)
#Preview("Dynamic Island Expanded", as: .dynamicIsland(.expanded), using: TranscriptionLiveActivityAttributes()) {
    TranscriptionLiveActivity()
} contentStates: {
    TranscriptionLiveActivityAttributes.ContentState.recordingPreview
    TranscriptionLiveActivityAttributes.ContentState.longRecordingPreview
    TranscriptionLiveActivityAttributes.ContentState.pausedPreview
}

@available(iOS 18.0, *)
#Preview("Dynamic Island Compact", as: .dynamicIsland(.compact), using: TranscriptionLiveActivityAttributes()) {
    TranscriptionLiveActivity()
} contentStates: {
    TranscriptionLiveActivityAttributes.ContentState.recordingPreview
    TranscriptionLiveActivityAttributes.ContentState.pausedPreview
}

@available(iOS 18.0, *)
#Preview("Dynamic Island Minimal", as: .dynamicIsland(.minimal), using: TranscriptionLiveActivityAttributes()) {
    TranscriptionLiveActivity()
} contentStates: {
    TranscriptionLiveActivityAttributes.ContentState.recordingPreview
}
