// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import XCTest
@testable import AVDCore

final class UniversalIntegrationTests: XCTestCase {
    
    // MARK: - CLI Execution Engine Tests
    
    func testCLIExecutionEngineAllowlistRejection() async throws {
        let engine = CLIExecutionEngine.shared
        let res = try await engine.execute(binary: "rm", arguments: ["-rf", "/tmp/nonexistent"])
        XCTAssertFalse(res.success)
        XCTAssertTrue(res.error?.contains("not permitted") == true)
    }
    
    func testCLIExecutionEngineSafeCommandExecution() async throws {
        let engine = CLIExecutionEngine.shared
        let res = try await engine.execute(binary: "echo", arguments: ["Witness Integration Active"])
        XCTAssertTrue(res.success)
        XCTAssertEqual(res.output, "Witness Integration Active")
    }
    
    func testCLIExecutionEngineExitCodeReporting() async throws {
        let engine = CLIExecutionEngine.shared
        // git with invalid flag should exit non-zero and report failure
        let res = try await engine.execute(binary: "git", arguments: ["--nonexistent-flag-test-witness"])
        XCTAssertFalse(res.success)
        XCTAssertNotNil(res.error)
    }
    
    // MARK: - API Provider Registry Tests
    
    func testAPIProviderRegistryRegistrationAndLookup() {
        let registry = APIProviderRegistry.shared
        let endpoint = APIEndpointConfig(
            id: "test_endpoint",
            name: "Test Endpoint",
            baseURL: URL(string: "https://example.com/api")!
        )
        registry.registerEndpoint(endpoint)
        
        let retrieved = registry.getEndpoint(id: "test_endpoint")
        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.name, "Test Endpoint")
        XCTAssertTrue(registry.allEndpoints().contains(where: { $0.id == "test_endpoint" }))
    }
    
    // MARK: - MCP Bi-Directional Server Export Tests
    
    func testMCPServerManifestGeneration() {
        let mcp = MCPIntegrationLayer.shared
        let manifest = mcp.generateMCPManifest()
        
        XCTAssertEqual(manifest["protocolVersion"] as? String, "2024-11-05")
        guard let serverInfo = manifest["serverInfo"] as? [String: Any] else {
            XCTFail("serverInfo missing")
            return
        }
        XCTAssertEqual(serverInfo["name"] as? String, "Witness Universal Runtime")
        
        guard let tools = manifest["tools"] as? [[String: Any]] else {
            XCTFail("tools array missing")
            return
        }
        XCTAssertFalse(tools.isEmpty, "Tools must be exposed in MCP server manifest")
    }
    
    // MARK: - Unified Tool Orchestrator Tests
    
    func testUnifiedOrchestratorExecutesBuiltinTool() async throws {
        let orchestrator = UnifiedToolOrchestrator.shared
        let res = try await orchestrator.executeCapability(id: "system_status", arguments: [:])
        XCTAssertTrue(res.success)
        XCTAssertTrue(res.output.contains("Diagnostic"))
    }
}
