import SwiftUI


struct LiveActivityWaveformExpanded: View {
    let audioLevel: Double
    let isRecording: Bool
    let isPaused: Bool
    
    private let multipliers: [Double] = [0.18, 0.65, 0.75, 1.08, 1.12, 1.08, 0.75, 0.65, 0.18]
    
    var body: some View {
        let isActive = isRecording && !isPaused
        let level = min(max(audioLevel, 0.12), 1.0)
        let curve = isActive ? 0.25 + (level * 0.75) : 0.0

        HStack(alignment: .center, spacing: 3) {
            ForEach(0..<9, id: \.self) { index in
                let idleHeight = 21.0
                let height = isActive ? idleHeight + multipliers[index] * 24.0 * curve : idleHeight

                Capsule()
                    .frame(width: 10, height: height)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(height: 42, alignment: .center)
        .animation(.easeInOut(duration: 0.2), value: audioLevel)
    }
}


struct LiveActivityWaveformMinimal: View {
    let audioLevel: Double
    let isRecording: Bool
    let isPaused: Bool
    
    private let multipliers: [Double] = [0.15, 0.55, 0.95, 0.35, 0.75]
    
    var body: some View {
        let isActive = isRecording && !isPaused
        let level = min(max(audioLevel, 0.12), 1.0)
        let curve = isActive ? 0.25 + (level * 0.75) : 0.0
        
        HStack(alignment: .center, spacing: 1) {
            ForEach(0..<5, id: \.self) { index in
                let idleHeight = 4.0
                let height = isActive ? idleHeight + multipliers[index] * 24.0 * curve : idleHeight
                
                Capsule()
                    .frame(width: 2, height: height)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: audioLevel)
    }
}
