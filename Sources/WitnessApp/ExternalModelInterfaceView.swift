// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore

struct ExternalModelInterfaceView: View {
    @ObservedObject var vm: AppViewModel
    
    @State private var showAddSheet: Bool = false
    @State private var selectedProviderId: String? = nil
    
    // Add Connection Form Fields
    @State private var newName: String = ""
    @State private var newType: ToolSourceType = .api
    @State private var newEndpoint: String = "https://api.openai.com/v1/chat/completions"
    @State private var newModel: String = "gpt-4o"
    @State private var newSecretKey: String = ""
    @State private var newPermissionProfile: DelegationPermissionProfile = .manual
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            headerBar
            Divider().background(WitnessTheme.borderSubtle)
            
            HSplitView {
                // Provider Catalog List
                VStack(spacing: 0) {
                    catalogToolbar
                    Divider().background(WitnessTheme.borderSubtle)
                    
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(vm.externalProviders) { p in
                                providerRow(p)
                            }
                        }
                        .padding(12)
                    }
                }
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 380)
                .background(WitnessTheme.bgDeep)
                
                // Provider Detail & Delegation Inspector
                if let p = vm.externalProviders.first(where: { $0.id == selectedProviderId }) ?? vm.externalProviders.first {
                    providerDetailView(p)
                        .frame(minWidth: 420)
                        .background(WitnessTheme.bgSurface)
                } else {
                    emptyProviderView
                }
            }
        }
        .background(WitnessTheme.bgDeep)
        .sheet(isPresented: $showAddSheet) {
            addProviderSheet
        }
        .onAppear {
            if selectedProviderId == nil {
                selectedProviderId = vm.externalProviders.first?.id
            }
        }
    }
    
    // MARK: - Header Bar
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("External Model Interface")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    
                    Text("SECURE DELEGATION BRIDGE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WitnessTheme.cyanAccent.opacity(0.12))
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .cornerRadius(4)
                }
                Text("Connect intelligence, execution and specialist capabilities without yielding command authority.")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            
            Spacer()
            
            Button(action: { showAddSheet = true }) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                    Text("Add Connection")
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(WitnessTheme.cyanAccent)
                .foregroundColor(WitnessTheme.bgDeep)
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    // MARK: - Catalog Toolbar
    private var catalogToolbar: some View {
        HStack {
            Text("CONNECTED PROVIDERS (\(vm.externalProviders.count))")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(WitnessTheme.textMuted)
            Spacer()
            Button(action: { vm.refreshExternalProviders() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10))
                    .foregroundColor(WitnessTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(WitnessTheme.bgSurface.opacity(0.5))
    }
    
    // MARK: - Provider Row
    private func providerRow(_ p: ExternalModelProvider) -> some View {
        let isSelected = selectedProviderId == p.id
        return Button(action: { selectedProviderId = p.id }) {
            HStack(spacing: 10) {
                Image(systemName: p.connectionType == .mcp ? "network" : (p.connectionType == .cli ? "terminal" : "bolt.horizontal.fill"))
                    .font(.system(size: 12))
                    .foregroundColor(isSelected ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(WitnessTheme.bgElevated)
                    .cornerRadius(4)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    Text("\(p.connectionType.rawValue) • \(p.selectedModel.isEmpty ? "Direct" : p.selectedModel)")
                        .font(.system(size: 10))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                
                Spacer()
                
                Circle()
                    .fill(p.isEnabled ? WitnessTheme.emeraldSignal : WitnessTheme.amberAccent)
                    .frame(width: 6, height: 6)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isSelected ? WitnessTheme.bgElevated : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Provider Detail View
    private func providerDetailView(_ p: ExternalModelProvider) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Title & Connection Status
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(WitnessTheme.textPrimary)
                        Text("Protocol: \(p.connectionType.rawValue) • Permission: \(p.permissionProfile.rawValue)")
                            .font(.system(size: 11))
                            .foregroundColor(WitnessTheme.textMuted)
                    }
                    Spacer()
                    
                    Button("Remove Connection", role: .destructive) {
                        vm.removeExternalProvider(id: p.id)
                    }
                    .font(.system(size: 11))
                }
                
                Divider().background(WitnessTheme.borderSubtle)
                
                // Endpoint Details
                VStack(alignment: .leading, spacing: 10) {
                    Text("CONNECTION CONFIGURATION")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    configField(label: "Endpoint URL", value: p.endpointURL)
                    configField(label: "Target Model", value: p.selectedModel.isEmpty ? "(Default / Unspecified)" : p.selectedModel)
                    configField(label: "Credential Storage", value: p.credentialKey.isEmpty ? "None required (Public or Local)" : "Encrypted in macOS Keychain (`\(p.credentialKey)`)")
                    configField(label: "Status & Diagnostics", value: p.healthStatus)
                }
                
                Divider().background(WitnessTheme.borderSubtle)
                
                // Governance & Security Rules
                VStack(alignment: .leading, spacing: 10) {
                    Text("SECURE DELEGATION GOVERNANCE")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    HStack(spacing: 12) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 20))
                            .foregroundColor(WitnessTheme.cyanAccent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Context Minimisation Policy Enforced")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(WitnessTheme.textPrimary)
                            Text("Witness only transmits minimal task parameters. Entire memory archives and private files are never shared with external endpoints.")
                                .font(.system(size: 11))
                                .foregroundColor(WitnessTheme.textSecondary)
                        }
                    }
                    .padding(12)
                    .background(WitnessTheme.bgDeep)
                    .cornerRadius(8)
                }
                
                Divider().background(WitnessTheme.borderSubtle)
                
                // Delegation Audit Log Section
                VStack(alignment: .leading, spacing: 10) {
                    Text("RECENT DELEGATION AUDIT TRAIL")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    let logs = vm.delegationAuditLogs.filter { $0.providerId == p.id }
                    if logs.isEmpty {
                        Text("No external delegation tasks logged for this provider.")
                            .font(.system(size: 11.5))
                            .foregroundColor(WitnessTheme.textMuted)
                            .padding(.vertical, 6)
                    } else {
                        ForEach(logs.prefix(5)) { log in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Circle()
                                        .fill(log.success ? WitnessTheme.emeraldSignal : WitnessTheme.redAlert)
                                        .frame(width: 5, height: 5)
                                    Text(log.taskSummary)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(WitnessTheme.textPrimary)
                                    Spacer()
                                    Text("\(String(format: "%.2fs", log.durationSeconds))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(WitnessTheme.textMuted)
                                }
                                Text("Result: \(log.resultSummary)")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(WitnessTheme.textMuted)
                                    .lineLimit(2)
                            }
                            .padding(8)
                            .background(WitnessTheme.bgDeep)
                            .cornerRadius(6)
                        }
                    }
                }
            }
            .padding(24)
        }
    }
    
    private func configField(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(WitnessTheme.textMuted)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(WitnessTheme.textPrimary)
        }
    }
    
    // MARK: - Add Provider Sheet
    private var addProviderSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add External Intelligence Connection")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(WitnessTheme.textPrimary)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Connection Name").font(.caption).foregroundColor(WitnessTheme.textMuted)
                TextField("e.g. Anthropic Claude, OpenAI, Local Ollama Bridge", text: $newName)
                    .textFieldStyle(.roundedBorder)
            }
            
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Type").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    Picker("", selection: $newType) {
                        ForEach([ToolSourceType.api, ToolSourceType.mcp, ToolSourceType.cli], id: \.self) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text("Permission Profile").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    Picker("", selection: $newPermissionProfile) {
                        ForEach(DelegationPermissionProfile.allCases, id: \.self) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                }
            }
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Endpoint URL / Executable Path").font(.caption).foregroundColor(WitnessTheme.textMuted)
                TextField("URL or Binary path", text: $newEndpoint)
                    .textFieldStyle(.roundedBorder)
            }
            
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Model Name").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    TextField("e.g. claude-3-7-sonnet, gpt-4o, qwen-2.5-coder", text: $newModel)
                        .textFieldStyle(.roundedBorder)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text("API Key / Token (Saved to Keychain)").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    SecureField("Paste secret key", text: $newSecretKey)
                        .textFieldStyle(.roundedBorder)
                }
            }
            
            HStack {
                Spacer()
                Button("Cancel") { showAddSheet = false }
                    .buttonStyle(.plain)
                    .padding(.trailing, 8)
                
                Button("Save Connection") {
                    guard !newName.trimmingCharacters(in: .whitespaces).isEmpty,
                          !newEndpoint.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    
                    vm.addExternalProvider(
                        name: newName,
                        type: newType,
                        endpoint: newEndpoint,
                        model: newModel,
                        apiKey: newSecretKey,
                        permissionProfile: newPermissionProfile
                    )
                    newName = ""
                    newSecretKey = ""
                    showAddSheet = false
                }
                .buttonStyle(.borderedProminent)
                .tint(WitnessTheme.cyanAccent)
            }
            .padding(.top, 10)
        }
        .padding(24)
        .frame(width: 520)
        .background(WitnessTheme.bgSurface)
    }
    
    private var emptyProviderView: some View {
        VStack(spacing: 8) {
            Spacer().frame(height: 80)
            Image(systemName: "bolt.horizontal")
                .font(.system(size: 24))
                .foregroundColor(WitnessTheme.textMuted)
            Text("No External Provider Selected")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(WitnessTheme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
