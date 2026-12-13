//
//   newFeaturesPopover.swift
//  Rep
//
//  Created by alex haidar on 12/7/26.
//

import AVFoundation
import SwiftUI
import UIKit


struct newFeatureSheet: View  {
    @State private var isPresented = false
    @AppStorage("hasSeenWhatsNewMCP") private var hasSeenWhatsNew = false
    
    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .task {
                if !hasSeenWhatsNew {
                    isPresented = true
                }
            }
            .sheet(isPresented: $isPresented) {
                VStack {
                    HStack {
                        Text("Whats new in Rep  🎉")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.mmDark)
                            .padding(.vertical)
                        
                        Spacer()
                        
                        Button {
                            isPresented = false
                        } label: {
                            ZStack {
                                Circle().fill(Color.clear).glassEffect(.regular)
                                    .frame(width: 35, height: 35)
                                
                                Image(systemName: "xmark")
                                    .foregroundStyle(Color.mmDark)
                                    .font(.system(size: 16))
                            }
                        }
                        .accessibilityLabel("Close")
                    }.padding(.horizontal)
                        .padding(.vertical, 2)
                    
                    Group {
                        if let url = Bundle.main.url(forResource: "Rep-MCP-Demo-4K-Upscaled", withExtension: "mp4") {
                            LoopingDemoVideo(url: url)
                                .clipShape(RoundedRectangle(cornerRadius: 50, style: .continuous))
                                .ignoresSafeArea()
                                .accessibilityLabel("Rep MCP demo")
                        } else {
                            ContentUnavailableView("Demo video unavailable", systemImage: "video.slash")
                        }
                    }
                    .presentationDetents([.fraction(0.7)])
                    .presentationCornerRadius(28)
                    .presentationDragIndicator(.hidden)
                }
                .onAppear {
                    hasSeenWhatsNew = true
                }
            }
    }
}

private struct LoopingDemoVideo: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerView {
        PlayerView(url: url)
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    final class PlayerView: UIView {
        private let player: AVQueuePlayer
        private let looper: AVPlayerLooper

        override class var layerClass: AnyClass { AVPlayerLayer.self }

        init(url: URL) {
            let player = AVQueuePlayer()
            self.player = player
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            super.init(frame: .zero)

            backgroundColor = .black
            clipsToBounds = true
            player.isMuted = true
            if let playerLayer = layer as? AVPlayerLayer {
                playerLayer.player = player
                playerLayer.videoGravity = .resizeAspectFill
            }
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                player.pause()
            } else {
                player.play()
            }
        }
    }
}


#Preview {
    newFeatureSheet()
}
