// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public enum StudioCategory: String, Codable, CaseIterable, Sendable {
    case creative = "Creative & Media"
    case technical = "Engineering & Code"
    case research = "Research & Discovery"
    case business = "Business & Strategy"
    case interactive = "Interactive & Games"
}

public enum StudioStatus: String, Codable, CaseIterable, Sendable {
    case ready = "Ready"
    case running = "Running"
    case needsSetup = "Requires Setup"
    case offline = "Offline"
    case disabled = "Disabled"
    case failed = "Failed"
}

public struct StudioManifest: Identifiable, Codable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let version: String
    public let category: StudioCategory
    public let iconName: String
    public let capabilities: [String]
    public let requiredTools: [String]
    public let requiredModels: [String]
    public let supportedInputs: [String]
    public let supportedOutputs: [String]
    public var status: StudioStatus
    public var statusReason: String
    
    public init(
        id: String,
        name: String,
        description: String,
        version: String = "1.0.0",
        category: StudioCategory,
        iconName: String,
        capabilities: [String],
        requiredTools: [String] = [],
        requiredModels: [String] = [],
        supportedInputs: [String] = [],
        supportedOutputs: [String] = [],
        status: StudioStatus = .ready,
        statusReason: String = "Operational"
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.version = version
        self.category = category
        self.iconName = iconName
        self.capabilities = capabilities
        self.requiredTools = requiredTools
        self.requiredModels = requiredModels
        self.supportedInputs = supportedInputs
        self.supportedOutputs = supportedOutputs
        self.status = status
        self.statusReason = statusReason
    }
}

public enum AssetType: String, Codable, CaseIterable, Sendable {
    case video = "Video"
    case audio = "Audio"
    case image = "Image"
    case document = "Document"
    case code = "Code"
    case project = "Project"
    case data = "Data"
}

public struct UnifiedAsset: Identifiable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var type: AssetType
    public var studioId: String
    public var projectId: String?
    public var filePath: String
    public var fileSizeBytes: Int64
    public var createdAt: Date
    public var metadata: [String: String]
    public var tags: [String]
    
    public init(
        id: UUID = UUID(),
        name: String,
        type: AssetType,
        studioId: String,
        projectId: String? = nil,
        filePath: String,
        fileSizeBytes: Int64 = 0,
        createdAt: Date = Date(),
        metadata: [String: String] = [:],
        tags: [String] = []
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.studioId = studioId
        self.projectId = projectId
        self.filePath = filePath
        self.fileSizeBytes = fileSizeBytes
        self.createdAt = createdAt
        self.metadata = metadata
        self.tags = tags
    }
}

public enum TaskStatus: String, Codable, CaseIterable, Sendable {
    case pending = "Pending"
    case running = "Running"
    case completed = "Completed"
    case failed = "Failed"
    case cancelled = "Cancelled"
}

public struct StudioTaskRecord: Identifiable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var studioId: String
    public var conversationId: UUID?
    public var startedAt: Date
    public var completedAt: Date?
    public var status: TaskStatus
    public var progress: Double // 0.0 to 1.0
    public var statusDescription: String
    public var errorMessage: String?
    
    public init(
        id: UUID = UUID(),
        name: String,
        studioId: String,
        conversationId: UUID? = nil,
        startedAt: Date = Date(),
        completedAt: Date? = nil,
        status: TaskStatus = .pending,
        progress: Double = 0.0,
        statusDescription: String = "Initialized",
        errorMessage: String? = nil
    ) {
        self.id = id
        self.name = name
        self.studioId = studioId
        self.conversationId = conversationId
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.status = status
        self.progress = progress
        self.statusDescription = statusDescription
        self.errorMessage = errorMessage
    }
}

public struct StudioProject: Identifiable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var description: String
    public var activeStudioIds: [String]
    public var createdAt: Date
    public var updatedAt: Date
    public var status: String // "Planning", "In Production", "Complete"
    public var assetIds: [UUID]
    
    public init(
        id: UUID = UUID(),
        title: String,
        description: String,
        activeStudioIds: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        status: String = "In Production",
        assetIds: [UUID] = []
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.activeStudioIds = activeStudioIds
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.status = status
        self.assetIds = assetIds
    }
}
