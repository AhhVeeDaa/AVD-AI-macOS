// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import XCTest
@testable import AVDCore

final class ConstantComputingTests: XCTestCase {
    
    override func setUp() {
        super.setUp()
    }
    
    // MARK: - Layer 1: Contextual Kernel Tests
    
    func testContextualKernelSetAndGet() {
        let kernel = ContextualKernel.shared
        let testKey = "test_continuity_key_\(UUID().uuidString)"
        let testVal = "Witness v1.7.1 Constant Computing Intent"
        
        kernel.setContext(key: testKey, value: testVal, provenance: .confirmedFact, confidence: 0.95)
        
        let retrieved = kernel.getContext(key: testKey)
        XCTAssertNotNil(retrieved, "Stored context item must be retrievable")
        XCTAssertEqual(retrieved?.value, testVal)
        XCTAssertEqual(retrieved?.provenance, .confirmedFact)
        XCTAssertEqual(retrieved?.confidence, 0.95)
        XCTAssertFalse(retrieved?.isStale ?? true)
        
        // Clean up
        if let id = retrieved?.id {
            kernel.deleteContext(id: id)
            XCTAssertNil(kernel.getContext(key: testKey))
        }
    }
    
    func testProjectContextIsolation() {
        let kernel = ContextualKernel.shared
        let projectA = UUID()
        let projectB = UUID()
        
        kernel.setContext(key: "target_genre", value: "Cyberpunk Noir", projectId: projectA)
        kernel.setContext(key: "target_genre", value: "Documentary", projectId: projectB)
        
        let itemsA = kernel.getProjectContext(projectId: projectA)
        let itemsB = kernel.getProjectContext(projectId: projectB)
        
        XCTAssertTrue(itemsA.contains(where: { $0.value == "Cyberpunk Noir" }))
        XCTAssertFalse(itemsA.contains(where: { $0.value == "Documentary" }))
        
        XCTAssertTrue(itemsB.contains(where: { $0.value == "Documentary" }))
        XCTAssertFalse(itemsB.contains(where: { $0.value == "Cyberpunk Noir" }))
    }
    
    func testMarkStaleContext() {
        let kernel = ContextualKernel.shared
        let key = "stale_test_\(UUID().uuidString)"
        kernel.setContext(key: key, value: "Old context", provenance: .hypothesis)
        
        guard let item = kernel.getContext(key: key) else {
            XCTFail("Context item should exist")
            return
        }
        
        kernel.markStale(id: item.id)
        let updated = kernel.getContext(key: key)
        XCTAssertTrue(updated?.isStale == true)
        
        kernel.deleteContext(id: item.id)
    }
    
    // MARK: - Layer 2: Predictive Operations Engine Tests
    
    func testPredictiveEngineMissingModelConnectionAlert() {
        let engine = PredictiveOperationsEngine.shared
        let predictions = engine.evaluatePredictions(
            activeProjects: [],
            studios: [],
            hardwareFreeMemoryMB: 8192,
            diskFreeSpaceGB: 100,
            modelConnected: false
        )
        
        XCTAssertTrue(predictions.contains(where: { $0.impact == .blocker && $0.title.contains("LLM Backend Offline") }))
    }
    
    func testPredictiveEngineMemoryPressureForecast() {
        let engine = PredictiveOperationsEngine.shared
        let predictions = engine.evaluatePredictions(
            activeProjects: [],
            studios: [],
            hardwareFreeMemoryMB: 1024, // < 2048 MB
            diskFreeSpaceGB: 50,
            modelConnected: true
        )
        
        XCTAssertTrue(predictions.contains(where: { $0.impact == .high && $0.title.contains("Memory Pressure") }))
    }
    
    func testPredictiveEngineDismissal() {
        let engine = PredictiveOperationsEngine.shared
        let predictions = engine.evaluatePredictions(
            activeProjects: [],
            studios: [],
            hardwareFreeMemoryMB: 1024,
            diskFreeSpaceGB: 50,
            modelConnected: true
        )
        
        if let target = predictions.first {
            engine.dismissPrediction(id: target.id)
            let active = engine.allActivePredictions()
            XCTAssertFalse(active.contains(where: { $0.id == target.id }))
        }
    }
    
    // MARK: - Truthful Execution Telemetry Tests
    
    func testOperationalTelemetryLifecycle() {
        let telemetry = OperationalTelemetry.shared
        let taskId = UUID()
        
        telemetry.startTask(id: taskId, name: "Film Script Generation", stage: .reasoning)
        
        var active = telemetry.allActiveRecords()
        XCTAssertTrue(active.contains(where: { $0.taskId == taskId && $0.stage == .reasoning }))
        
        telemetry.updateProgress(taskId: taskId, stage: .executing, measurableProgress: 0.5)
        active = telemetry.allActiveRecords()
        let rec = active.first(where: { $0.taskId == taskId })
        XCTAssertEqual(rec?.stage, .executing)
        XCTAssertEqual(rec?.measurableProgress, 0.5)
        
        telemetry.finishTask(taskId: taskId, success: true)
        active = telemetry.allActiveRecords()
        XCTAssertFalse(active.contains(where: { $0.taskId == taskId }), "Finished task should not be in active records")
    }
    
    // MARK: - Constant Computing Operating Profile Tests
    
    func testConstantComputingOperatingProfilePersistence() {
        let kernel = ConstantComputingKernel.shared
        
        kernel.setProfile(.efficient)
        XCTAssertEqual(kernel.getProfile(), .efficient)
        
        kernel.setProfile(.intensive)
        XCTAssertEqual(kernel.getProfile(), .intensive)
        
        kernel.setProfile(.balanced)
        XCTAssertEqual(kernel.getProfile(), .balanced)
    }
}
