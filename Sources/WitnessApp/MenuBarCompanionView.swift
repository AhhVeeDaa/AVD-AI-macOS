// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore

struct MenuBarCompanionView: View {
    @ObservedObject var vm: AppViewModel
    @State private var quickPrompt: String = ""
    
    init(vm: AppViewModel) {
        self.vm = vm
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: Ambient Status & Indicator
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(glowColor.opacity(0.2))
                        .frame(width: 24, height: 24)
                    Circle()
                        .fill(glowColor)
                        .frame(width: 8, height: 8)
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    Text("WITNESS COMPANION")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(WitnessTheme.textPrimary)
                    
                    Text("\(vm.indicatorState.coreGlow.rawValue) • \(vm.operatingProfile.rawValue)")
                        .font(.system(size: 9))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                
                Spacer()
                
                Button(action: {
                    NSApp.activate(ignoringOtherApps: true)
                }) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11))
                        .foregroundColor(WitnessTheme.cyanAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 2)
            
            // Quick Prompt Bar
            HStack(spacing: 8) {
                TextField("Quick prompt or directive...", text: $quickPrompt)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit {
                        submitPrompt()
                    }
                
                Button(action: submitPrompt) {
                    Image(systemName: "arrow.up.circle.fill")
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .disabled(quickPrompt.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            
            // Active Predictions Notice (if any)
            if let topAlert = vm.indicatorState.topPredictionAlert {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(WitnessTheme.amberAccent)
                        .font(.system(size: 12))
                    Text(topAlert)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(WitnessTheme.textPrimary)
                        .lineLimit(2)
                }
                .padding(8)
                .background(WitnessTheme.amberAccent.opacity(0.12))
                .cornerRadius(6)
            }
            
            // Running Tasks Peek
            let runningTasks = vm.tasks.filter { $0.status == .running }
            if !runningTasks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ACTIVE WORKLOAD")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    ForEach(runningTasks.prefix(2)) { task in
                        HStack {
                            Text(task.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(WitnessTheme.textPrimary)
                            Spacer()
                            Text(task.statusDescription)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(WitnessTheme.cyanAccent)
                        }
                    }
                }
                .padding(8)
                .background(WitnessTheme.bgSurface)
                .cornerRadius(6)
            }
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Footer: Mode Switch & Quit
            HStack {
                Button("Presence Mode") {
                    vm.activeInteractionMode = .presence
                    NSApp.activate(ignoringOtherApps: true)
                }
                .font(.system(size: 10))
                
                Spacer()
                
                Button("Quit Witness") {
                    NSApp.terminate(nil)
                }
                .font(.system(size: 10))
                .foregroundColor(WitnessTheme.redAlert)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 320)
        .background(WitnessTheme.bgDeep)
    }
    
    private func submitPrompt() {
        guard !quickPrompt.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let text = quickPrompt
        quickPrompt = ""
        vm.sendMessage(text)
    }
    
    private var glowColor: Color {
        switch vm.indicatorState.coreGlow {
        case .ready: return WitnessTheme.cyanAccent
        case .active: return Color.blue
        case .degraded: return WitnessTheme.amberAccent
        case .offline: return WitnessTheme.textMuted
        case .failed: return WitnessTheme.redAlert
        }
    }
}
