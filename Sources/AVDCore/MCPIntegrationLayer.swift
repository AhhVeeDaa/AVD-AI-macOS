// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class MCPIntegrationLayer: @unchecked Sendable {
    public static let shared = MCPIntegrationLayer()
    
    private let queue = DispatchQueue(label: "com.awitness.mcplayer", attributes: .concurrent)
    private var servers: [String: MCPServerConfig] = [:]
    private var discoveredTools: [String: UnifiedCapability] = [:]
    private let storageURL: URL
    
    private init() {
        self.storageURL = WitnessPaths.configuration.appendingPathComponent("mcp_servers.json")
        loadServers()
    }
    
    // MARK: - Server Management
    
    public func registerServer(_ config: MCPServerConfig) {
        queue.sync(flags: .barrier) {
            self.servers[config.id] = config
            self.saveServers()
        }
    }
    
    public func removeServer(id: String) {
        queue.sync(flags: .barrier) {
            self.servers.removeValue(forKey: id)
            self.saveServers()
        }
    }
    
    public func allServers() -> [MCPServerConfig] {
        queue.sync { Array(self.servers.values).sorted(by: { $0.name < $1.name }) }
    }
    
    // MARK: - Discovery & Capability Registration
    
    public func registerDiscoveredTool(_ tool: UnifiedCapability) {
        queue.sync(flags: .barrier) {
            self.discoveredTools[tool.id] = tool
        }
    }
    
    public func allDiscoveredTools() -> [UnifiedCapability] {
        queue.sync { Array(self.discoveredTools.values).sorted(by: { $0.id < $1.id }) }
    }
    
    // MARK: - Bi-Directional: Expose Witness approved tools as MCP Server protocol response
    
    public func generateMCPManifest() -> [String: Any] {
        let tools = ToolRegistry.shared.allTools()
        let toolDefinitions: [[String: Any]] = tools.map { t in
            var properties: [String: Any] = [:]
            var required: [String] = []
            
            for param in t.parameters {
                properties[param.name] = [
                    "type": param.type,
                    "description": param.description
                ]
                if param.required { required.append(param.name) }
            }
            
            return [
                "name": t.id,
                "description": t.description,
                "inputSchema": [
                    "type": "object",
                    "properties": properties,
                    "required": required
                ]
            ]
        }
        
        return [
            "protocolVersion": "2024-11-05",
            "serverInfo": [
                "name": "Witness Universal Runtime",
                "version": "1.7.1"
            ],
            "capabilities": [
                "tools": [
                    "listChanged": false
                ]
            ],
            "tools": toolDefinitions
        ]
    }
    
    private func saveServers() {
        let items = Array(self.servers.values)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
    
    private func loadServers() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let items = try? JSONDecoder().decode([MCPServerConfig].self, from: data) else {
            return
        }
        for s in items { self.servers[s.id] = s }
    }
}
