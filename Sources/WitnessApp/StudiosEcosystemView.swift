// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AppKit
import AVDCore

struct StudiosEcosystemView: View {
    @ObservedObject var vm: AppViewModel
    @State private var selectedCategory: StudioCategory? = nil
    @State private var searchText: String = ""
    @State private var selectedStudioId: String? = "creative"
    
    var filteredStudios: [StudioManifest] {
        vm.studios.filter { studio in
            let matchesCategory = selectedCategory == nil || studio.category == selectedCategory
            let matchesSearch = searchText.isEmpty ||
                studio.name.localizedCaseInsensitiveContains(searchText) ||
                studio.description.localizedCaseInsensitiveContains(searchText)
            return matchesCategory && matchesSearch
        }
    }
    
    var selectedStudio: StudioManifest? {
        vm.studios.first { $0.id == selectedStudioId } ?? vm.studios.first
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().background(WitnessTheme.borderSubtle)
            
            HSplitView {
                // Studios Catalog List
                VStack(spacing: 0) {
                    categoryFilterBar
                    Divider().background(WitnessTheme.borderSubtle)
                    
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(filteredStudios) { studio in
                                studioListRow(studio)
                            }
                        }
                        .padding(12)
                    }
                }
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 380)
                .background(WitnessTheme.bgDeep)
                
                // Studio Inspector Detail Pane
                if let studio = selectedStudio {
                    studioDetailView(studio)
                        .frame(minWidth: 400)
                        .background(WitnessTheme.bgSurface)
                }
            }
        }
        .background(WitnessTheme.bgDeep)
    }
    
    // MARK: - Header Bar
    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Studios & Extensions")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text("\(vm.studios.count) production engines registered in unified catalog")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            
            Spacer()
            
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(WitnessTheme.textMuted)
                    .font(.system(size: 11))
                TextField("Search studios...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(width: 180)
            .background(WitnessTheme.bgDeep)
            .cornerRadius(6)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    // MARK: - Category Filter Bar
    private var categoryFilterBar: some View {
        HStack(spacing: 4) {
            filterPill(title: "All", isSelected: selectedCategory == nil) {
                selectedCategory = nil
            }
            ForEach(StudioCategory.allCases, id: \.self) { cat in
                filterPill(title: cat.rawValue, isSelected: selectedCategory == cat) {
                    selectedCategory = cat
                }
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(WitnessTheme.bgSurface.opacity(0.5))
    }
    
    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(isSelected ? WitnessTheme.cyanAccent.opacity(0.12) : Color.clear)
                .foregroundColor(isSelected ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Studio List Row
    private func studioListRow(_ studio: StudioManifest) -> some View {
        let isSelected = selectedStudioId == studio.id
        return Button(action: { selectedStudioId = studio.id }) {
            HStack(spacing: 10) {
                Image(systemName: studio.iconName)
                    .font(.system(size: 14))
                    .foregroundColor(isSelected ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(WitnessTheme.bgElevated)
                    .cornerRadius(4)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(studio.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    Text(studio.category.rawValue)
                        .font(.system(size: 10))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                
                Spacer()
                
                Circle()
                    .fill(studio.status == .ready ? WitnessTheme.emeraldSignal : WitnessTheme.amberAccent)
                    .frame(width: 6, height: 6)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isSelected ? WitnessTheme.bgElevated : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Studio Detail View
    private func studioDetailView(_ studio: StudioManifest) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    Image(systemName: studio.iconName)
                        .font(.system(size: 20))
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .frame(width: 40, height: 40)
                        .background(WitnessTheme.bgDeep)
                        .cornerRadius(8)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(studio.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(WitnessTheme.textPrimary)
                        Text("Version \(studio.version) • \(studio.category.rawValue)")
                            .font(.system(size: 11))
                            .foregroundColor(WitnessTheme.textMuted)
                    }
                    
                    Spacer()
                }
                
                Text(studio.description)
                    .font(.system(size: 12.5))
                    .foregroundColor(WitnessTheme.textSecondary)
                    .lineSpacing(3)
                
                Divider().background(WitnessTheme.borderSubtle)
                
                // Capabilities List
                VStack(alignment: .leading, spacing: 8) {
                    Text("CAPABILITIES")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    ForEach(studio.capabilities, id: \.self) { cap in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(WitnessTheme.emeraldSignal)
                            Text(cap)
                                .font(.system(size: 12))
                                .foregroundColor(WitnessTheme.textPrimary)
                        }
                    }
                }
                
                Divider().background(WitnessTheme.borderSubtle)
                
                // Tool Dependencies
                VStack(alignment: .leading, spacing: 8) {
                    Text("REGISTERED DEPENDENCIES")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    ForEach(studio.requiredTools, id: \.self) { tool in
                        Text(tool)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(WitnessTheme.textSecondary)
                    }
                }
            }
            .padding(24)
        }
    }
}
