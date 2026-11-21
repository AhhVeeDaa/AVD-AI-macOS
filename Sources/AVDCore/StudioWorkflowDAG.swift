// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public enum WorkflowNodeStatus: String, Codable, CaseIterable, Sendable {
    case pending = "PENDING"
    case executing = "EXECUTING"
    case completed = "COMPLETED"
    case failed = "FAILED"
    case skipped = "SKIPPED"
}

public struct WorkflowNode: Identifiable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var studioId: String
    public var taskPrompt: String
    public var dependencies: [UUID] // Preceding node IDs required before execution
    public var status: WorkflowNodeStatus
    public var outputSummary: String?
    
    public init(
        id: UUID = UUID(),
        name: String,
        studioId: String,
        taskPrompt: String,
        dependencies: [UUID] = [],
        status: WorkflowNodeStatus = .pending,
        outputSummary: String? = nil
    ) {
        self.id = id
        self.name = name
        self.studioId = studioId
        self.taskPrompt = taskPrompt
        self.dependencies = dependencies
        self.status = status
        self.outputSummary = outputSummary
    }
}

public struct StudioWorkflowGraph: Identifiable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var description: String
    public var nodes: [WorkflowNode]
    public var isComplete: Bool
    
    public init(
        id: UUID = UUID(),
        title: String,
        description: String,
        nodes: [WorkflowNode] = [],
        isComplete: Bool = false
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.nodes = nodes
        self.isComplete = isComplete
    }
    
    // MARK: - DAG Execution Traversal
    
    public func nextExecutableNodes() -> [WorkflowNode] {
        let completedIds = Set(nodes.filter { $0.status == .completed }.map { $0.id })
        
        return nodes.filter { node in
            guard node.status == .pending else { return false }
            // All dependencies must be satisfied
            let unmet = node.dependencies.filter { !completedIds.contains($0) }
            return unmet.isEmpty
        }
    }
    
    public mutating func updateNodeStatus(id: UUID, status: WorkflowNodeStatus, output: String? = nil) {
        if let idx = nodes.firstIndex(where: { $0.id == id }) {
            nodes[idx].status = status
            if let out = output { nodes[idx].outputSummary = out }
        }
        self.isComplete = nodes.allSatisfy { $0.status == .completed || $0.status == .skipped }
    }
}
