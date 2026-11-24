// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import XCTest
@testable import AVDCore

final class VoiceAndTemporalTests: XCTestCase {
    
    // MARK: - 1. Temporal Clock Context Tests
    
    func testSystemTemporalContextReturnsVerifiedOSClock() {
        let temporal = SystemContextService.shared.getCurrentContext()
        XCTAssertFalse(temporal.formattedDate.isEmpty, "Formatted date must not be empty")
        XCTAssertFalse(temporal.formattedTime.isEmpty, "Formatted time must not be empty")
        XCTAssertFalse(temporal.timeZoneIdentifier.isEmpty, "Time zone must be reported")
        XCTAssertFalse(temporal.utcDateString.isEmpty, "UTC string must be reported")
        XCTAssertTrue(temporal.promptDescription.contains("REAL-TIME SYSTEM CLOCK"), "Prompt description must contain verified clock label")
    }
    
    // MARK: - 2. Voice Replay & Preference Tests
    
    @MainActor
    func testVoiceManagerVoiceSelectionPersistence() {
        let voiceManager = VoiceManager.shared
        if let firstVoice = voiceManager.availableVoices.first {
            voiceManager.setVoice(identifier: firstVoice.identifier)
            XCTAssertEqual(voiceManager.selectedVoiceIdentifier, firstVoice.identifier)
            XCTAssertEqual(UserDefaults.standard.string(forKey: "witness_selected_voice_id"), firstVoice.identifier)
        }
    }
    
    // MARK: - 3. External Model Bridge Registration Tests
    
    func testExternalModelBridgeRegistrationAndAudit() {
        let bridge = ExternalModelBridge.shared
        let providerId = "test_prov_\(UUID().uuidString.prefix(8))"
        let prov = ExternalModelProvider(
            id: String(providerId),
            name: "Test Unit Provider",
            connectionType: .api,
            endpointURL: "https://api.test.com/v1",
            selectedModel: "test-model"
        )
        
        bridge.registerProvider(prov)
        let retrieved = bridge.provider(byId: String(providerId))
        XCTAssertNotNil(retrieved, "Registered provider must be retrievable")
        XCTAssertEqual(retrieved?.name, "Test Unit Provider")
        
        bridge.removeProvider(id: String(providerId))
        XCTAssertNil(bridge.provider(byId: String(providerId)), "Removed provider must be gone")
    }

    // MARK: - 4. Discovered Capabilities & Visual Art Studio Tests

    func testDiscoveredCapabilitiesAndVisualArtStudio() async throws {
        // 1. Device Discovery
        let discovery = DeviceDiscoveryService.shared
        let caps = await discovery.performDiscovery()
        XCTAssertFalse(caps.isEmpty, "Discovery should find local apps or CLI tools")
        
        // 2. Visual Art & Diffusion Studio
        let studios = StudioRegistry.shared.allStudios()
        XCTAssertTrue(studios.contains(where: { $0.id == "visual_art" }), "Visual Art & Diffusion Studio should be registered")
        
        // 3. Tool Registry
        let tools = ToolRegistry.shared.allTools()
        XCTAssertTrue(tools.contains(where: { $0.id == "list_discovered_capabilities" }))
        XCTAssertTrue(tools.contains(where: { $0.id == "draw_things_art_generate" }))
        
        // 4. Intent routing
        let route = StudioRegistry.shared.routeIntent(query: "generate a painting with Draw Things in Renaissance style")
        XCTAssertNotNil(route)
        XCTAssertEqual(route?.studio.id, "visual_art")
    }
}
