// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class OperationalTelemetry: @unchecked Sendable {
    public static let shared = OperationalTelemetry()
    
    private let queue = DispatchQueue(label: "com.awitness.operationaltelemetry", attributes: .concurrent)
    private var records: [UUID: TaskTelemetryRecord] = [:]
    
    private init() {}
    
    // MARK: - Honest Telemetry Tracking
    
    public func startTask(id: UUID, name: String, stage: ExecutionStage = .preparing, activeProcess: String? = nil) {
        queue.sync(flags: .barrier) {
            let record = TaskTelemetryRecord(
                taskId: id,
                taskName: name,
                stage: stage,
                activeProcess: activeProcess,
                startedAt: Date(),
                lastMeaningfulProgressAt: Date(),
                measurableProgress: nil,
                isStalled: false,
                statusNarrative: "Task \(name) started in stage: \(stage.rawValue)"
            )
            self.records[id] = record
        }
    }
    
    public func updateProgress(
        taskId: UUID,
        stage: ExecutionStage,
        measurableProgress: Double? = nil,
        activeProcess: String? = nil,
        dependency: String? = nil,
        narrative: String? = nil
    ) {
        queue.sync(flags: .barrier) {
            guard var record = self.records[taskId] else { return }
            record.stage = stage
            record.lastMeaningfulProgressAt = Date()
            record.isStalled = false
            if let mp = measurableProgress { record.measurableProgress = mp }
            if let proc = activeProcess { record.activeProcess = proc }
            if let dep = dependency { record.currentDependency = dep }
            if let nar = narrative { record.statusNarrative = nar }
            self.records[taskId] = record
        }
    }
    
    public func finishTask(taskId: UUID, success: Bool, narrative: String? = nil) {
        queue.sync(flags: .barrier) {
            guard var record = self.records[taskId] else { return }
            record.stage = success ? .completed : .failed
            record.completedAt = Date()
            record.lastMeaningfulProgressAt = Date()
            record.measurableProgress = success ? 1.0 : record.measurableProgress
            if let nar = narrative { record.statusNarrative = nar }
            self.records[taskId] = record
        }
    }
    
    public func interruptTask(taskId: UUID, reason: String) {
        queue.sync(flags: .barrier) {
            guard var record = self.records[taskId] else { return }
            record.stage = .interrupted
            record.completedAt = Date()
            record.statusNarrative = "Task interrupted: \(reason)"
            self.records[taskId] = record
        }
    }
    
    // MARK: - Stalled Task Detection
    // Workload-specific threshold (default 45s for standard operations, 180s for rendering)
    public func detectStalledTasks() -> [TaskTelemetryRecord] {
        queue.sync(flags: .barrier) {
            let now = Date()
            var stalled: [TaskTelemetryRecord] = []
            
            for (id, var record) in self.records {
                guard record.completedAt == nil && record.stage != .completed && record.stage != .failed && record.stage != .interrupted else {
                    continue
                }
                
                let threshold: TimeInterval = (record.stage == .rendering) ? 180.0 : 45.0
                let silence = now.timeIntervalSince(record.lastMeaningfulProgressAt)
                
                if silence > threshold {
                    record.isStalled = true
                    record.stage = .stalled
                    record.statusNarrative = "Process stalled: no progress events emitted for \(Int(silence)) seconds."
                    self.records[id] = record
                    stalled.append(record)
                }
            }
            return stalled
        }
    }
    
    public func allActiveRecords() -> [TaskTelemetryRecord] {
        queue.sync {
            self.records.values
                .filter { $0.completedAt == nil }
                .sorted(by: { $0.startedAt > $1.startedAt })
        }
    }
    
    public func recentRecords(limit: Int = 10) -> [TaskTelemetryRecord] {
        queue.sync {
            Array(self.records.values.sorted(by: { $0.startedAt > $1.startedAt }).prefix(limit))
        }
    }
}
