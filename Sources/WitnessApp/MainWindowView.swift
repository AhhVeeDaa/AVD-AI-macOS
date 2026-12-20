// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore

struct MainWindowView: View {
    @ObservedObject var vm: AppViewModel
    @State private var selectedTab: NavigationTab = .chat
    @AppStorage("witness_has_completed_onboarding_v170") private var hasCompletedOnboarding: Bool = false
    @State private var showOnboardingSheet: Bool = false
    
    // MARK: - Refined 3-Tier Navigation Hierarchy
    enum NavigationTab: String, CaseIterable, Identifiable {
        // Intelligence
        case chat = "Conversation"
        case constant = "Constant Computing"
        case activity = "Activity Centre"
        case diagnostics = "Diagnostics"
        
        // Workspaces
        case studios = "Studios"
        case studio = "Film Studio"
        case assets = "Asset Library"
        
        // Infrastructure
        case capabilities = "Capabilities"
        case externalModels = "External Intelligence"
        case memory = "Memory Vault"
        case permissions = "Permissions"
        case settings = "Settings"
        
        var id: String { rawValue }
        
        var icon: String {
            switch self {
            case .chat: return "bubble.left.and.bubble.right"
            case .constant: return "infinity"
            case .activity: return "chart.bar.doc.horizontal"
            case .diagnostics: return "stethoscope"
            case .studios: return "square.grid.2x2"
            case .studio: return "film"
            case .assets: return "folder"
            case .capabilities: return "wrench.and.screwdriver"
            case .externalModels: return "bolt.horizontal"
            case .memory: return "externaldrive"
            case .permissions: return "lock.shield"
            case .settings: return "gearshape"
            }
        }
    }
    
    var body: some View {
        Group {
            if vm.activeInteractionMode == .presence {
                PresenceView(vm: vm)
            } else {
                NavigationSplitView {
                    sidebarContent
                        .navigationSplitViewColumnWidth(min: 240, ideal: 260, max: 300)
                } detail: {
                    detailContent
                }
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        .background(WitnessTheme.bgDeep)
        .sheet(isPresented: $showOnboardingSheet) {
            OnboardingView(vm: vm, isPresented: $showOnboardingSheet)
        }
        .onAppear {
            if !hasCompletedOnboarding {
                showOnboardingSheet = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("WitnessReopenOnboarding"))) { _ in
            showOnboardingSheet = true
        }
    }
    
    // MARK: - Native macOS Sidebar
    private var sidebarContent: some View {
        VStack(spacing: 0) {
            // App Header Bar
            HStack(spacing: 10) {
                WitnessKanjiMark(size: 20, glowColor: WitnessTheme.cyanAccent)
                
                VStack(alignment: .leading, spacing: 1) {
                    Text("Witness")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    Text("v1.7.1")
                        .font(.system(size: 10))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                
                Spacer()
                
                // Presence Orb Launcher (Cmd+P)
                Button(action: { vm.activeInteractionMode = .presence }) {
                    Image(systemName: "waveform")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(WitnessTheme.textSecondary)
                        .padding(5)
                        .background(WitnessTheme.bgElevated)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Switch to Presence Mode (Cmd+P)")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Primary Grouped Navigation
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Intelligence Group
                    navigationGroup(title: "Intelligence", tabs: [.chat, .constant, .activity, .diagnostics])
                    
                    // Workspaces Group
                    navigationGroup(title: "Workspaces", tabs: [.studios, .studio, .assets])
                    
                    // Infrastructure Group
                    navigationGroup(title: "Infrastructure", tabs: [.capabilities, .externalModels, .memory, .permissions, .settings])
                    
                    Divider()
                        .background(WitnessTheme.borderSubtle)
                        .padding(.vertical, 4)
                    
                    // Sessions Header & List
                    sessionsListSection
                }
                .padding(.horizontal, 10)
                .padding(.top, 12)
            }
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Bottom Status Footprint
            HStack(spacing: 8) {
                Circle()
                    .fill(vm.isConnected ? WitnessTheme.emeraldSignal : WitnessTheme.amberAccent)
                    .frame(width: 7, height: 7)
                
                Text(vm.modelName)
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textSecondary)
                    .lineLimit(1)
                
                Spacer()
                
                Text(vm.permissionTier.rawValue)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(WitnessTheme.bgElevated)
                    .foregroundColor(WitnessTheme.cyanAccent)
                    .cornerRadius(4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(WitnessTheme.bgSidebar)
        }
        .background(WitnessTheme.bgSidebar)
    }
    
    // MARK: - Navigation Group Helper
    private func navigationGroup(title: String, tabs: [NavigationTab]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(WitnessTheme.textMuted)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
            
            ForEach(tabs) { tab in
                Button(action: { selectedTab = tab }) {
                    HStack(spacing: 10) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 12))
                            .frame(width: 16)
                            .foregroundColor(selectedTab == tab ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                        
                        Text(tab.rawValue)
                            .font(.system(size: 12, weight: selectedTab == tab ? .semibold : .regular))
                            .foregroundColor(selectedTab == tab ? WitnessTheme.textPrimary : WitnessTheme.textSecondary)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(selectedTab == tab ? WitnessTheme.cyanAccent.opacity(0.12) : Color.clear)
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }
        }
    }
    
    // MARK: - Sessions List Section
    private var sessionsListSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Conversations")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(WitnessTheme.textMuted)
                
                Spacer()
                
                Button(action: {
                    selectedTab = .chat
                    vm.createNewSession()
                }) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(WitnessTheme.textSecondary)
                        .padding(3)
                        .background(WitnessTheme.bgElevated)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            
            LazyVStack(spacing: 2) {
                ForEach(vm.sessions.prefix(8)) { session in
                    let isSelected = vm.activeSession?.id == session.id && selectedTab == .chat
                    Button(action: {
                        selectedTab = .chat
                        vm.selectSession(session)
                    }) {
                        HStack(spacing: 8) {
                            Text(session.title)
                                .font(.system(size: 11.5))
                                .lineLimit(1)
                                .foregroundColor(isSelected ? WitnessTheme.textPrimary : WitnessTheme.textSecondary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(isSelected ? WitnessTheme.bgElevated : Color.clear)
                        .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
    
    // MARK: - Detail Content Switcher
    @ViewBuilder
    private var detailContent: some View {
        switch selectedTab {
        case .chat:
            ConversationDetailView(vm: vm)
        case .constant:
            ConstantComputingView(vm: vm)
        case .activity:
            TaskActivityCenterView(vm: vm)
        case .diagnostics:
            DiagnosticsView(vm: vm)
        case .studios:
            StudiosEcosystemView(vm: vm)
        case .studio:
            CreativeStudioView(vm: vm)
        case .assets:
            AssetLibraryView(vm: vm)
        case .capabilities:
            CapabilitiesView(vm: vm)
        case .externalModels:
            ExternalModelInterfaceView(vm: vm)
        case .memory:
            MemoryManagerView(vm: vm)
        case .permissions:
            PermissionsView(vm: vm)
        case .settings:
            SettingsView(vm: vm)
        }
    }
}
