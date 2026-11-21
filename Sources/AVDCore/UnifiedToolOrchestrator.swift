// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class UnifiedToolOrchestrator: @unchecked Sendable {
    public static let shared = UnifiedToolOrchestrator()
    
    public let cliEngine = CLIExecutionEngine.shared
    public let apiRegistry = APIProviderRegistry.shared
    public let mcpLayer = MCPIntegrationLayer.shared
    public let toolRegistry = ToolRegistry.shared
    public let telemetry = OperationalTelemetry.shared
    
    private init() {
        registerUnifiedBridgeTools()
    }
    
    // MARK: - Execute Any Routed Capability
    
    public func executeCapability(
        id: String,
        arguments: [String: Any],
        context: [String: Any] = [:]
    ) async throws -> ToolExecutionResult {
        let taskId = UUID()
        telemetry.startTask(id: taskId, name: "Capability: \(id)", stage: .reasoning)
        
        // Check Built-in Tool Registry first
        if let tool = toolRegistry.tool(named: id) {
            telemetry.updateProgress(taskId: taskId, stage: .executing, narrative: "Executing native tool: \(tool.name)")
            do {
                let res = try await tool.handler(arguments)
                telemetry.finishTask(taskId: taskId, success: res.success, narrative: res.success ? "Native execution completed" : res.error)
                return res
            } catch {
                telemetry.finishTask(taskId: taskId, success: false, narrative: "Tool threw error: \(error)")
                throw error
            }
        }
        
        // Check MCP Discovered Tools
        let mcpTools = mcpLayer.allDiscoveredTools()
        if let mcpTool = mcpTools.first(where: { $0.id == id }) {
            telemetry.updateProgress(taskId: taskId, stage: .executing, narrative: "Dispatching to MCP tool: \(mcpTool.name)")
            let res = try await mcpTool.handler(arguments)
            telemetry.finishTask(taskId: taskId, success: res.success, narrative: res.output)
            return res
        }
        
        telemetry.finishTask(taskId: taskId, success: false, narrative: "Tool not found in Unified Catalogue")
        return ToolExecutionResult(success: false, output: "", error: "No capability registered with ID '\(id)'.")
    }
    
    // MARK: - Register High-Level Unified CLI & API Bridge Tools
    
    private func registerUnifiedBridgeTools() {
        // 1. unified_cli_exec
        toolRegistry.register(tool: ToolDefinition(
            id: "unified_cli_exec",
            name: "Universal CLI Exec",
            description: "Execute an approved developer CLI binary (git, swift, python3, uv, ffmpeg, node, etc.) with arguments",
            parameters: [
                ToolParameterSchema(name: "binary", type: "string", description: "Binary name from allowlist"),
                ToolParameterSchema(name: "arguments", type: "string", description: "JSON array string or space-separated arguments")
            ],
            requiredTier: .assist,
            requiresExplicitApproval: true,
            handler: { args in
                guard let binary = args["binary"] as? String else {
                    return ToolExecutionResult(success: false, output: "", error: "Missing 'binary' parameter")
                }
                var argList: [String] = []
                if let rawArgs = args["arguments"] as? String {
                    if let data = rawArgs.data(using: .utf8), let parsed = try? JSONDecoder().decode([String].self, from: data) {
                        argList = parsed
                    } else {
                        argList = rawArgs.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                    }
                }
                return try await CLIExecutionEngine.shared.execute(binary: binary, arguments: argList)
            }
        ))
        
        // 2. unified_api_request
        toolRegistry.register(tool: ToolDefinition(
            id: "unified_api_request",
            name: "Universal API Request",
            description: "Dispatch an HTTP request through a registered API Provider endpoint",
            parameters: [
                ToolParameterSchema(name: "endpoint_id", type: "string", description: "Registered endpoint ID (e.g. 'local_llm', 'huggingface')"),
                ToolParameterSchema(name: "path", type: "string", description: "Sub-path for request", required: false),
                ToolParameterSchema(name: "method", type: "string", description: "HTTP Method (GET, POST)", required: false)
            ],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { args in
                guard let endpointId = args["endpoint_id"] as? String else {
                    return ToolExecutionResult(success: false, output: "", error: "Missing 'endpoint_id' parameter")
                }
                let path = (args["path"] as? String) ?? ""
                let method = (args["method"] as? String) ?? "GET"
                return try await APIProviderRegistry.shared.executeRequest(endpointId: endpointId, path: path, method: method)
            }
        ))
    }
}
