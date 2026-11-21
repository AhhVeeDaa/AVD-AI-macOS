// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

// MARK: - Integration Route Types
public enum ToolSourceType: String, Codable, CaseIterable, Sendable {
    case builtIn = "BUILT_IN"
    case api = "API"
    case cli = "CLI"
    case mcp = "MCP"
}

public enum ToolOperationalEffect: String, Codable, CaseIterable, Sendable {
    case readOnly = "READ_ONLY"
    case stateAltering = "STATE_ALTERING"
    case destructive = "DESTRUCTIVE"
}

// MARK: - API Provider Configuration
public struct APIEndpointConfig: Identifiable, Codable, Sendable {
    public let id: String
    public var name: String
    public var baseURL: URL
    public var authType: String // "bearer", "apiKey", "basic", "none"
    public var customHeaders: [String: String]
    public var timeoutSeconds: TimeInterval
    public var isEnabled: Bool
    
    public init(
        id: String,
        name: String,
        baseURL: URL,
        authType: String = "bearer",
        customHeaders: [String: String] = [:],
        timeoutSeconds: TimeInterval = 30.0,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.authType = authType
        self.customHeaders = customHeaders
        self.timeoutSeconds = timeoutSeconds
        self.isEnabled = isEnabled
    }
}

// MARK: - CLI Tool Definition
public struct CLIToolConfig: Identifiable, Codable, Sendable {
    public let id: String
    public var binaryName: String
    public var allowedSubcommands: [String]
    public var defaultWorkingDirectory: String?
    public var timeoutSeconds: TimeInterval
    public var isRestricted: Bool
    
    public init(
        id: String,
        binaryName: String,
        allowedSubcommands: [String] = [],
        defaultWorkingDirectory: String? = nil,
        timeoutSeconds: TimeInterval = 60.0,
        isRestricted: Bool = true
    ) {
        self.id = id
        self.binaryName = binaryName
        self.allowedSubcommands = allowedSubcommands
        self.defaultWorkingDirectory = defaultWorkingDirectory
        self.timeoutSeconds = timeoutSeconds
        self.isRestricted = isRestricted
    }
}

// MARK: - MCP Transport and Server Definitions
public enum MCPTransportType: String, Codable, CaseIterable, Sendable {
    case stdio = "STDIO"
    case sse = "SSE"
}

public struct MCPServerConfig: Identifiable, Codable, Sendable {
    public let id: String
    public var name: String
    public var transport: MCPTransportType
    public var command: String? // for stdio
    public var arguments: [String]? // for stdio
    public var serverURL: URL? // for SSE/HTTP
    public var environment: [String: String]?
    public var isEnabled: Bool
    public var autoApproveReadOnly: Bool
    
    public init(
        id: String,
        name: String,
        transport: MCPTransportType = .stdio,
        command: String? = nil,
        arguments: [String]? = nil,
        serverURL: URL? = nil,
        environment: [String: String]? = nil,
        isEnabled: Bool = true,
        autoApproveReadOnly: Bool = false
    ) {
        self.id = id
        self.name = name
        self.transport = transport
        self.command = command
        self.arguments = arguments
        self.serverURL = serverURL
        self.environment = environment
        self.isEnabled = isEnabled
        self.autoApproveReadOnly = autoApproveReadOnly
    }
}

// MARK: - Unified Capability Descriptor
public struct UnifiedCapability: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let sourceType: ToolSourceType
    public let effect: ToolOperationalEffect
    public let parameters: [ToolParameterSchema]
    public let requiresApproval: Bool
    public let handler: @Sendable ([String: Any]) async throws -> ToolExecutionResult
    
    public init(
        id: String,
        name: String,
        description: String,
        sourceType: ToolSourceType,
        effect: ToolOperationalEffect = .readOnly,
        parameters: [ToolParameterSchema] = [],
        requiresApproval: Bool = false,
        handler: @escaping @Sendable ([String: Any]) async throws -> ToolExecutionResult
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.sourceType = sourceType
        self.effect = effect
        self.parameters = parameters
        self.requiresApproval = requiresApproval
        self.handler = handler
    }
}
