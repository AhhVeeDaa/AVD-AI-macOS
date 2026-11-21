// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import XCTest
@testable import AVDCore

final class StudioEcosystemTests: XCTestCase {
    
    func testStudioRegistryInitialization() {
        let registry = StudioRegistry.shared
        let studios = registry.allStudios()
        
        XCTAssertGreaterThanOrEqual(studios.count, 8, "Expected at least 8 registered studios")
        
        let studioIds = Set(studios.map { $0.id })
        XCTAssertTrue(studioIds.contains("creative"))
        XCTAssertTrue(studioIds.contains("music"))
        XCTAssertTrue(studioIds.contains("design"))
        XCTAssertTrue(studioIds.contains("publishing"))
        XCTAssertTrue(studioIds.contains("software"))
        XCTAssertTrue(studioIds.contains("research"))
        XCTAssertTrue(studioIds.contains("3d"))
        XCTAssertTrue(studioIds.contains("business"))
    }
    
    func testNaturalLanguageIntentRouting() {
        let registry = StudioRegistry.shared
        
        // 1. Film intent
        let filmRoute = registry.routeIntent(query: "Please render a cinematic sci-fi movie scene")
        XCTAssertNotNil(filmRoute)
        XCTAssertEqual(filmRoute?.studio.id, "creative")
        
        // 2. Music intent
        let musicRoute = registry.routeIntent(query: "Compose an original binaural score and soundtrack")
        XCTAssertNotNil(musicRoute)
        XCTAssertEqual(musicRoute?.studio.id, "music")
        
        // 3. Design intent
        let designRoute = registry.routeIntent(query: "Create a theatrical movie poster with futuristic typography")
        XCTAssertNotNil(designRoute)
        XCTAssertEqual(designRoute?.studio.id, "design")
        
        // 4. Publishing intent
        let pubRoute = registry.routeIntent(query: "Format the production screenplay and dossier into a document")
        XCTAssertNotNil(pubRoute)
        XCTAssertEqual(pubRoute?.studio.id, "publishing")
    }
    
    func testTaskLifecycleInActivityCentre() {
        let registry = StudioRegistry.shared
        let taskId = UUID()
        
        let task = StudioTaskRecord(
            id: taskId,
            name: "Test Soundtrack Render",
            studioId: "music",
            status: .running,
            progress: 0.25,
            statusDescription: "Synthesizing audio stems"
        )
        registry.recordTask(task)
        
        // Verify recorded
        let tasks = registry.allTasks()
        XCTAssertTrue(tasks.contains(where: { $0.id == taskId }))
        
        // Update task
        registry.updateTask(id: taskId, status: .completed, progress: 1.0, description: "Audio mastered")
        
        let updatedTasks = registry.allTasks()
        let found = updatedTasks.first(where: { $0.id == taskId })
        XCTAssertEqual(found?.status, .completed)
        XCTAssertEqual(found?.progress, 1.0)
        XCTAssertNotNil(found?.completedAt)
    }
    
    func testUnifiedAssetRegistration() {
        let registry = StudioRegistry.shared
        let assetId = UUID()
        
        let asset = UnifiedAsset(
            id: assetId,
            name: "Test Film Master",
            type: .video,
            studioId: "creative",
            filePath: "/tmp/test_film.mp4",
            fileSizeBytes: 1024,
            metadata: ["Resolution": "1920x1080"],
            tags: ["Test", "Master"]
        )
        registry.recordAsset(asset)
        
        let assets = registry.allAssets()
        XCTAssertTrue(assets.contains(where: { $0.id == assetId }))
    }

    // MARK: - Studio SDK Dynamic Registration & Execution Test
    
    struct MockStudio: WitnessStudio {
        var manifest: StudioManifest {
            StudioManifest(
                id: "mock_spatial",
                name: "Mock Spatial Studio",
                description: "Test spatial rendering studio",
                category: .interactive,
                iconName: "cube.fill",
                capabilities: ["Spatial Audio Synthesis", "USDZ Export"]
            )
        }
        
        func configure() async throws {}
        func healthCheck() async -> StudioHealth { .ready }
        
        func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
            let asset = UnifiedAsset(
                name: "Mock Spatial Render",
                type: .video,
                studioId: "mock_spatial",
                filePath: "/tmp/mock_spatial.usdz"
            )
            return StudioResult(
                success: true,
                outputSummary: "Rendered mock spatial asset for \(task.name)",
                producedAssets: [asset]
            )
        }
        
        func cancel(taskID: UUID) async {}
    }
    
    func testDynamicStudioRegistrationAndExecution() async throws {
        let registry = StudioRegistry.shared
        let mock = MockStudio()
        
        // 1. Register dynamically without modifying central app code
        registry.registerStudio(mock)
        
        // Allow queue.async to complete
        try await Task.sleep(nanoseconds: 50_000_000)
        
        let found = registry.studio(byId: "mock_spatial")
        XCTAssertNotNil(found, "Dynamic studio must be discoverable in registry")
        XCTAssertEqual(found?.name, "Mock Spatial Studio")
        
        // 2. Dispatch task through unified execution interface
        let task = StudioTask(name: "Generate Spatial Mesh", prompt: "Create a 3D procedural wireframe")
        let context = StudioContext(workingDirectory: URL(fileURLWithPath: "/tmp"))
        
        let result = try await registry.executeStudioTask(studioId: "mock_spatial", task: task, context: context)
        XCTAssertTrue(result.success)
        XCTAssertEqual(result.producedAssets.count, 1)
        
        // 3. Verify task was recorded in Activity Centre
        let tasks = registry.allTasks()
        let taskRecord = tasks.first { $0.id == task.id }
        XCTAssertNotNil(taskRecord)
        XCTAssertEqual(taskRecord?.status, .completed)
        XCTAssertEqual(taskRecord?.progress, 1.0)
        
        // 4. Verify produced asset was registered in Unified Asset Library
        let assets = registry.allAssets()
        XCTAssertTrue(assets.contains { $0.name == "Mock Spatial Render" })
    }

    // MARK: - Witness Studio Extension Platform (External Package Discovery & Execution)
    
    func testExternalPluginManagerDiscoveryAndExecution() async throws {
        let pluginManager = StudioPluginManager.shared
        pluginManager.scanAndRegisterExtensions()
        
        let plugins = pluginManager.installedPlugins()
        XCTAssertTrue(plugins.contains { $0.id == "spatial" }, "SpatialStudio must be discovered from Application Support/Witness/Extensions")
        
        let spatialPlugin = plugins.first { $0.id == "spatial" }
        XCTAssertEqual(spatialPlugin?.name, "Spatial & Procedural Mesh Studio")
        XCTAssertEqual(spatialPlugin?.entrypoint, "bin/generate_mesh.sh")
        XCTAssertTrue(spatialPlugin?.compatibility.allowedPermissions.contains(.executeProcess) ?? false)
        
        // 1. Verify manifest validation passes
        let extURL = pluginManager.extensionsDirectory.appendingPathComponent("SpatialStudio")
        let validation = StudioManifestValidator.shared.validate(manifest: spatialPlugin!, packageDirectory: extURL)
        XCTAssertTrue(validation.isValid)
        XCTAssertTrue(validation.errors.isEmpty)
        
        // 2. Execute actual external task through Supervisor
        let taskId = UUID()
        let task = StudioTask(id: taskId, name: "Generate Geodesic Coordinate Mesh", prompt: "Compute 3D geodesic spatial mesh")
        let outputDir = URL(fileURLWithPath: "/tmp/witness_spatial_output")
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        
        let context = StudioContext(projectId: "WITNESS-IPT-2026-001", workingDirectory: outputDir)
        
        let result = try await StudioRegistry.shared.executeStudioTask(studioId: "spatial", task: task, context: context)
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.outputSummary.contains("[SpatialStudio] Successfully rendered Wavefront OBJ mesh"))
        
        // 3. Confirm real OBJ asset is registered in Asset Library
        let assets = StudioRegistry.shared.allAssets()
        XCTAssertTrue(assets.contains { $0.filePath.contains("spatial_lattice.obj") })
        
        // 4. Verify Task progress logged in Activity Centre
        let tasks = StudioRegistry.shared.allTasks()
        let executedTask = tasks.first { $0.id == taskId }
        XCTAssertNotNil(executedTask)
        XCTAssertEqual(executedTask?.status, .completed)
        
        // 5. Test Disable & Enable lifecycle
        pluginManager.disableExtension(id: "spatial")
        let disabledStudio = StudioRegistry.shared.studio(byId: "spatial")
        XCTAssertEqual(disabledStudio?.status, .disabled)
        
        pluginManager.enableExtension(id: "spatial")
        let enabledStudio = StudioRegistry.shared.studio(byId: "spatial")
        XCTAssertEqual(enabledStudio?.status, .ready)
    }
}
