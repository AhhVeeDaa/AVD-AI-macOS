// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class ConstantComputingKernel: @unchecked Sendable {
    public static let shared = ConstantComputingKernel()
    
    private let queue = DispatchQueue(label: "com.awitness.constantcomputingkernel", attributes: .concurrent)
    
    // Core Subsystems
    public let contextualKernel = ContextualKernel.shared
    public let predictiveEngine = PredictiveOperationsEngine.shared
    public let telemetry = OperationalTelemetry.shared
    
    // Durable State & Profile
    private var operatingProfile: OperatingProfile = .balanced
    private var readinessState: ReadinessState = .ready
    private var stateReason: String = "Kernel initialized"
    private var isMonitoringActive: Bool = false
    private var lastAssessmentDate: Date = Date()
    
    private init() {
        loadPersistedProfile()
    }
    
    // MARK: - Operating Profile Management (M4 Unified Memory Optimization)
    
    public func getProfile() -> OperatingProfile {
        queue.sync { self.operatingProfile }
    }
    
    public func setProfile(_ profile: OperatingProfile) {
        queue.sync(flags: .barrier) {
            self.operatingProfile = profile
            self.persistProfile(profile)
        }
    }
    
    // MARK: - Readiness & Multi-Tier Indicator State
    
    public func getReadiness() -> (state: ReadinessState, reason: String) {
        queue.sync { (self.readinessState, self.stateReason) }
    }
    
    public func evaluateReadiness(
        modelConnected: Bool,
        diagnosticsHealthy: Bool,
        activeTasksCount: Int
    ) -> MultiTierIndicatorState {
        queue.sync(flags: .barrier) {
            // 1. Core Glow determination
            var core: CorePresenceGlow = .ready
            if !modelConnected && !diagnosticsHealthy {
                self.readinessState = .degraded
                self.stateReason = "Model or diagnostic services degraded"
                core = .degraded
            } else if !modelConnected {
                self.readinessState = .degraded
                self.stateReason = "Model backend offline"
                core = .degraded
            } else {
                self.readinessState = .ready
                self.stateReason = "All systems operational"
                core = (activeTasksCount > 0) ? .active : .ready
            }
            
            // 2. Task Density stage
            let activeRecords = self.telemetry.allActiveRecords()
            let densityStage: ExecutionStage = activeRecords.first?.stage ?? ((activeTasksCount > 0) ? .executing : .ready)
            
            // 3. Predictive layer
            let activePredictions = self.predictiveEngine.allActivePredictions()
            let topAlert = activePredictions.first(where: { $0.impact == .blocker || $0.impact == .high })?.title
            
            return MultiTierIndicatorState(
                coreGlow: core,
                taskDensity: densityStage,
                activeTaskCount: activeTasksCount,
                hasActivePredictions: !activePredictions.isEmpty,
                topPredictionAlert: topAlert,
                resourcePressure: 0.25 // Baseline calibrated for M4 Apple Silicon
            )
        }
    }
    
    // MARK: - Persistence
    
    private func persistProfile(_ profile: OperatingProfile) {
        let url = WitnessPaths.configuration.appendingPathComponent("constant_computing_profile.json")
        try? profile.rawValue.data(using: .utf8)?.write(to: url, options: .atomic)
    }
    
    private func loadPersistedProfile() {
        let url = WitnessPaths.configuration.appendingPathComponent("constant_computing_profile.json")
        guard let data = try? Data(contentsOf: url),
              let str = String(data: data, encoding: .utf8),
              let profile = OperatingProfile(rawValue: str.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return
        }
        self.operatingProfile = profile
    }
}
