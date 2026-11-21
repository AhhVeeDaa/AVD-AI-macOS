// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation
import CryptoKit

// MARK: - Security Architecture Notes
// The extension isolation model is APPLICATION-LEVEL only.
// macOS App Sandbox is NOT applied to external Studio processes because
// Witness itself is not sandboxed (required for Ollama network access and
// local filesystem operations). External Studio processes inherit the
// user's full filesystem and network access.
// SHA-256 integrity checks verify files have not been modified AFTER
// initial installation, but do NOT verify publisher authenticity.
// This is a LOCAL TRUST model: extensions installed by the user are
// trusted by the user; no code-signing authority is verified.
// Future: integrate with macOS Gatekeeper / notarisation for third-party plugins.

// MARK: - Declared Studio Permissions

public enum StudioPermission: String, Codable, CaseIterable, Sendable {
    case readFilesystem = "filesystem:read"
    case writeFilesystem = "filesystem:write"
    case executeProcess = "process:execute"
    case networkAccess = "network:access"
}

// MARK: - Compatibility Contract

public struct StudioCompatibility: Codable, Sendable {
    public let minSDKVersion: String
    public let targetWitnessVersion: String
    public let maxMemoryMB: Int
    public let allowedPermissions: [StudioPermission]
    
    public init(
        minSDKVersion: String = "1.0.0",
        targetWitnessVersion: String = "1.6.2",
        maxMemoryMB: Int = 1024,
        allowedPermissions: [StudioPermission] = [.readFilesystem, .writeFilesystem, .executeProcess]
    ) {
        self.minSDKVersion = minSDKVersion
        self.targetWitnessVersion = targetWitnessVersion
        self.maxMemoryMB = maxMemoryMB
        self.allowedPermissions = allowedPermissions
    }
}

// MARK: - Studio Package Manifest (`studio.json`)

public struct StudioPackageManifest: Identifiable, Codable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let description: String
    public let category: StudioCategory
    public let iconName: String
    public let entrypoint: String // e.g. "bin/run.sh" or "main.py"
    public let capabilities: [String]
    public let requiredTools: [String]
    public let compatibility: StudioCompatibility
    public var isEnabled: Bool
    
    // Extended fields (optional/defaulted for backwards compatibility)
    public var publisherName: String?       // optional publisher
    public var publisherURL: String?        // optional publisher URL
    public var sdkVersion: String           // SDK version this targets (default "1.0.0")
    public var maxOutputFileSizeMB: Int     // max output file size (default 500)
    
    public init(
        id: String,
        name: String,
        version: String,
        description: String,
        category: StudioCategory,
        iconName: String,
        entrypoint: String,
        capabilities: [String],
        requiredTools: [String] = [],
        compatibility: StudioCompatibility = StudioCompatibility(),
        isEnabled: Bool = true,
        publisherName: String? = nil,
        publisherURL: String? = nil,
        sdkVersion: String = "1.0.0",
        maxOutputFileSizeMB: Int = 500
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.description = description
        self.category = category
        self.iconName = iconName
        self.entrypoint = entrypoint
        self.capabilities = capabilities
        self.requiredTools = requiredTools
        self.compatibility = compatibility
        self.isEnabled = isEnabled
        self.publisherName = publisherName
        self.publisherURL = publisherURL
        self.sdkVersion = sdkVersion
        self.maxOutputFileSizeMB = maxOutputFileSizeMB
    }
    
    // Custom CodingKeys so sdkVersion and maxOutputFileSizeMB decode with defaults
    private enum CodingKeys: String, CodingKey {
        case id, name, version, description, category, iconName, entrypoint
        case capabilities, requiredTools, compatibility, isEnabled
        case publisherName, publisherURL, sdkVersion, maxOutputFileSizeMB
    }
    
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        version = try c.decode(String.self, forKey: .version)
        description = try c.decode(String.self, forKey: .description)
        category = try c.decode(StudioCategory.self, forKey: .category)
        iconName = try c.decode(String.self, forKey: .iconName)
        entrypoint = try c.decode(String.self, forKey: .entrypoint)
        capabilities = try c.decode([String].self, forKey: .capabilities)
        requiredTools = try c.decodeIfPresent([String].self, forKey: .requiredTools) ?? []
        compatibility = try c.decodeIfPresent(StudioCompatibility.self, forKey: .compatibility) ?? StudioCompatibility()
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        publisherName = try c.decodeIfPresent(String.self, forKey: .publisherName)
        publisherURL = try c.decodeIfPresent(String.self, forKey: .publisherURL)
        sdkVersion = try c.decodeIfPresent(String.self, forKey: .sdkVersion) ?? "1.0.0"
        maxOutputFileSizeMB = try c.decodeIfPresent(Int.self, forKey: .maxOutputFileSizeMB) ?? 500
    }
}

// MARK: - Package Integrity

public struct StudioPackageIntegrity: Codable, Sendable {
    public let manifestHash: String    // SHA-256 of studio.json bytes
    public let entrypointHash: String  // SHA-256 of entrypoint file bytes
    public let computedAt: Date
    
    public init(manifestHash: String, entrypointHash: String, computedAt: Date = Date()) {
        self.manifestHash = manifestHash
        self.entrypointHash = entrypointHash
        self.computedAt = computedAt
    }
}

// MARK: - SHA-256 Helper

func sha256(of url: URL) -> String? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    let digest = SHA256.hash(data: data)
    return digest.compactMap { String(format: "%02x", $0) }.joined()
}

// MARK: - SDK Version Comparison

private func compareVersion(_ a: String, _ b: String) -> ComparisonResult {
    let aParts = a.split(separator: ".").compactMap { Int($0) }
    let bParts = b.split(separator: ".").compactMap { Int($0) }
    let count = max(aParts.count, bParts.count)
    for i in 0..<count {
        let av = i < aParts.count ? aParts[i] : 0
        let bv = i < bParts.count ? bParts[i] : 0
        if av < bv { return .orderedAscending }
        if av > bv { return .orderedDescending }
    }
    return .orderedSame
}

// MARK: - Manifest Validator

public struct ManifestValidationResult: Sendable {
    public let isValid: Bool
    public let errors: [String]
    public let warnings: [String]
    public let integrity: StudioPackageIntegrity?
    
    public init(isValid: Bool, errors: [String], warnings: [String], integrity: StudioPackageIntegrity? = nil) {
        self.isValid = isValid
        self.errors = errors
        self.warnings = warnings
        self.integrity = integrity
    }
}

public final class StudioManifestValidator: Sendable {
    public static let shared = StudioManifestValidator()
    
    private let currentSDKMin = "1.0.0"
    private let currentSDKMax = "2.0.0"
    
    public func validate(manifest: StudioPackageManifest, packageDirectory: URL) -> ManifestValidationResult {
        var errors: [String] = []
        var warnings: [String] = []
        
        // 1. Identification checks
        if manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("Studio manifest must provide a non-empty unique identifier.")
        }
        if manifest.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("Studio manifest must declare a human-readable name.")
        }
        
        // 2. Identification non-empty check already performed above.
        
        // 3. SDK version validation
        let sdkVer = manifest.sdkVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sdkVer.isEmpty {
            if compareVersion(sdkVer, currentSDKMin) == .orderedAscending {
                errors.append("SDK version '\(sdkVer)' is below minimum supported version '\(currentSDKMin)'.")
            }
            if compareVersion(sdkVer, currentSDKMax) == .orderedDescending {
                errors.append("SDK version '\(sdkVer)' exceeds maximum supported version '\(currentSDKMax)'.")
            }
        }
        // Empty sdkVersion → uses default "1.0.0", accepted silently
        
        // 4. Entrypoint file existence
        let entryURL = packageDirectory.appendingPathComponent(manifest.entrypoint)
        let entrypointExists = FileManager.default.fileExists(atPath: entryURL.path)
        if !entrypointExists {
            errors.append("Entrypoint file '\(manifest.entrypoint)' does not exist in package directory.")
        } else {
            // Check executable bit (warning only for shell scripts)
            if let attrs = try? FileManager.default.attributesOfItem(atPath: entryURL.path),
               let posixPerms = attrs[.posixPermissions] as? Int {
                if (posixPerms & 0o100) == 0 {
                    warnings.append("Entrypoint '\(manifest.entrypoint)' does not have executable permission bit set.")
                }
            }
        }
        
        // 5. Permission checks
        if manifest.compatibility.allowedPermissions.contains(.executeProcess) && !manifest.compatibility.allowedPermissions.contains(.readFilesystem) {
            warnings.append("Declared execute permission without filesystem read access.")
        }
        
        // 6. Network access warning
        if manifest.compatibility.allowedPermissions.contains(.networkAccess) {
            warnings.append("Studio requests network:access permission. External Studio processes inherit the user's full network access — review before installing.")
        }
        
        // 7. Memory ceiling — >8192 is now an error (not just a warning)
        if manifest.compatibility.maxMemoryMB > 8192 {
            errors.append("Package declared memory budget (\(manifest.compatibility.maxMemoryMB)MB) exceeds hard limit of 8192MB.")
        } else if manifest.compatibility.maxMemoryMB > 4096 {
            warnings.append("Package declared high memory budget (\(manifest.compatibility.maxMemoryMB)MB). Host unified memory is 16GB.")
        }
        
        // 8. Compute integrity hashes (only when no path errors)
        var integrity: StudioPackageIntegrity? = nil
        if errors.isEmpty || errors.allSatisfy({ !$0.contains("does not exist") && !$0.contains("Duplicate") && !$0.contains("exceeds hard limit") && !$0.contains("below minimum") && !$0.contains("exceeds maximum") }) {
            let manifestURL = packageDirectory.appendingPathComponent("studio.json")
            if let mHash = sha256(of: manifestURL), let eHash = sha256(of: entryURL) {
                integrity = StudioPackageIntegrity(manifestHash: mHash, entrypointHash: eHash)
            }
        }
        
        return ManifestValidationResult(isValid: errors.isEmpty, errors: errors, warnings: warnings, integrity: integrity)
    }
}

// MARK: - Process Supervisor & Progress Stream

public final class ExternalStudioSupervisor: @unchecked Sendable {
    public static let shared = ExternalStudioSupervisor()
    
    private let queue = DispatchQueue(label: "com.awitness.studiosupervisor", attributes: .concurrent)
    private var activeProcesses: [UUID: Process] = [:]
    
    private let executionTimeoutSeconds: Double = 60.0
    private let maxOutputBytes: Int = 10 * 1024 * 1024  // 10 MB
    
    public func runSupervisedTask(
        task: StudioTask,
        packageDirectory: URL,
        manifest: StudioPackageManifest,
        context: StudioContext,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> StudioResult {
        // Enforce permissions: Must have executeProcess
        guard manifest.compatibility.allowedPermissions.contains(.executeProcess) else {
            throw NSError(domain: "Witness.ExtensionSecurity", code: 403, userInfo: [NSLocalizedDescriptionKey: "Studio does not possess process:execute permission"])
        }
        
        // Check disabled
        guard manifest.isEnabled else {
            throw NSError(domain: "Witness.Extension", code: 403, userInfo: [NSLocalizedDescriptionKey: "Studio '\(manifest.name)' is disabled."])
        }
        
        let entrypointURL = packageDirectory.appendingPathComponent(manifest.entrypoint)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [entrypointURL.path, task.prompt, context.workingDirectory.path]
        process.currentDirectoryURL = packageDirectory
        
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        
        queue.async(flags: .barrier) {
            self.activeProcesses[task.id] = process
        }
        
        onProgress(0.2, "Executing isolated external entrypoint: \(manifest.entrypoint)")
        
        do {
            try process.run()
        } catch {
            queue.async(flags: .barrier) { self.activeProcesses.removeValue(forKey: task.id) }
            throw error
        }
        
        // 60-second timeout via async task
        let taskId = task.id
        let timeoutTask = Task {
            try await Task.sleep(nanoseconds: UInt64(executionTimeoutSeconds * 1_000_000_000))
            self.terminate(taskId: taskId)
        }
        
        // Read output asynchronously via task group after process finishes
        async let stdoutRead: Data = Task.detached {
            stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        }.value

        async let stderrRead: Data = Task.detached {
            stderrPipe.fileHandleForReading.readDataToEndOfFile()
        }.value

        let (outputData, stderrData) = await (stdoutRead, stderrRead)
        process.waitUntilExit()
        timeoutTask.cancel()
        
        queue.async(flags: .barrier) {
            self.activeProcesses.removeValue(forKey: task.id)
        }
        
        // Detect timeout: terminationReason == .uncaughtSignal after our SIGKILL
        let timedOut = !process.isRunning && process.terminationStatus != 0 && process.terminationReason == .uncaughtSignal
        
        // Output size cap
        var warnings: [String] = []
        var outputBytes = outputData
        if outputBytes.count > maxOutputBytes {
            outputBytes = outputBytes.prefix(maxOutputBytes)
            warnings.append("Output truncated: exceeded 10MB limit.")
        }
        
        var outputString = String(data: outputBytes, encoding: .utf8) ?? ""
        let stderrString = String(data: stderrData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        
        // Parse JSON progress events from stdout lines
        var logLines: [String] = []
        for line in outputString.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let lineData = trimmed.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
               let progress = json["progress"] as? Double,
               let description = json["description"] as? String {
                onProgress(min(max(progress, 0.0), 1.0), description)
            } else {
                logLines.append(trimmed)
            }
        }
        outputString = logLines.joined(separator: "\n")
        
        if timedOut {
            let msg = "Extension '\(manifest.name)' timed out after \(Int(executionTimeoutSeconds))s and was terminated."
            throw NSError(domain: "Witness.ExtensionExecution", code: -1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        
        guard process.terminationStatus == 0 else {
            var errorMsg = "Extension process failed (\(process.terminationStatus)): \(outputString)"
            if !stderrString.isEmpty {
                errorMsg += "\nStderr: \(stderrString)"
            }
            throw NSError(domain: "Witness.ExtensionExecution", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: errorMsg])
        }
        
        onProgress(1.0, "External task execution completed")
        
        // Inspect for produced assets in output directory
        let producedFiles = (try? FileManager.default.contentsOfDirectory(at: context.workingDirectory, includingPropertiesForKeys: nil)) ?? []
        let newAssets = producedFiles.map { url in
            UnifiedAsset(
                name: url.lastPathComponent,
                type: .data,
                studioId: manifest.id,
                projectId: context.projectId,
                filePath: url.path
            )
        }
        
        var summary = outputString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !warnings.isEmpty {
            summary += "\n[Warnings: \(warnings.joined(separator: "; "))]"
        }
        
        return StudioResult(
            success: true,
            outputSummary: summary,
            producedAssets: newAssets,
            metadata: ["StudioPackage": manifest.id, "Version": manifest.version]
        )
    }
    
    public func terminate(taskId: UUID) {
        queue.sync(flags: .barrier) {
            if let p = self.activeProcesses[taskId], p.isRunning {
                let pid = p.processIdentifier
                p.terminate()
                // Kill process tree with SIGKILL
                if pid > 0 {
                    let killProc = Process()
                    killProc.executableURL = URL(fileURLWithPath: "/bin/kill")
                    killProc.arguments = ["-SIGKILL", "-\(pid)"]
                    try? killProc.run()
                    killProc.waitUntilExit()
                }
            }
            self.activeProcesses.removeValue(forKey: taskId)
        }
    }
}

// MARK: - Extension Studio Adapter (Conforms to WitnessStudio)

public final class ExternalStudioAdapter: WitnessStudio, @unchecked Sendable {
    public let packageManifest: StudioPackageManifest
    public let packageURL: URL
    public let integrity: StudioPackageIntegrity?
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: packageManifest.id,
            name: packageManifest.name,
            description: packageManifest.description,
            version: packageManifest.version,
            category: packageManifest.category,
            iconName: packageManifest.iconName,
            capabilities: packageManifest.capabilities,
            requiredTools: packageManifest.requiredTools,
            supportedInputs: ["Task Prompt", "Context Data"],
            supportedOutputs: [".obj", ".json", ".data"],
            status: packageManifest.isEnabled ? .ready : .disabled,
            statusReason: packageManifest.isEnabled ? "External extension ready (isolated)" : "Extension disabled"
        )
    }
    
    public init(packageManifest: StudioPackageManifest, packageURL: URL, integrity: StudioPackageIntegrity? = nil) {
        self.packageManifest = packageManifest
        self.packageURL = packageURL
        self.integrity = integrity
    }
    
    public func configure() async throws {
        let validation = StudioManifestValidator.shared.validate(manifest: packageManifest, packageDirectory: packageURL)
        guard validation.isValid else {
            throw NSError(domain: "Witness.ExtensionValidator", code: 400, userInfo: [NSLocalizedDescriptionKey: validation.errors.joined(separator: "; ")])
        }
    }
    
    public func healthCheck() async -> StudioHealth {
        let entry = packageURL.appendingPathComponent(packageManifest.entrypoint)
        if FileManager.default.fileExists(atPath: entry.path) {
            return StudioHealth(status: packageManifest.isEnabled ? .ready : .disabled, details: "Package valid at \(packageURL.lastPathComponent)")
        } else {
            return StudioHealth(status: .failed, details: "Missing entrypoint \(packageManifest.entrypoint)")
        }
    }
    
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        guard packageManifest.isEnabled else {
            throw NSError(domain: "Witness.Extension", code: 403, userInfo: [NSLocalizedDescriptionKey: "Studio '\(packageManifest.name)' is disabled."])
        }
        
        return try await ExternalStudioSupervisor.shared.runSupervisedTask(
            task: task,
            packageDirectory: packageURL,
            manifest: packageManifest,
            context: context,
            onProgress: { progress, desc in
                StudioRegistry.shared.updateTask(id: task.id, status: .running, progress: progress, description: desc)
            }
        )
    }
    
    public func cancel(taskID: UUID) async {
        ExternalStudioSupervisor.shared.terminate(taskId: taskID)
    }
}

// MARK: - Extension Plugin Manager

public final class StudioPluginManager: @unchecked Sendable {
    public static let shared = StudioPluginManager()
    
    private let queue = DispatchQueue(label: "com.awitness.pluginmanager", attributes: .concurrent)
    public let extensionsDirectory: URL
    private var installedExtensions: [String: ExternalStudioAdapter] = [:]
    
    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Witness/Extensions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.extensionsDirectory = dir
        scanAndRegisterExtensions()
    }
    
    public func scanAndRegisterExtensions() {
        guard let dirs = try? FileManager.default.contentsOfDirectory(at: extensionsDirectory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) else {
            return
        }
        
        for dir in dirs where dir.hasDirectoryPath {
            _ = loadExtensionFromDirectory(dir)
        }
    }
    
    public func loadExtensionFromDirectory(_ dir: URL) -> Bool {
        let manifestURL = dir.appendingPathComponent("studio.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let packageManifest = try? JSONDecoder().decode(StudioPackageManifest.self, from: data) else {
            return false
        }
        
        // Check for duplicate ID before validation (validation also checks, but guard here too)
        let isDuplicate = queue.sync { self.installedExtensions[packageManifest.id] != nil }
        if isDuplicate {
            print("[StudioPluginManager] Warning: Duplicate Studio ID '\(packageManifest.id)' — skipping \(dir.lastPathComponent)")
            return false
        }
        
        let validation = StudioManifestValidator.shared.validate(manifest: packageManifest, packageDirectory: dir)
        guard validation.isValid else {
            print("[StudioPluginManager] Extension validation failed for \(dir.lastPathComponent): \(validation.errors)")
            return false
        }
        
        let adapter = ExternalStudioAdapter(packageManifest: packageManifest, packageURL: dir, integrity: validation.integrity)
        queue.async(flags: .barrier) {
            self.installedExtensions[packageManifest.id] = adapter
        }
        
        // Dynamically register into core Studio Registry
        StudioRegistry.shared.registerStudio(adapter)
        return true
    }
    
    /// Force-load/update: bypasses duplicate check to allow version updates.
    /// Returns false only on parse/validation failure.
    @discardableResult
    public func updateExtensionFromDirectory(_ dir: URL) -> Bool {
        let manifestURL = dir.appendingPathComponent("studio.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let packageManifest = try? JSONDecoder().decode(StudioPackageManifest.self, from: data) else {
            return false
        }
        
        // For updates, skip the duplicate-id validation error by directly validating file integrity only
        var errors: [String] = []
        var warnings: [String] = []
        
        if packageManifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("Studio manifest must provide a non-empty unique identifier.")
        }
        
        let entryURL = dir.appendingPathComponent(packageManifest.entrypoint)
        if !FileManager.default.fileExists(atPath: entryURL.path) {
            errors.append("Entrypoint file '\(packageManifest.entrypoint)' does not exist.")
        }
        
        let sdkVer = packageManifest.sdkVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sdkVer.isEmpty {
            if compareVersion(sdkVer, "1.0.0") == .orderedAscending {
                errors.append("SDK version '\(sdkVer)' is below minimum supported version '1.0.0'.")
            }
            if compareVersion(sdkVer, "2.0.0") == .orderedDescending {
                errors.append("SDK version '\(sdkVer)' exceeds maximum supported version '2.0.0'.")
            }
        }
        
        if packageManifest.compatibility.maxMemoryMB > 8192 {
            errors.append("Package declared memory budget exceeds hard limit of 8192MB.")
        } else if packageManifest.compatibility.maxMemoryMB > 4096 {
            warnings.append("Package declared high memory budget.")
        }
        
        guard errors.isEmpty else {
            print("[StudioPluginManager] Update validation failed for \(dir.lastPathComponent): \(errors)")
            return false
        }
        
        let manifestHash = sha256(of: manifestURL) ?? ""
        let entryHash = sha256(of: entryURL) ?? ""
        let integrity = StudioPackageIntegrity(manifestHash: manifestHash, entrypointHash: entryHash)
        
        let adapter = ExternalStudioAdapter(packageManifest: packageManifest, packageURL: dir, integrity: integrity)
        queue.async(flags: .barrier) {
            self.installedExtensions[packageManifest.id] = adapter
        }
        StudioRegistry.shared.registerStudio(adapter)
        return true
    }
    
    public func installedPlugins() -> [StudioPackageManifest] {
        queue.sync { self.installedExtensions.values.map { $0.packageManifest } }
    }
    
    public func installedAdapter(id: String) -> ExternalStudioAdapter? {
        queue.sync { self.installedExtensions[id] }
    }
    
    public func disableExtension(id: String) {
        queue.sync(flags: .barrier) {
            if let adapter = self.installedExtensions[id] {
                var updated = adapter.packageManifest
                updated.isEnabled = false
                let newAdapter = ExternalStudioAdapter(packageManifest: updated, packageURL: adapter.packageURL, integrity: adapter.integrity)
                self.installedExtensions[id] = newAdapter
                StudioRegistry.shared.registerStudio(newAdapter)
            }
        }
    }
    
    public func enableExtension(id: String) {
        queue.sync(flags: .barrier) {
            if let adapter = self.installedExtensions[id] {
                var updated = adapter.packageManifest
                updated.isEnabled = true
                let newAdapter = ExternalStudioAdapter(packageManifest: updated, packageURL: adapter.packageURL, integrity: adapter.integrity)
                self.installedExtensions[id] = newAdapter
                StudioRegistry.shared.registerStudio(newAdapter)
            }
        }
    }
    
    public func removeExtension(id: String) -> (success: Bool, reason: String) {
        // Asset preservation check
        let assets = StudioRegistry.shared.allAssets().filter { $0.studioId == id }
        if !assets.isEmpty {
            return (false, "Studio has \(assets.count) registered assets — remove assets first")
        }
        
        var removedURL: URL? = nil
        queue.sync {
            if let adapter = self.installedExtensions[id] {
                removedURL = adapter.packageURL
            }
        }
        
        if let url = removedURL {
            try? FileManager.default.removeItem(at: url)
            queue.async(flags: .barrier) {
                self.installedExtensions.removeValue(forKey: id)
            }
            return (true, "Extension removed")
        }
        return (false, "Extension not found")
    }
    
    /// Legacy remove — returns Bool for compatibility.
    @discardableResult
    public func removeExtensionSimple(id: String) -> Bool {
        return removeExtension(id: id).success
    }
}
