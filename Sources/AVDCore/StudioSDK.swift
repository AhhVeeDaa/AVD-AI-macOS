// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

// MARK: - Studio Health & Status

public struct StudioHealth: Sendable, Codable {
    public let status: StudioStatus
    public let details: String
    public let missingDependencies: [String]
    public let checkedAt: Date
    
    public init(status: StudioStatus, details: String, missingDependencies: [String] = [], checkedAt: Date = Date()) {
        self.status = status
        self.details = details
        self.missingDependencies = missingDependencies
        self.checkedAt = checkedAt
    }
    
    public static var ready: StudioHealth {
        StudioHealth(status: .ready, details: "Operational")
    }
}

// MARK: - Execution Context & Parameters

public struct StudioContext: Sendable {
    public let projectId: String?
    public let conversationId: UUID?
    public let workingDirectory: URL
    public let parameters: [String: String]
    
    public init(
        projectId: String? = nil,
        conversationId: UUID? = nil,
        workingDirectory: URL,
        parameters: [String: String] = [:]
    ) {
        self.projectId = projectId
        self.conversationId = conversationId
        self.workingDirectory = workingDirectory
        self.parameters = parameters
    }
}

public struct StudioTask: Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let prompt: String
    public let inputAssetIds: [UUID]
    
    public init(id: UUID = UUID(), name: String, prompt: String, inputAssetIds: [UUID] = []) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.inputAssetIds = inputAssetIds
    }
}

public struct StudioResult: Sendable {
    public let success: Bool
    public let outputSummary: String
    public let producedAssets: [UnifiedAsset]
    public let metadata: [String: String]
    public let error: String?
    
    public init(
        success: Bool,
        outputSummary: String,
        producedAssets: [UnifiedAsset] = [],
        metadata: [String: String] = [:],
        error: String? = nil
    ) {
        self.success = success
        self.outputSummary = outputSummary
        self.producedAssets = producedAssets
        self.metadata = metadata
        self.error = error
    }
}

// MARK: - Unified Studio Protocol

public protocol WitnessStudio: Sendable {
    var manifest: StudioManifest { get }
    
    func configure() async throws
    func healthCheck() async -> StudioHealth
    func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult
    func cancel(taskID: UUID) async
}
