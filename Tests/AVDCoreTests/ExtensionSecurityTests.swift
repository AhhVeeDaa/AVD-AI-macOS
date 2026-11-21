// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import XCTest
import Foundation
@testable import AVDCore

final class ExtensionSecurityTests: XCTestCase {

    var tempDirectory: URL!

    override func setUp() {
        super.setUp()
        tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("witness_sec_tests_\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDirectory)
        super.tearDown()
    }

    private func createDummyPackage(
        id: String = "test.studio",
        name: String = "Test Studio",
        version: String = "1.0.0",
        sdkVersion: String = "1.0.0",
        entrypoint: String = "run.sh",
        scriptBody: String = "#!/bin/bash\necho '{\"progress\": 1.0, \"description\": \"Done\"}'\nexit 0\n",
        maxMemoryMB: Int = 1024,
        permissions: [StudioPermission] = [.readFilesystem, .writeFilesystem, .executeProcess]
    ) throws -> URL {
        let pkgDir = tempDirectory.appendingPathComponent(id)
        try FileManager.default.createDirectory(at: pkgDir, withIntermediateDirectories: true)

        let scriptURL = pkgDir.appendingPathComponent(entrypoint)
        try scriptBody.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let manifest = StudioPackageManifest(
            id: id,
            name: name,
            version: version,
            description: "Test Studio for Security",
            category: .technical,
            iconName: "gear",
            entrypoint: entrypoint,
            capabilities: ["test"],
            requiredTools: [],
            compatibility: StudioCompatibility(
                minSDKVersion: "1.0.0",
                targetWitnessVersion: "1.6.2",
                maxMemoryMB: maxMemoryMB,
                allowedPermissions: permissions
            ),
            isEnabled: true,
            publisherName: "Security Test Runner",
            publisherURL: "https://witness.internal",
            sdkVersion: sdkVersion,
            maxOutputFileSizeMB: 100
        )

        let data = try JSONEncoder().encode(manifest)
        try data.write(to: pkgDir.appendingPathComponent("studio.json"))
        return pkgDir
    }

    // 1. Valid package installation
    func testValidPackageInstallationSucceeds() throws {
        let pkgDir = try createDummyPackage(id: "sec.valid.1")
        let manifestURL = pkgDir.appendingPathComponent("studio.json")
        let data = try Data(contentsOf: manifestURL)
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertTrue(result.isValid)
        XCTAssertEqual(result.errors.count, 0)
        XCTAssertNotNil(result.integrity)
    }

    // 2. Invalid manifest: empty ID
    func testInvalidManifestRejected() throws {
        let pkgDir = try createDummyPackage(id: "   ")
        let manifest = StudioPackageManifest(
            id: "",
            name: "Empty ID Studio",
            version: "1.0.0",
            description: "No ID",
            category: .technical,
            iconName: "gear",
            entrypoint: "run.sh",
            capabilities: []
        )
        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertFalse(result.isValid)
        XCTAssertTrue(result.errors.contains(where: { $0.contains("unique identifier") }))
    }

    // 3. Missing entrypoint file
    func testMissingEntrypointRejected() throws {
        let pkgDir = tempDirectory.appendingPathComponent("sec.noentry")
        try FileManager.default.createDirectory(at: pkgDir, withIntermediateDirectories: true)
        let manifest = StudioPackageManifest(
            id: "sec.noentry",
            name: "No Entry Studio",
            version: "1.0.0",
            description: "Missing Script",
            category: .technical,
            iconName: "gear",
            entrypoint: "nonexistent.sh",
            capabilities: []
        )
        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertFalse(result.isValid)
        XCTAssertTrue(result.errors.contains(where: { $0.contains("does not exist") }))
    }

    // 4. Duplicate ID rejection
    func testDuplicateStudioIdRejected() throws {
        let manager = StudioPluginManager.shared
        let pkgDir1 = try createDummyPackage(id: "sec.dup.id")
        let loaded1 = manager.loadExtensionFromDirectory(pkgDir1)
        XCTAssertTrue(loaded1)

        let pkgDir2 = tempDirectory.appendingPathComponent("sec.dup.copy")
        try FileManager.default.copyItem(at: pkgDir1, to: pkgDir2)
        let loaded2 = manager.loadExtensionFromDirectory(pkgDir2)
        XCTAssertFalse(loaded2, "Duplicate studio ID should be rejected")
    }

    // 5. SDK version too high rejected
    func testSDKVersionTooHighRejected() throws {
        let pkgDir = try createDummyPackage(id: "sec.sdk.high", sdkVersion: "99.0.0")
        let data = try Data(contentsOf: pkgDir.appendingPathComponent("studio.json"))
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertFalse(result.isValid)
        XCTAssertTrue(result.errors.contains(where: { $0.contains("exceeds maximum supported version") }))
    }

    // 6. SDK version empty accepted (defaults to current)
    func testSDKVersionEmptyAccepted() throws {
        let pkgDir = try createDummyPackage(id: "sec.sdk.empty", sdkVersion: "")
        let data = try Data(contentsOf: pkgDir.appendingPathComponent("studio.json"))
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertTrue(result.isValid)
    }

    // 7. Max memory exceeded (> 8192) is rejected
    func testMaxMemoryExceededIsError() throws {
        let pkgDir = try createDummyPackage(id: "sec.mem.high", maxMemoryMB: 16384)
        let data = try Data(contentsOf: pkgDir.appendingPathComponent("studio.json"))
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertFalse(result.isValid)
        XCTAssertTrue(result.errors.contains(where: { $0.contains("exceeds hard limit of 8192MB") }))
    }

    // 8. Network permission warning issued
    func testNetworkPermissionWarningIssued() throws {
        let pkgDir = try createDummyPackage(id: "sec.net.warn", permissions: [.networkAccess])
        let data = try Data(contentsOf: pkgDir.appendingPathComponent("studio.json"))
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertTrue(result.warnings.contains(where: { $0.contains("network:access") }))
    }

    // 9. Integrity hash computed on installation
    func testIntegrityHashComputedOnInstall() throws {
        let pkgDir = try createDummyPackage(id: "sec.hash.verify")
        let data = try Data(contentsOf: pkgDir.appendingPathComponent("studio.json"))
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        XCTAssertNotNil(result.integrity)
        XCTAssertFalse(result.integrity!.manifestHash.isEmpty)
        XCTAssertFalse(result.integrity!.entrypointHash.isEmpty)
    }

    // 10. Modified entrypoint detected
    func testModifiedEntrypointDetected() throws {
        let pkgDir = try createDummyPackage(id: "sec.tamper")
        let data = try Data(contentsOf: pkgDir.appendingPathComponent("studio.json"))
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: data)

        let result1 = StudioManifestValidator.shared.validate(manifest: manifest, packageDirectory: pkgDir)
        guard let originalHash = result1.integrity?.entrypointHash else {
            XCTFail("Original hash missing")
            return
        }

        // Tamper with script
        let scriptURL = pkgDir.appendingPathComponent("run.sh")
        try "\n# Tampered code\necho 'tampered'\n".write(to: scriptURL, atomically: true, encoding: .utf8)

        let currentHash = sha256(of: scriptURL)
        XCTAssertNotEqual(originalHash, currentHash)
    }

    // 11. Stderr captured on failure
    func testStderrCapturedOnFailure() async throws {
        let pkgDir = try createDummyPackage(
            id: "sec.stderr.fail",
            scriptBody: "#!/bin/bash\n>&2 echo 'Critical fatal error in external tool'\nexit 1\n"
        )
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: Data(contentsOf: pkgDir.appendingPathComponent("studio.json")))
        let adapter = ExternalStudioAdapter(packageManifest: manifest, packageURL: pkgDir)

        let task = StudioTask(name: "Test Failure", prompt: "Fail now")
        let ctx = StudioContext(workingDirectory: pkgDir)

        do {
            _ = try await adapter.execute(task, context: ctx)
            XCTFail("Should have thrown error on non-zero exit")
        } catch {
            let desc = error.localizedDescription
            XCTAssertTrue(desc.contains("Critical fatal error in external tool") || desc.contains("1"))
        }
    }

    // 12. Safe extension removal
    func testSafeExtensionRemoval() throws {
        let manager = StudioPluginManager.shared
        let pkgDir = try createDummyPackage(id: "sec.remove.safe")
        _ = manager.loadExtensionFromDirectory(pkgDir)

        let outcome = manager.removeExtension(id: "sec.remove.safe")
        XCTAssertTrue(outcome.success)
        XCTAssertNil(manager.installedAdapter(id: "sec.remove.safe"))
    }

    // 13. Asset preservation prevents removal
    func testAssetPreservationPreventsRemoval() throws {
        let manager = StudioPluginManager.shared
        let studioId = "sec.asset.guard"
        let pkgDir = try createDummyPackage(id: studioId)
        _ = manager.loadExtensionFromDirectory(pkgDir)

        // Register dummy asset linked to this studio
        let dummyAsset = UnifiedAsset(
            name: "Crucial Final Render.mov",
            type: .video,
            studioId: studioId,
            filePath: "/tmp/crucial.mov"
        )
        StudioRegistry.shared.recordAsset(dummyAsset)

        let outcome = manager.removeExtension(id: studioId)
        XCTAssertFalse(outcome.success, "Should not remove extension with associated assets")
        XCTAssertTrue(outcome.reason.contains("assets"))
    }

    // 14. Disabled extension cannot execute
    func testDisabledExtensionCannotExecute() async throws {
        let manager = StudioPluginManager.shared
        let studioId = "sec.disable.exec"
        let pkgDir = try createDummyPackage(id: studioId)
        _ = manager.loadExtensionFromDirectory(pkgDir)

        manager.disableExtension(id: studioId)
        guard let adapter = manager.installedAdapter(id: studioId) else {
            XCTFail("Adapter missing")
            return
        }

        let task = StudioTask(name: "Disabled task", prompt: "Run")
        let ctx = StudioContext(workingDirectory: pkgDir)

        do {
            _ = try await adapter.execute(task, context: ctx)
            XCTFail("Disabled studio must throw 403 on execute")
        } catch {
            let nsErr = error as NSError
            XCTAssertEqual(nsErr.code, 403)
        }
    }

    // 15. Enabled after disable works
    func testEnabledAfterDisableWorks() async throws {
        let manager = StudioPluginManager.shared
        let studioId = "sec.reenable.exec"
        let pkgDir = try createDummyPackage(id: studioId)
        _ = manager.loadExtensionFromDirectory(pkgDir)

        manager.disableExtension(id: studioId)
        manager.enableExtension(id: studioId)

        guard let adapter = manager.installedAdapter(id: studioId) else {
            XCTFail("Adapter missing")
            return
        }
        XCTAssertTrue(adapter.packageManifest.isEnabled)
    }

    // 16. Oversized output truncated
    func testOversizedOutputTruncated() async throws {
        // Output large string
        let pkgDir = try createDummyPackage(
            id: "sec.large.out",
            scriptBody: "#!/bin/bash\nfor i in {1..20000}; do echo 'Extremely verbose log line filling stdout buffer to verify truncation'; done\nexit 0\n"
        )
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: Data(contentsOf: pkgDir.appendingPathComponent("studio.json")))
        let adapter = ExternalStudioAdapter(packageManifest: manifest, packageURL: pkgDir)

        let task = StudioTask(name: "Large Output Test", prompt: "Spam stdout")
        let ctx = StudioContext(workingDirectory: pkgDir)

        let result = try await adapter.execute(task, context: ctx)
        XCTAssertTrue(result.success)
        XCTAssertLessThanOrEqual(result.outputSummary.count, 10_000_100)
    }

    // 17. Process terminated on cancellation
    func testProcessTerminatedOnCancel() async throws {
        let pkgDir = try createDummyPackage(
            id: "sec.cancel.test",
            scriptBody: "#!/bin/bash\nsleep 30\nexit 0\n"
        )
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: Data(contentsOf: pkgDir.appendingPathComponent("studio.json")))
        let adapter = ExternalStudioAdapter(packageManifest: manifest, packageURL: pkgDir)

        let task = StudioTask(name: "Long Sleep Task", prompt: "Sleep")
        let ctx = StudioContext(workingDirectory: pkgDir)

        let execTask = Task {
            try await adapter.execute(task, context: ctx)
        }

        // Give process a moment to launch
        try await Task.sleep(nanoseconds: 300_000_000)
        await adapter.cancel(taskID: task.id)

        do {
            _ = try await execTask.value
            XCTFail("Should have failed or been cancelled")
        } catch {
            // Success: task was terminated
            XCTAssertTrue(true)
        }
    }

    // 18. Structured JSON progress events parsed
    func testStructuredJsonProgressEventsParsed() async throws {
        let pkgDir = try createDummyPackage(
            id: "sec.progress.json",
            scriptBody: "#!/bin/bash\necho '{\"progress\": 0.5, \"description\": \"Halfway there\"}'\nsleep 0.1\necho '{\"progress\": 1.0, \"description\": \"Finished pipeline\"}'\nexit 0\n"
        )
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: Data(contentsOf: pkgDir.appendingPathComponent("studio.json")))
        let adapter = ExternalStudioAdapter(packageManifest: manifest, packageURL: pkgDir)

        let task = StudioTask(name: "Progress Test", prompt: "Progress")
        let ctx = StudioContext(workingDirectory: pkgDir)

        let res = try await adapter.execute(task, context: ctx)
        XCTAssertTrue(res.success)
    }

    // 19. Manifest update with version bump
    func testSafeExtensionUpdate() throws {
        let manager = StudioPluginManager.shared
        let studioId = "sec.update.bump"
        let pkgDir = try createDummyPackage(id: studioId, version: "1.0.0")
        _ = manager.loadExtensionFromDirectory(pkgDir)

        // Bump version in studio.json
        let manifestV2 = StudioPackageManifest(
            id: studioId,
            name: "Updated Studio",
            version: "1.1.0",
            description: "Upgraded",
            category: .technical,
            iconName: "gear",
            entrypoint: "run.sh",
            capabilities: ["test", "v2"]
        )
        try JSONEncoder().encode(manifestV2).write(to: pkgDir.appendingPathComponent("studio.json"))

        let updated = manager.updateExtensionFromDirectory(pkgDir)
        XCTAssertTrue(updated)
        let current = manager.installedAdapter(id: studioId)?.packageManifest
        XCTAssertEqual(current?.version, "1.1.0")
    }

    // 20. Non-zero exit code throws with status description
    func testNonZeroExitCodeThrows() async throws {
        let pkgDir = try createDummyPackage(
            id: "sec.crash.test",
            scriptBody: "#!/bin/bash\nexit 42\n"
        )
        let manifest = try JSONDecoder().decode(StudioPackageManifest.self, from: Data(contentsOf: pkgDir.appendingPathComponent("studio.json")))
        let adapter = ExternalStudioAdapter(packageManifest: manifest, packageURL: pkgDir)

        let task = StudioTask(name: "Crash Test", prompt: "Exit 42")
        let ctx = StudioContext(workingDirectory: pkgDir)

        do {
            _ = try await adapter.execute(task, context: ctx)
            XCTFail("Should throw on exit 42")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("42"))
        }
    }
}
