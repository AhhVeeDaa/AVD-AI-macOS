// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import XCTest
@testable import AVDCore

final class WorkflowDAGAndVaultTests: XCTestCase {
    
    // MARK: - Keychain Vault Tests
    
    func testKeychainVaultStoreAndRetrieve() {
        let vault = KeychainVaultService.shared
        let testKey = "test_api_secret_\(UUID().uuidString)"
        let secretValue = "sk-ant-witness-super-secure-key-1.7.1"
        
        let stored = vault.storeSecret(key: testKey, secret: secretValue)
        XCTAssertTrue(stored, "Storing secret in Keychain must succeed")
        
        let retrieved = vault.getSecret(key: testKey)
        XCTAssertEqual(retrieved, secretValue, "Retrieved secret must match stored secret")
        
        let deleted = vault.deleteSecret(key: testKey)
        XCTAssertTrue(deleted, "Deleting secret must succeed")
        XCTAssertNil(vault.getSecret(key: testKey), "Secret should no longer exist after deletion")
    }
    
    // MARK: - Studio Workflow DAG Tests
    
    func testStudioWorkflowDAGExecutionOrder() {
        let node1 = WorkflowNode(name: "Creative Script", studioId: "creative", taskPrompt: "Write script")
        let node2 = WorkflowNode(name: "Soundtrack Gen", studioId: "music", taskPrompt: "Compose audio", dependencies: [node1.id])
        let node3 = WorkflowNode(name: "Film Assembly", studioId: "creative", taskPrompt: "Render final cut", dependencies: [node1.id, node2.id])
        
        var dag = StudioWorkflowGraph(title: "Cinematic Pipeline", description: "Automated production", nodes: [node1, node2, node3])
        
        // Stage 1: Only node 1 has no dependencies
        var executable = dag.nextExecutableNodes()
        XCTAssertEqual(executable.count, 1)
        XCTAssertEqual(executable.first?.id, node1.id)
        
        // Complete node 1
        dag.updateNodeStatus(id: node1.id, status: .completed, output: "Script finished")
        
        // Stage 2: Node 2 is now executable (Node 3 still waiting on Node 2)
        executable = dag.nextExecutableNodes()
        XCTAssertEqual(executable.count, 1)
        XCTAssertEqual(executable.first?.id, node2.id)
        
        // Complete node 2
        dag.updateNodeStatus(id: node2.id, status: .completed, output: "Audio finished")
        
        // Stage 3: Node 3 is now executable
        executable = dag.nextExecutableNodes()
        XCTAssertEqual(executable.count, 1)
        XCTAssertEqual(executable.first?.id, node3.id)
        
        // Complete node 3
        dag.updateNodeStatus(id: node3.id, status: .completed, output: "Final render ready")
        XCTAssertTrue(dag.isComplete, "DAG should report complete when all nodes finish")
    }
}
