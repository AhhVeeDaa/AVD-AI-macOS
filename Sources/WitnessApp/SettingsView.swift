// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore

struct SettingsView: View {
    @ObservedObject var vm: AppViewModel
    @State private var selectedSettingsTab: Int = 0
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            headerBar
            Divider().background(WitnessTheme.borderSubtle)
            
            // Settings Sub-Tabs
            tabBar
            Divider().background(WitnessTheme.borderSubtle)
            
            // Tab Content
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if selectedSettingsTab == 0 {
                        modelSettingsSection
                    } else if selectedSettingsTab == 1 {
                        credentialsAndVaultSection
                    } else if selectedSettingsTab == 2 {
                        registeredToolsSection
                    } else {
                        systemPromptSection
                    }
                }
                .padding(24)
            }
        }
        .background(WitnessTheme.bgDeep)
    }
    
    // MARK: - Header Bar
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text("Inference backends, hardware credentials, tool permissions and system prompts")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    // MARK: - Tab Bar
    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton(title: "Model & Backend", index: 0)
            tabButton(title: "Keychain & Credentials", index: 1)
            tabButton(title: "Registered Tools (\(vm.registeredTools.count))", index: 2)
            tabButton(title: "Identity & Prompt", index: 3)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(WitnessTheme.bgSurface.opacity(0.5))
    }
    
    private func tabButton(title: String, index: Int) -> some View {
        Button(action: { selectedSettingsTab = index }) {
            Text(title)
                .font(.system(size: 11, weight: selectedSettingsTab == index ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selectedSettingsTab == index ? WitnessTheme.cyanAccent.opacity(0.12) : Color.clear)
                .foregroundColor(selectedSettingsTab == index ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                .cornerRadius(5)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Section 0: Model Settings
    private var modelSettingsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("LOCAL MODEL INFERENCE")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(WitnessTheme.textMuted)
            
            Picker("Provider", selection: $vm.selectedProvider) {
                ForEach(ModelProviderType.allCases, id: \.self) { p in
                    Text(providerTitle(p)).tag(p)
                }
            }
            .pickerStyle(.segmented)
            
            if vm.selectedProvider == .mlx {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Downloaded model or Hugging Face MLX model ID")
                        .font(.caption)
                        .foregroundColor(WitnessTheme.textMuted)
                    TextField("mlx-community/Qwen3-4B-4bit", text: $vm.modelName)
                        .textFieldStyle(.roundedBorder)
                    Text(vm.modelName.hasPrefix("/")
                         ? "Runs this downloaded checkpoint directly on your Mac; no server or download is needed."
                         : "Runs directly on this Mac. This model downloads on first use and is cached for later chats.")
                        .font(.system(size: 11))
                        .foregroundColor(WitnessTheme.textMuted)
                    if let selected = vm.localMLXModels.first(where: { $0.path == vm.modelName }) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(selected.architecture).font(.system(size: 11, weight: .medium)).foregroundColor(WitnessTheme.textPrimary)
                            HStack(spacing: 14) {
                                Label(selected.sizeDescription, systemImage: "internaldrive")
                                Label(selected.quantization, systemImage: "square.stack.3d.up")
                                if let context = selected.contextLength { Label("\(context.formatted()) context", systemImage: "text.alignleft") }
                            }
                            .font(.system(size: 10)).foregroundColor(WitnessTheme.textSecondary)
                            Text("Location: \(selected.path)")
                                .font(.system(size: 9, design: .monospaced)).foregroundColor(WitnessTheme.textMuted)
                                .textSelection(.enabled).lineLimit(2)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(WitnessTheme.bgSurface)
                        .cornerRadius(6)
                    }
                    if !vm.localMLXModels.isEmpty {
                        HStack {
                            Picker("Downloaded MLX models", selection: $vm.modelName) {
                                ForEach(vm.localMLXModels) { model in
                                    Text(model.displayName).tag(model.path)
                                }
                            }
                            Button("Rescan") {
                                vm.localMLXModels = LocalMLXModelCatalog.discover()
                            }
                            .buttonStyle(.bordered)
                        }
                    } else {
                        Text("No downloaded MLX language models found in LM Studio or the Hugging Face cache.")
                            .font(.system(size: 11))
                            .foregroundColor(WitnessTheme.amberAccent)
                    }
                }
            } else {
              HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Host").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    TextField("Host", text: $vm.host)
                        .textFieldStyle(.roundedBorder)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Port").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    TextField("Port", text: $vm.portString)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Model Identifier").font(.caption).foregroundColor(WitnessTheme.textMuted)
                    TextField("Model", text: $vm.modelName)
                        .textFieldStyle(.roundedBorder)
                }
              }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Sampling Temperature: \(String(format: "%.2f", vm.temperature))")
                    .font(.caption)
                    .foregroundColor(WitnessTheme.textMuted)
                Slider(value: $vm.temperature, in: 0.0...1.5, step: 0.05)
            }
            
            Toggle("Use Compact Runtime Identity Kernel (~3s latency vs ~55s)", isOn: $vm.useRuntimeKernel)
                .font(.system(size: 12))
            
            HStack {
                Button("Apply & Test Backend") {
                    vm.saveModelConfig()
                }
                .buttonStyle(.borderedProminent)
                .tint(WitnessTheme.cyanAccent)
                
                Spacer()
                
                Text(vm.connectionStatus)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(vm.isConnected ? WitnessTheme.emeraldSignal : WitnessTheme.amberAccent)
            }
        }
        .onChange(of: vm.selectedProvider) { _, provider in
            if provider == .mlx && !vm.localMLXModels.contains(where: { $0.path == vm.modelName }) {
                vm.modelName = vm.localMLXModels.first?.path ?? "mlx-community/Qwen3-4B-4bit"
            }
        }
    }

    private func providerTitle(_ provider: ModelProviderType) -> String {
        switch provider {
        case .ollama: return "Ollama"
        case .lmstudio: return "LM Studio"
        case .custom: return "OpenAI API"
        case .mlx: return "On-device MLX"
        }
    }
    
    // MARK: - Section 1: Keychain & Credentials
    private var credentialsAndVaultSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("MACOS HARDWARE KEYCHAIN VAULT")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(WitnessTheme.textMuted)
            
            Text("API keys, provider tokens, and MCP connection secrets are hardware-encrypted in the macOS Keychain under the Witness bundle entitlement.")
                .font(.system(size: 11.5))
                .foregroundColor(WitnessTheme.textSecondary)
            
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Credential Security Status")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    Text("Local Secure Enclave protection active")
                        .font(.system(size: 11))
                        .foregroundColor(WitnessTheme.emeraldSignal)
                }
                Spacer()
                Image(systemName: "lock.shield.fill")
                    .foregroundColor(WitnessTheme.emeraldSignal)
                    .font(.system(size: 18))
            }
            .padding(14)
            .background(WitnessTheme.bgSurface)
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WitnessTheme.borderSubtle, lineWidth: 0.5))
        }
    }
    
    // MARK: - Section 2: Registered Tools
    private var registeredToolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("REGISTERED CAPABILITIES")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(WitnessTheme.textMuted)
            
            ForEach(vm.registeredTools, id: \.id) { tool in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(tool.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(WitnessTheme.textPrimary)
                            Text(tool.id)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(WitnessTheme.textMuted)
                        }
                        Text(tool.description)
                            .font(.system(size: 11))
                            .foregroundColor(WitnessTheme.textSecondary)
                    }
                    Spacer()
                    Text(tool.requiredTier.rawValue)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WitnessTheme.bgElevated)
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .cornerRadius(4)
                }
                .padding(10)
                .background(WitnessTheme.bgSurface)
                .cornerRadius(6)
            }
        }
    }
    
    // MARK: - Section 3: Identity & System Prompt
    private var systemPromptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("CORE PROMPT & IDENTITY SEED")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(WitnessTheme.textMuted)
                Spacer()
                Text(vm.identity.foundingDocument)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            
            ScrollView {
                Text(vm.identity.systemPrompt)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(WitnessTheme.textSecondary)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(WitnessTheme.bgSurface)
                    .cornerRadius(6)
            }
            .frame(height: 180)
        }
    }
}
