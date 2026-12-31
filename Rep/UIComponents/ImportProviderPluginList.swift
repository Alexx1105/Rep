//
//  ImportProviderPluginList.swift
//  Rep
//
//  Created by alex haidar on 10/4/26.
//
import SwiftUI
import Foundation


struct PluginListCard: View {
    @ObservedObject private var coordinator = PluginCoordinator.shared
    let onImport: (PluginRegistry.PluginId) -> Void
    
    var body: some View {
        VStack {
            ZStack {
                ScrollView {
                    LazyVStack(spacing: 35) {
                        ForEach(PluginRegistry.pluginProviders.filter { coordinator.addedPluginId.contains($0.id) }, id: \.id) { providerTitle in
                            PluginListTab(provider: providerTitle, onImport: { onImport(providerTitle.id) })
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 110)
                    .padding(.bottom, 50)
                }
                
                VStack(spacing: 0) {
                    LinearGradient(
                        stops: [
                            .init(color: Color.mmBackground.opacity(0.75), location: 0.00),
                            .init(color: Color.mmBackground.opacity(0.40), location: 0.35),
                            .init(color: Color.mmBackground.opacity(0.15), location: 0.70),
                            .init(color: Color.mmBackground.opacity(0.00), location: 1.00)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 90)
                    
                    Spacer()
                    
                    LinearGradient(
                        stops: [
                            .init(color: Color.mmBackground.opacity(0.00), location: 0.00),
                            .init(color: Color.mmBackground.opacity(0.15), location: 0.30),
                            .init(color: Color.mmBackground.opacity(0.40), location: 0.65),
                            .init(color: Color.mmBackground.opacity(0.75), location: 1.00)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 80)
                }
                .allowsHitTesting(false)
                
                VStack(alignment: .leading) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Import Your Notes")
                                .foregroundStyle(Color.mmDark)
                                .fontWeight(.semibold)
                                .font(.system(size: 16))
                            
                            Text("Connect your favorite notes apps, then\ntap it to import your notes into Rep.")
                                .font(.system(size: 14))
                                .lineSpacing(1)
                                .fontWeight(.medium)
                                .opacity(0.50)
                                .padding(.trailing)
                        }
                        .padding(.top)
                        
                        Spacer()
                    }
                    Spacer()
                    
                    HStack(alignment: .bottom) {
                        Spacer()
                        NavigationLink(value: NavPathItem.pluginStore) {
                                HStack(spacing: 5) {
                                    Text("Add")
                                        .foregroundStyle(Color.white)
                                        .font(.system(size: 14))
                                        .fontWeight(.medium)
                                    
                                    Image(systemName: "plus")
                                        .foregroundStyle(Color.white)
                                        .font(.system(size: 14))
                                }.padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background {
                                    Capsule(style: .continuous)
                                    .fill(.clear)
                                    .glassEffect(.regular.tint(Color.blue).interactive(), in: Capsule(style: .continuous))
                                }
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 11)
                    }.padding(.bottom, 14)
                }
                .padding(.leading)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(0.9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.mmDark.opacity(0.16), lineWidth: 1)
            }
        }
        .padding(.horizontal)
    }
}


#Preview {
    PluginListCard(onImport: { _ in })
}
