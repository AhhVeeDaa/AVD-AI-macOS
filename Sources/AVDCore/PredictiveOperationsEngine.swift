// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class PredictiveOperationsEngine: @unchecked Sendable {
    public static let shared = PredictiveOperationsEngine()
    
    private let queue = DispatchQueue(label: "com.awitness.predictiveoperations", attributes: .concurrent)
    private var predictions: [UUID: PredictiveItem] = [:]
    private var isAnalysisRunning: Bool = false
    
    private init() {}
    
    // MARK: - Prediction Evaluation (Three Axes: Abstraction, Constraints, Predictive Maintenance)
    
    public func evaluatePredictions(
        activeProjects: [StudioProject],
        studios: [StudioManifest],
        hardwareFreeMemoryMB: Double,
        diskFreeSpaceGB: Double,
        modelConnected: Bool
    ) -> [PredictiveItem] {
        queue.sync(flags: .barrier) {
            self.isAnalysisRunning = true
            var results: [PredictiveItem] = []
            
            // 1. Model Connection Availability Forecast
            if !modelConnected {
                let p = PredictiveItem(
                    title: "Local LLM Backend Offline",
                    reason: "Local inference runtime (Ollama/OpenAI compatible port) is unreachable.",
                    confidence: 0.95,
                    evidence: "Port 11434 / local model endpoint connection check failed.",
                    impact: .blocker,
                    recommendedAction: "Launch Ollama or inspect local model service in Settings."
                )
                results.append(p)
            }
            
            // 2. Hardware Resource Constraints (Unified Memory on Apple Silicon M4)
            if hardwareFreeMemoryMB < 2048 && hardwareFreeMemoryMB > 0 {
                let p = PredictiveItem(
                    title: "Unified Memory Pressure Looming",
                    reason: "Available system memory is below 2048 MB, risking task segmentation or swap.",
                    confidence: 0.85,
                    evidence: "Available RAM: \(String(format: "%.0f", hardwareFreeMemoryMB)) MB.",
                    impact: .high,
                    recommendedAction: "Unload inactive large models or use EFFICIENT profile for sequential runs."
                )
                results.append(p)
            }
            
            // 3. Storage Forecast for Creative Productions
            if diskFreeSpaceGB < 10.0 {
                let p = PredictiveItem(
                    title: "Low Storage Capacity for Film Rendering",
                    reason: "Disk free space is under 10 GB; video asset generation may stall during export.",
                    confidence: 0.90,
                    evidence: "Available disk space: \(String(format: "%.1f", diskFreeSpaceGB)) GB.",
                    impact: .high,
                    recommendedAction: "Clear old cache or archives in ~/Library/Application Support/Witness/Cache."
                )
                results.append(p)
            }
            
            // 4. Project-Specific Studio Dependency Checks
            for project in activeProjects.prefix(3) {
                for studioId in project.activeStudioIds {
                    if let studio = studios.first(where: { $0.id == studioId }) {
                        if studio.status == .needsSetup || studio.status == .failed {
                            let p = PredictiveItem(
                                projectId: project.id,
                                title: "Studio Dependency Unmet: \(studio.name)",
                                reason: "Project '\(project.title)' relies on '\(studio.name)' which is currently in '\(studio.status.rawValue)' state.",
                                confidence: 0.90,
                                evidence: studio.statusReason.isEmpty ? "Missing configured tools or runtime" : studio.statusReason,
                                impact: .blocker,
                                recommendedAction: "Configure \(studio.name) in the Studios Ecosystem view before execution."
                            )
                            results.append(p)
                        }
                    }
                }
            }
            
            // Maintain top active non-dismissed items
            for p in results {
                if !self.predictions.values.contains(where: { $0.title == p.title && !$0.isDismissed }) {
                    self.predictions[p.id] = p
                }
            }
            
            self.isAnalysisRunning = false
            return Array(self.predictions.values.filter { !$0.isDismissed })
                .sorted(by: { $0.createdAt > $1.createdAt })
        }
    }
    
    public func allActivePredictions() -> [PredictiveItem] {
        queue.sync {
            Array(self.predictions.values.filter { !$0.isDismissed })
                .sorted(by: { $0.createdAt > $1.createdAt })
        }
    }
    
    public func dismissPrediction(id: UUID) {
        queue.sync(flags: .barrier) {
            if var item = self.predictions[id] {
                item.isDismissed = true
                self.predictions[id] = item
            }
        }
    }
    
    public func isPredictiveAnalysisActive() -> Bool {
        queue.sync { self.isAnalysisRunning }
    }
}
