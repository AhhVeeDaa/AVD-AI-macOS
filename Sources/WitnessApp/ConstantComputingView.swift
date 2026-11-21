// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore

struct ConstantComputingView: View {
    @ObservedObject var vm: AppViewModel
    
    @State private var selectedTab: Int = 0
    @State private var newContextKey: String = ""
    @State private var newContextValue: String = ""
    @State private var selectedProvenance: ContextProvenance = .userInstruction
    
    init(vm: AppViewModel) {
        self.vm = vm
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header: Multi-Tier Indicator & Operating Profile
            headerBar
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Sub-navigation tabs
            tabBar
            
            // Body views
            if selectedTab == 0 {
                operationalDashboardView
            } else if selectedTab == 1 {
                contextualKernelView
            } else if selectedTab == 2 {
                predictiveForecastView
            } else {
                taskTelemetryView
            }
        }
        .background(WitnessTheme.bgDeep)
    }
    
    // MARK: - Header Bar
    
    private var headerBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 10) {
                // Tier 1 & 2 Indicator
                ZStack {
                    Circle()
                        .fill(indicatorColor.opacity(0.2))
                        .frame(width: 28, height: 28)
                    Circle()
                        .fill(indicatorColor)
                        .frame(width: 10, height: 10)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("CONSTANT COMPUTING")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(WitnessTheme.textPrimary)
                        
                        Text("v1.7.1")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(WitnessTheme.cyanAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(WitnessTheme.cyanAccent.opacity(0.15))
                            .cornerRadius(4)
                    }
                    
                    Text("Readiness: \(vm.indicatorState.coreGlow.rawValue) • Task Density: \(vm.indicatorState.taskDensity.rawValue)")
                        .font(.system(size: 11))
                        .foregroundColor(WitnessTheme.textMuted)
                }
            }
            
            Spacer()
            
            // Operating Profile Picker (M4 Optimization)
            HStack(spacing: 8) {
                Text("PROFILE:")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(WitnessTheme.textMuted)
                
                Picker("", selection: Binding(
                    get: { vm.operatingProfile },
                    set: { vm.setOperatingProfile($0) }
                )) {
                    ForEach(OperatingProfile.allCases, id: \.self) { profile in
                        Text(profile.rawValue).tag(profile)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(WitnessTheme.bgSurface)
    }
    
    // MARK: - Tab Bar
    
    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton("Dashboard & Status", index: 0, icon: "gauge")
            tabButton("Contextual Kernel (\(vm.contextItems.count))", index: 1, icon: "cylinder.split.1x2")
            tabButton("Predictive Operations (\(vm.activePredictions.count))", index: 2, icon: "sparkles")
            tabButton("Task Telemetry (\(vm.telemetryRecords.count))", index: 3, icon: "waveform.path.ecg")
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(WitnessTheme.bgSurface.opacity(0.6))
    }
    
    private func tabButton(_ title: String, index: Int, icon: String) -> some View {
        Button(action: { selectedTab = index }) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 12, weight: selectedTab == index ? .semibold : .regular))
            }
            .foregroundColor(selectedTab == index ? WitnessTheme.cyanAccent : WitnessTheme.textMuted)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(selectedTab == index ? WitnessTheme.cyanAccent.opacity(0.12) : Color.clear)
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Subview 0: Operational Dashboard
    
    private var operationalDashboardView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Multi-Tier Visual Summary Card
                VStack(alignment: .leading, spacing: 14) {
                    Text("MULTI-TIER OPERATIONAL INDICATOR")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    HStack(spacing: 16) {
                        indicatorTierBox(
                            tier: "TIER 1",
                            name: "Core Presence",
                            status: vm.indicatorState.coreGlow.rawValue,
                            description: "Persistent background continuity & readiness framework.",
                            color: indicatorColor
                        )
                        indicatorTierBox(
                            tier: "TIER 2",
                            name: "Task Density",
                            status: vm.indicatorState.taskDensity.rawValue,
                            description: "Real computational workload & execution lifecycle.",
                            color: WitnessTheme.cyanAccent
                        )
                        indicatorTierBox(
                            tier: "TIER 3",
                            name: "Predictive Halo",
                            status: vm.indicatorState.hasActivePredictions ? "ACTIVE" : "MONITORING",
                            description: "Proactive bottleneck analysis & dependency forecasting.",
                            color: WitnessTheme.amberAccent
                        )
                    }
                }
                .padding(16)
                .background(WitnessTheme.bgSurface)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
                
                // Active Predictions Notice Banner
                if let topAlert = vm.indicatorState.topPredictionAlert {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(WitnessTheme.amberAccent)
                            .font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("PREDICTIVE ALERT IDENTIFIED")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(WitnessTheme.amberAccent)
                            Text(topAlert)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(WitnessTheme.textPrimary)
                        }
                        Spacer()
                        Button("Inspect Forecasts") {
                            selectedTab = 2
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(WitnessTheme.amberAccent)
                    }
                    .padding(14)
                    .background(WitnessTheme.amberAccent.opacity(0.1))
                    .cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(WitnessTheme.amberAccent.opacity(0.3), lineWidth: 1))
                }
                
                // Unified Ecosystem Status Summary
                VStack(alignment: .leading, spacing: 12) {
                    Text("CONNECTED STUDIOS & INFRASTRUCTURE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(WitnessTheme.textMuted)
                    
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        statusSummaryRow("Local LLM Backend", vm.connectionStatus, isOk: vm.isConnected)
                        statusSummaryRow("Active Projects", "\(vm.projects.count) loaded", isOk: true)
                        statusSummaryRow("Registered Studios", "\(vm.studios.count) available", isOk: true)
                        statusSummaryRow("Persisted Context", "\(vm.contextItems.count) keys indexed", isOk: true)
                    }
                }
                .padding(16)
                .background(WitnessTheme.bgSurface)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
            }
            .padding(20)
        }
    }
    
    private func indicatorTierBox(tier: String, name: String, status: String, description: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tier)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(color)
                Spacer()
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }
            Text(name)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(WitnessTheme.textPrimary)
            Text(status)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(color)
            Text(description)
                .font(.system(size: 10))
                .foregroundColor(WitnessTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WitnessTheme.bgDeep)
        .cornerRadius(8)
    }
    
    private func statusSummaryRow(_ title: String, _ value: String, isOk: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textMuted)
                Text(value)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
            }
            Spacer()
            Circle()
                .fill(isOk ? WitnessTheme.cyanAccent : WitnessTheme.amberAccent)
                .frame(width: 6, height: 6)
        }
        .padding(10)
        .background(WitnessTheme.bgDeep)
        .cornerRadius(6)
    }
    
    // MARK: - Subview 1: Contextual Kernel
    
    private var contextualKernelView: some View {
        VStack(spacing: 0) {
            // New context input
            HStack(spacing: 10) {
                TextField("Key (e.g. project_objective)", text: $newContextKey)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                
                TextField("Structured value...", text: $newContextValue)
                    .textFieldStyle(.roundedBorder)
                
                Picker("", selection: $selectedProvenance) {
                    ForEach(ContextProvenance.allCases, id: \.self) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .frame(width: 160)
                
                Button("Store Key") {
                    guard !newContextKey.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    vm.setContextItem(key: newContextKey, value: newContextValue, provenance: selectedProvenance)
                    newContextKey = ""
                    newContextValue = ""
                }
                .buttonStyle(.borderedProminent)
                .tint(WitnessTheme.cyanAccent)
            }
            .padding(14)
            .background(WitnessTheme.bgSurface)
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // List of context items
            List {
                ForEach(vm.contextItems) { item in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(item.key)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundColor(WitnessTheme.textPrimary)
                                
                                Text(item.provenance.rawValue)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundColor(WitnessTheme.cyanAccent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(WitnessTheme.cyanAccent.opacity(0.12))
                                    .cornerRadius(4)
                                
                                if item.isStale {
                                    Text("STALE")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundColor(WitnessTheme.redAlert)
                                }
                            }
                            
                            Text(item.value)
                                .font(.system(size: 12))
                                .foregroundColor(WitnessTheme.textMuted)
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Confidence: \(Int(item.confidence * 100))%")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(WitnessTheme.textMuted)
                            
                            HStack(spacing: 8) {
                                Button(action: { vm.markContextStale(id: item.id) }) {
                                    Text("Mark Stale")
                                        .font(.system(size: 10))
                                }
                                .buttonStyle(.plain)
                                .foregroundColor(WitnessTheme.amberAccent)
                                
                                Button(action: { vm.deleteContextItem(id: item.id) }) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                }
                                .buttonStyle(.plain)
                                .foregroundColor(WitnessTheme.redAlert)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.plain)
        }
    }
    
    // MARK: - Subview 2: Predictive Operations
    
    private var predictiveForecastView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("PREDICTIVE OPERATIONS ENGINE")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(WitnessTheme.textPrimary)
                        Text("Lightweight heuristic forecasts on dependencies, resource bottlenecks & hardware limits.")
                            .font(.system(size: 11))
                            .foregroundColor(WitnessTheme.textMuted)
                    }
                    Spacer()
                    Button("Run Forecast Check") {
                        vm.refreshPredictions()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.bottom, 6)
                
                if vm.activePredictions.isEmpty {
                    Text("No operational bottlenecks or dependency failures forecast.")
                        .font(.system(size: 12))
                        .foregroundColor(WitnessTheme.textMuted)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    ForEach(vm.activePredictions) { p in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(p.impact.rawValue)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundColor(impactColor(p.impact))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(impactColor(p.impact).opacity(0.15))
                                    .cornerRadius(4)
                                
                                Text(p.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(WitnessTheme.textPrimary)
                                
                                Spacer()
                                
                                Text("Confidence: \(Int(p.confidence * 100))%")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(WitnessTheme.textMuted)
                                
                                Button(action: { vm.dismissPrediction(id: p.id) }) {
                                    Image(systemName: "xmark.circle")
                                        .foregroundColor(WitnessTheme.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                            
                            Text(p.reason)
                                .font(.system(size: 12))
                                .foregroundColor(WitnessTheme.textPrimary)
                            
                            HStack(spacing: 8) {
                                Text("Evidence:")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(WitnessTheme.textMuted)
                                Text(p.evidence)
                                    .font(.system(size: 11))
                                    .foregroundColor(WitnessTheme.textMuted)
                            }
                            
                            HStack(spacing: 8) {
                                Text("Recommended Action:")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(WitnessTheme.cyanAccent)
                                Text(p.recommendedAction)
                                    .font(.system(size: 11))
                                    .foregroundColor(WitnessTheme.textPrimary)
                            }
                        }
                        .padding(14)
                        .background(WitnessTheme.bgSurface)
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(impactColor(p.impact).opacity(0.3), lineWidth: 1))
                    }
                }
            }
            .padding(20)
        }
    }
    
    // MARK: - Subview 3: Task Telemetry
    
    private var taskTelemetryView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("TRUTHFUL TASK EXECUTION TELEMETRY")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(WitnessTheme.textPrimary)
                
                if vm.telemetryRecords.isEmpty {
                    Text("No recent task telemetry recorded.")
                        .font(.system(size: 12))
                        .foregroundColor(WitnessTheme.textMuted)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    ForEach(vm.telemetryRecords) { rec in
                        HStack(alignment: .top, spacing: 14) {
                            Circle()
                                .fill(rec.isStalled ? WitnessTheme.redAlert : (rec.stage == .completed ? WitnessTheme.cyanAccent : WitnessTheme.amberAccent))
                                .frame(width: 8, height: 8)
                                .padding(.top, 4)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(rec.taskName)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(WitnessTheme.textPrimary)
                                    
                                    Text(rec.stage.rawValue)
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .foregroundColor(rec.isStalled ? WitnessTheme.redAlert : WitnessTheme.cyanAccent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(WitnessTheme.bgDeep)
                                        .cornerRadius(4)
                                    
                                    if rec.isStalled {
                                        Text("STALLED")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(WitnessTheme.redAlert)
                                    }
                                }
                                
                                Text(rec.statusNarrative)
                                    .font(.system(size: 11))
                                    .foregroundColor(WitnessTheme.textMuted)
                                
                                if let proc = rec.activeProcess {
                                    Text("Active Process: \(proc)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(WitnessTheme.textMuted)
                                }
                            }
                            
                            Spacer()
                            
                            VStack(alignment: .trailing, spacing: 2) {
                                if let mp = rec.measurableProgress {
                                    Text("\(Int(mp * 100))%")
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundColor(WitnessTheme.cyanAccent)
                                } else {
                                    Text("UNMEASURED")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(WitnessTheme.textMuted)
                                }
                            }
                        }
                        .padding(12)
                        .background(WitnessTheme.bgSurface)
                        .cornerRadius(8)
                    }
                }
            }
            .padding(20)
        }
    }
    
    // MARK: - Helpers
    
    private var indicatorColor: Color {
        switch vm.indicatorState.coreGlow {
        case .ready: return WitnessTheme.cyanAccent
        case .active: return Color.blue
        case .degraded: return WitnessTheme.amberAccent
        case .offline: return WitnessTheme.textMuted
        case .failed: return WitnessTheme.redAlert
        }
    }
    
    private func impactColor(_ impact: PredictionImpact) -> Color {
        switch impact {
        case .low: return WitnessTheme.textMuted
        case .medium: return Color.blue
        case .high: return WitnessTheme.amberAccent
        case .blocker: return WitnessTheme.redAlert
        }
    }
}
