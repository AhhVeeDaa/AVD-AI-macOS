// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AppKit
import AVDCore

struct AssetLibraryView: View {
    @ObservedObject var vm: AppViewModel
    @State private var selectedType: AssetType? = nil
    @State private var searchText: String = ""
    
    var filteredAssets: [UnifiedAsset] {
        vm.assets.filter { asset in
            let matchesType = selectedType == nil || asset.type == selectedType
            let matchesSearch = searchText.isEmpty ||
                asset.name.localizedCaseInsensitiveContains(searchText) ||
                asset.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
            return matchesType && matchesSearch
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().background(WitnessTheme.borderSubtle)
            
            VStack(spacing: 16) {
                filterBar
                
                if filteredAssets.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280, maximum: 360), spacing: 16)], spacing: 16) {
                            ForEach(filteredAssets) { asset in
                                assetCard(asset)
                            }
                        }
                        .padding(20)
                    }
                }
            }
        }
        .background(WitnessTheme.bgDeep)
    }
    
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill.badge.gearshape")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(WitnessTheme.cyanAccent)
                    
                    Text("Unified Asset Library")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    
                    Text("\(vm.assets.count) ASSETS")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WitnessTheme.bgElevated)
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .cornerRadius(4)
                }
                
                Text("Cross-Studio Production Deliverables • Master Cuts, Projects, Audio & Stems")
                    .font(.system(size: 11.5))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            
            Spacer()
            
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(WitnessTheme.textMuted)
                    .font(.system(size: 11))
                
                TextField("Search assets...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(width: 180)
            .background(WitnessTheme.bgElevated)
            .cornerRadius(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
        }
        .padding(20)
        .background(WitnessTheme.bgDeep)
    }
    
    private var filterBar: some View {
        HStack(spacing: 8) {
            filterButton(title: "All (\(vm.assets.count))", isSelected: selectedType == nil) {
                selectedType = nil
            }
            
            ForEach(AssetType.allCases, id: \.self) { type in
                let count = vm.assets.filter { $0.type == type }.count
                if count > 0 {
                    filterButton(title: "\(type.rawValue) (\(count))", isSelected: selectedType == type) {
                        selectedType = type
                    }
                }
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }
    
    private func filterButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isSelected ? WitnessTheme.cyanAccent.opacity(0.18) : WitnessTheme.bgSurface)
                .foregroundColor(isSelected ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(isSelected ? WitnessTheme.cyanAccent.opacity(0.5) : WitnessTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
    
    private func assetCard(_ asset: UnifiedAsset) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(WitnessTheme.bgElevated)
                        .frame(width: 36, height: 36)
                    
                    Image(systemName: iconForAssetType(asset.type))
                        .font(.system(size: 16))
                        .foregroundColor(WitnessTheme.cyanAccent)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(asset.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(WitnessTheme.textPrimary)
                        .lineLimit(1)
                    
                    Text("\(asset.type.rawValue) • \(asset.studioId.capitalized) Studio")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                
                Spacer()
            }
            
            Text(asset.filePath)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(WitnessTheme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            
            // Metadata chips
            HStack(spacing: 6) {
                ForEach(Array(asset.metadata.prefix(2)), id: \.key) { k, v in
                    Text("\(k): \(v)")
                        .font(.system(size: 9, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WitnessTheme.bgDeep)
                        .foregroundColor(WitnessTheme.textMuted)
                        .cornerRadius(4)
                }
            }
            
            // Action button
            HStack {
                Button(action: {
                    let url = URL(fileURLWithPath: asset.filePath)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                        Text("Reveal in Finder")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(WitnessTheme.cyanAccent)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                if asset.type == .video || asset.type == .audio {
                    Button(action: {
                        let url = URL(fileURLWithPath: asset.filePath)
                        NSWorkspace.shared.open(url)
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "play.circle.fill")
                            Text("Play")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(WitnessTheme.emeraldSignal)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
        .padding(14)
        .background(WitnessTheme.bgSurface)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
    }
    
    private func iconForAssetType(_ type: AssetType) -> String {
        switch type {
        case .video: return "film"
        case .audio: return "waveform"
        case .image: return "photo"
        case .document: return "doc.text.fill"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .project: return "square.stack.3d.up.fill"
        case .data: return "cylinder.split.1x2"
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 60)
            Image(systemName: "tray.fill")
                .font(.system(size: 32))
                .foregroundColor(WitnessTheme.textMuted)
            Text("No assets in library")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(WitnessTheme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
