// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

// MARK: - Operating Profiles (M4 Apple Silicon Optimization)
public enum OperatingProfile: String, Codable, CaseIterable, Sendable {
    case efficient = "EFFICIENT"   // Minimal background work, maximum resource conservation
    case balanced = "BALANCED"     // Normal readiness, lightweight predictions, sensible scheduling
    case intensive = "INTENSIVE"   // More proactive preparation, concurrent workloads when resources permit
    
    public var description: String {
        switch self {
        case .efficient: return "Resource-conserving. Minimal background tasks & passive monitoring."
        case .balanced: return "Balanced readiness. Lightweight heuristics and predictive checks."
        case .intensive: return "Full readiness. Concurrent processing and proactive preparation."
        }
    }
}

// MARK: - Operational Readiness State
public enum ReadinessState: String, Codable, CaseIterable, Sendable {
    case ready = "READY"
    case preparing = "PREPARING"
    case degraded = "DEGRADED"
    case offline = "OFFLINE"
    case failed = "FAILED"
}

// MARK: - Contextual Kernel Items (Layer 1)
public enum ContextProvenance: String, Codable, CaseIterable, Sendable {
    case confirmedFact = "CONFIRMED_FACT"
    case userInstruction = "USER_INSTRUCTION"
    case hypothesis = "HYPOTHESIS"
    case prediction = "PREDICTION"
}

public struct ContextItem: Identifiable, Codable, Sendable {
    public let id: UUID
    public var projectId: UUID?
    public var key: String
    public var value: String
    public var provenance: ContextProvenance
    public var confidence: Double // 0.0 to 1.0
    public let timestamp: Date
    public var lastUpdated: Date
    public var isStale: Bool
    
    public init(
        id: UUID = UUID(),
        projectId: UUID? = nil,
        key: String,
        value: String,
        provenance: ContextProvenance = .confirmedFact,
        confidence: Double = 1.0,
        timestamp: Date = Date(),
        lastUpdated: Date = Date(),
        isStale: Bool = false
    ) {
        self.id = id
        self.projectId = projectId
        self.key = key
        self.value = value
        self.provenance = provenance
        self.confidence = confidence
        self.timestamp = timestamp
        self.lastUpdated = lastUpdated
        self.isStale = isStale
    }
}

// MARK: - Predictive Maintenance & Forecasts (Layer 2 & Part II)
public enum PredictionImpact: String, Codable, CaseIterable, Sendable {
    case low = "LOW"
    case medium = "MEDIUM"
    case high = "HIGH"
    case blocker = "BLOCKER"
}

public struct PredictiveItem: Identifiable, Codable, Sendable {
    public let id: UUID
    public var projectId: UUID?
    public var title: String
    public var reason: String
    public var confidence: Double // 0.0 to 1.0
    public var evidence: String
    public var impact: PredictionImpact
    public var recommendedAction: String
    public var createdAt: Date
    public var expiresAt: Date?
    public var isDismissed: Bool
    
    public init(
        id: UUID = UUID(),
        projectId: UUID? = nil,
        title: String,
        reason: String,
        confidence: Double,
        evidence: String,
        impact: PredictionImpact,
        recommendedAction: String,
        createdAt: Date = Date(),
        expiresAt: Date? = nil,
        isDismissed: Bool = false
    ) {
        self.id = id
        self.projectId = projectId
        self.title = title
        self.reason = reason
        self.confidence = confidence
        self.evidence = evidence
        self.impact = impact
        self.recommendedAction = recommendedAction
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.isDismissed = isDismissed
    }
}

// MARK: - Truthful Execution Telemetry & Stalled Task Detection (Part IV)
public enum ExecutionStage: String, Codable, CaseIterable, Sendable {
    case ready = "READY"
    case preparing = "PREPARING"
    case retrievingContext = "RETRIEVING_CONTEXT"
    case reasoning = "REASONING"
    case executing = "EXECUTING"
    case waitingForDependency = "WAITING_DEPENDENCY"
    case rendering = "RENDERING"
    case verifying = "VERIFYING"
    case completed = "COMPLETED"
    case interrupted = "INTERRUPTED"
    case stalled = "STALLED"
    case failed = "FAILED"
}

public struct TaskTelemetryRecord: Identifiable, Codable, Sendable {
    public let id: UUID
    public let taskId: UUID
    public var taskName: String
    public var stage: ExecutionStage
    public var activeProcess: String?
    public var currentDependency: String?
    public var startedAt: Date
    public var lastMeaningfulProgressAt: Date
    public var completedAt: Date?
    public var measurableProgress: Double? // Nil if unmeasurable; 0.0-1.0 if measurable
    public var cpuUsagePercent: Double?
    public var memoryUsageMB: Double?
    public var isStalled: Bool
    public var statusNarrative: String
    
    public init(
        id: UUID = UUID(),
        taskId: UUID,
        taskName: String,
        stage: ExecutionStage = .preparing,
        activeProcess: String? = nil,
        currentDependency: String? = nil,
        startedAt: Date = Date(),
        lastMeaningfulProgressAt: Date = Date(),
        completedAt: Date? = nil,
        measurableProgress: Double? = nil,
        cpuUsagePercent: Double? = nil,
        memoryUsageMB: Double? = nil,
        isStalled: Bool = false,
        statusNarrative: String = "Task initialized"
    ) {
        self.id = id
        self.taskId = taskId
        self.taskName = taskName
        self.stage = stage
        self.activeProcess = activeProcess
        self.currentDependency = currentDependency
        self.startedAt = startedAt
        self.lastMeaningfulProgressAt = lastMeaningfulProgressAt
        self.completedAt = completedAt
        self.measurableProgress = measurableProgress
        self.cpuUsagePercent = cpuUsagePercent
        self.memoryUsageMB = memoryUsageMB
        self.isStalled = isStalled
        self.statusNarrative = statusNarrative
    }
}

// MARK: - Multi-Tier Presence & Indicator State (Part III)
public enum CorePresenceGlow: String, Sendable {
    case ready = "READY"         // Deep sapphire glow
    case active = "ACTIVE"       // Luminous vibrant cyan
    case degraded = "DEGRADED"   // Restrained amber warning
    case offline = "OFFLINE"     // Subdued inactive gray
    case failed = "FAILED"       // Controlled ruby red
}

public struct MultiTierIndicatorState: Sendable {
    public var coreGlow: CorePresenceGlow
    public var taskDensity: ExecutionStage
    public var activeTaskCount: Int
    public var hasActivePredictions: Bool
    public var topPredictionAlert: String?
    public var resourcePressure: Double // 0.0 to 1.0 (RAM/CPU combined)
    
    public init(
        coreGlow: CorePresenceGlow = .ready,
        taskDensity: ExecutionStage = .ready,
        activeTaskCount: Int = 0,
        hasActivePredictions: Bool = false,
        topPredictionAlert: String? = nil,
        resourcePressure: Double = 0.0
    ) {
        self.coreGlow = coreGlow
        self.taskDensity = taskDensity
        self.activeTaskCount = activeTaskCount
        self.hasActivePredictions = hasActivePredictions
        self.topPredictionAlert = topPredictionAlert
        self.resourcePressure = resourcePressure
    }
}
