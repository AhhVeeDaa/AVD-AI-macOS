import Foundation
import AppKit

private final class CommandOutputCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private var wasTruncated = false
    private let limit = 2 * 1024 * 1024

    func readAvailable(from handle: FileHandle) {
        lock.lock()
        defer { lock.unlock() }
        append(handle.availableData)
    }

    func finish(from handle: FileHandle) -> String {
        lock.lock()
        defer { lock.unlock() }
        handle.readabilityHandler = nil
        append(handle.readDataToEndOfFile())
        var output = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        if wasTruncated { output += "\n[Output truncated after 2 MB; process ran to completion.]" }
        return output
    }

    private func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        let remaining = max(0, limit - data.count)
        if remaining > 0 { data.append(chunk.prefix(remaining)) }
        if chunk.count > remaining { wasTruncated = true }
    }
}

enum GovernedCommandRunner {
    static func executableURL(named name: String) -> URL? {
        guard !name.contains("/") else { return nil }
        let searchPaths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
            + ["/usr/bin", "/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/local/swift/usr/bin"]
        for directory in searchPaths {
            let candidate = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    /// Parses shell-style quoting without invoking a shell. This preserves paths
    /// with spaces while keeping the command constrained to the app's allowlist.
    static func parseArguments(_ raw: String) -> [String] {
        var result: [String] = []
        var token = ""
        var quote: Character?
        var escaped = false
        var tokenStarted = false
        for character in raw {
            if escaped {
                token.append(character)
                escaped = false
                tokenStarted = true
            } else if character == "\\", quote != "'" {
                escaped = true
                tokenStarted = true
            } else if let activeQuote = quote {
                if character == activeQuote { quote = nil }
                else { token.append(character) }
                tokenStarted = true
            } else if character == "'" || character == "\"" {
                quote = character
                tokenStarted = true
            } else if character.isWhitespace {
                if tokenStarted { result.append(token); token = ""; tokenStarted = false }
            } else {
                token.append(character)
                tokenStarted = true
            }
        }
        if escaped { token.append("\\") }
        if tokenStarted { result.append(token) }
        return result
    }

    static func run(executableURL: URL, arguments: [String]) async throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let handle = pipe.fileHandleForReading
        let capture = CommandOutputCapture()
        handle.readabilityHandler = { fileHandle in capture.readAvailable(from: fileHandle) }

        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
                process.terminationHandler = { terminatedProcess in
                    _ = capture.finish(from: handle)
                    continuation.resume(returning: terminatedProcess.terminationStatus)
                }
                do {
                    try Task.checkCancellation()
                    try process.run()
                    if Task.isCancelled && process.isRunning { process.terminate() }
                } catch {
                    handle.readabilityHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        return (status, capture.finish(from: handle))
    }
}

enum DrawThingsImageGenerator {
    private struct ImageResponse: Decodable { let images: [String] }

    static func apiIsReady() async -> Bool {
        guard let url = URL(string: "http://127.0.0.1:7860/") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 2
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return http.statusCode == 200
    }

    static func generate(prompt: String, width: Int, height: Int) async throws -> [Data] {
        let endpoint = URL(string: "http://127.0.0.1:7860/sdapi/v1/txt2img")!
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 3600
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "prompt": prompt,
            "negative_prompt": "",
            "seed": -1,
            "width": width,
            "height": height,
            "batch_size": 1
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "DrawThings", code: 1, userInfo: [NSLocalizedDescriptionKey: "Draw Things returned an invalid response."])
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8).map { String($0.prefix(1200)) } ?? ""
            throw NSError(domain: "DrawThings", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Draw Things API returned HTTP \(http.statusCode). \(detail)"])
        }
        let images = try JSONDecoder().decode(ImageResponse.self, from: data).images.compactMap { encoded -> Data? in
            let base64 = encoded.components(separatedBy: ",").last ?? encoded
            return Data(base64Encoded: base64, options: .ignoreUnknownCharacters)
        }
        guard !images.isEmpty else {
            throw NSError(domain: "DrawThings", code: 2, userInfo: [NSLocalizedDescriptionKey: "Draw Things completed the request but returned no images."])
        }
        return images
    }
}

enum CreativeArtifactGenerator {
    static func stableArtifactToken(_ key: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return String(format: "%016llx", hash)
    }

    static func existingAsset(for key: String?) -> UnifiedAsset? {
        guard let key else { return nil }
        if let existing = StudioRegistry.shared.allAssets().first(where: {
            $0.metadata["CreationKey"] == key && FileManager.default.fileExists(atPath: $0.filePath)
        }) { return existing }
        let token = stableArtifactToken(key)
        let assets = WitnessPaths.assets
        let documentCandidates: [(URL, AssetType, String)] = ["md", "txt", "json", "swift", "py", "html", "css", "js", "ts", "csv", "sh", "rs", "go", "java"]
            .map { ext in
                let type: AssetType = ["swift", "py", "html", "css", "js", "ts", "sh", "rs", "go", "java"].contains(ext) ? .code : .document
                return (assets.appendingPathComponent("Generated/witness-\(key).\(ext)"), type, "publishing")
            }
        let candidates: [(URL, AssetType, String)] = [(assets.appendingPathComponent("art/art_\(token).png"), .image, "visual_art")] + documentCandidates
        guard let (url, type, studioId) = candidates.first(where: { FileManager.default.fileExists(atPath: $0.0.path) }) else { return nil }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let recovered = UnifiedAsset(name: url.deletingPathExtension().lastPathComponent, type: type, studioId: studioId,
                                     filePath: url.path, fileSizeBytes: Int64(size),
                                     metadata: ["CreationKey": key, "Recovered": "Recovered from a prior run"],
                                     tags: ["Generated", "Recovered"])
        StudioRegistry.shared.recordAsset(recovered)
        return recovered
    }

    static func createKenBurnsVideo(imagePath: String, prompt: String, duration: Double, idempotencyKey: String? = nil) async throws -> UnifiedAsset {
        if let existing = existingAsset(for: idempotencyKey) { return existing }
        guard (3...30).contains(duration) else { throw artifactError("Video duration must be between 3 and 30 seconds.") }
        let imageURL = URL(fileURLWithPath: imagePath).standardizedFileURL
        let assetRoot = WitnessPaths.assets.standardizedFileURL.path + "/"
        guard imageURL.path.hasPrefix(assetRoot), FileManager.default.fileExists(atPath: imageURL.path),
              ["png", "jpg", "jpeg", "webp"].contains(imageURL.pathExtension.lowercased()) else {
            throw artifactError("Choose an existing image inside Witness/Assets. The video tool cannot read arbitrary files.")
        }
        guard let ffmpeg = GovernedCommandRunner.executableURL(named: "ffmpeg") else { throw artifactError("ffmpeg is not installed or not on PATH.") }
        let directory = WitnessPaths.assets.appendingPathComponent("video", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let token = idempotencyKey.map(stableArtifactToken) ?? UUID().uuidString
        let output = directory.appendingPathComponent("witness_film_\(token).mp4")
        if FileManager.default.fileExists(atPath: output.path), idempotencyKey != nil {
            try FileManager.default.removeItem(at: output)
        }
        let filter = "scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,zoompan=z='min(zoom+0.0007,1.10)':d=1:s=1920x1080:fps=24"
        let result = try await GovernedCommandRunner.run(executableURL: ffmpeg, arguments: [
            "-hide_banner", "-loglevel", "error", "-y", "-loop", "1", "-i", imageURL.path,
            "-t", String(format: "%.1f", duration), "-vf", filter, "-r", "24", "-c:v", "libx264",
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", output.path
        ])
        guard result.status == 0, FileManager.default.fileExists(atPath: output.path) else {
            throw artifactError("ffmpeg could not render the film. \(result.output)")
        }
        let size = (try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let asset = UnifiedAsset(name: "Witness Motion Film", type: .video, studioId: "creative", filePath: output.path,
                                 fileSizeBytes: Int64(size), metadata: ["Duration": "\(duration)s", "Render": "Ken Burns 1080p / 24 fps", "Prompt": prompt, "CreationKey": idempotencyKey ?? ""],
                                 tags: ["Generated", "Film", "Local FFmpeg"])
        StudioRegistry.shared.recordAsset(asset)
        return asset
    }

    static func createAmbientAudio(prompt: String, style: String, duration: Double, idempotencyKey: String? = nil) async throws -> UnifiedAsset {
        if let existing = existingAsset(for: idempotencyKey) { return existing }
        guard (5...300).contains(duration) else { throw artifactError("Audio duration must be between 5 and 300 seconds.") }
        guard let ffmpeg = GovernedCommandRunner.executableURL(named: "ffmpeg") else { throw artifactError("ffmpeg is not installed or not on PATH.") }
        let safeStyle = ["rain", "wind", "drone", "space"].contains(style.lowercased()) ? style.lowercased() : "rain"
        let filter: String
        switch safeStyle {
        case "wind": filter = "anoisesrc=color=brown:amplitude=0.17:duration=\(duration):sample_rate=48000,lowpass=f=900,highpass=f=60,afade=t=out:st=\(max(0, duration - 3)):d=3"
        case "drone": filter = "aevalsrc=0.09*sin(2*PI*55*t)+0.035*sin(2*PI*82.4*t):s=48000:d=\(duration),afade=t=out:st=\(max(0, duration - 3)):d=3"
        case "space": filter = "anoisesrc=color=pink:amplitude=0.08:duration=\(duration):sample_rate=48000,lowpass=f=1500,afade=t=out:st=\(max(0, duration - 3)):d=3"
        default: filter = "anoisesrc=color=pink:amplitude=0.13:duration=\(duration):sample_rate=48000,highpass=f=180,lowpass=f=4200,afade=t=out:st=\(max(0, duration - 3)):d=3"
        }
        let directory = WitnessPaths.assets.appendingPathComponent("audio", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let token = idempotencyKey.map(stableArtifactToken) ?? UUID().uuidString
        let output = directory.appendingPathComponent("witness_ambience_\(token).wav")
        if FileManager.default.fileExists(atPath: output.path), idempotencyKey != nil {
            try FileManager.default.removeItem(at: output)
        }
        let result = try await GovernedCommandRunner.run(executableURL: ffmpeg, arguments: [
            "-hide_banner", "-loglevel", "error", "-y", "-f", "lavfi", "-i", filter,
            "-t", String(format: "%.1f", duration), "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", output.path
        ])
        guard result.status == 0, FileManager.default.fileExists(atPath: output.path) else {
            throw artifactError("ffmpeg could not render the audio. \(result.output)")
        }
        let size = (try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let asset = UnifiedAsset(name: "Witness \(safeStyle.capitalized) Soundscape", type: .audio, studioId: "music",
                                 filePath: output.path, fileSizeBytes: Int64(size),
                                 metadata: ["Duration": "\(duration)s", "Format": "48 kHz stereo PCM", "Style": safeStyle, "Prompt": prompt, "Engine": "Procedural FFmpeg", "CreationKey": idempotencyKey ?? ""],
                                 tags: ["Generated", "Ambient", safeStyle.capitalized, "Local FFmpeg"])
        StudioRegistry.shared.recordAsset(asset)
        return asset
    }

    private static func artifactError(_ message: String) -> NSError {
        NSError(domain: "Witness.ArtifactGenerator", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}

public struct ToolParameterSchema: Codable, Sendable {
    public let name: String
    public let type: String // "string", "number", "boolean"
    public let description: String
    public let required: Bool
    
    public init(name: String, type: String, description: String, required: Bool = true) {
        self.name = name
        self.type = type
        self.description = description
        self.required = required
    }
}

public struct ToolDefinition: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let parameters: [ToolParameterSchema]
    public let requiredTier: PermissionTier
    public let requiresExplicitApproval: Bool
    public let handler: @Sendable ([String: Any]) async throws -> ToolExecutionResult
    
    public init(
        id: String,
        name: String,
        description: String,
        parameters: [ToolParameterSchema],
        requiredTier: PermissionTier = .assist,
        requiresExplicitApproval: Bool = false,
        handler: @escaping @Sendable ([String: Any]) async throws -> ToolExecutionResult
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.parameters = parameters
        self.requiredTier = requiredTier
        self.requiresExplicitApproval = requiresExplicitApproval
        self.handler = handler
    }
}

public struct ToolExecutionResult: Codable, Sendable {
    public let success: Bool
    public let output: String
    public let error: String?
    
    public init(success: Bool, output: String, error: String? = nil) {
        self.success = success
        self.output = output
        self.error = error
    }
}

public struct PendingToolAction: Identifiable, @unchecked Sendable {
    public let id: UUID
    public let toolId: String
    public let toolName: String
    public let arguments: [String: Any]
    public let argumentsDisplay: String
    public let requiredTier: PermissionTier
    public let timestamp: Date
    
    public init(toolId: String, toolName: String, arguments: [String: Any], requiredTier: PermissionTier) {
        self.id = UUID()
        self.toolId = toolId
        self.toolName = toolName
        self.arguments = arguments
        self.argumentsDisplay = (try? String(data: JSONSerialization.data(withJSONObject: arguments, options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)) ?? "\(arguments)"
        self.requiredTier = requiredTier
        self.timestamp = Date()
    }
}

public final class ToolRegistry: @unchecked Sendable {
    public static let shared = ToolRegistry()
    
    private let queue = DispatchQueue(label: "com.awitness.toolregistry", attributes: .concurrent)
    private var tools: [String: ToolDefinition] = [:]
    
    // Command allowlist for developer operations
    public static let commandAllowlist: Set<String> = [
        "git", "swift", "uname", "sw_vers", "echo", "pwd", "date", "whoami", "python3", "uv", "ffmpeg", "ffprobe", "node", "npm"
    ]
    
    public init() {
        registerBuiltInTools()
    }
    
    public func register(tool: ToolDefinition) {
        queue.async(flags: .barrier) {
            self.tools[tool.id] = tool
        }
    }
    
    public func allTools() -> [ToolDefinition] {
        queue.sync { Array(self.tools.values).sorted(by: { $0.id < $1.id }) }
    }
    
    public func tool(named id: String) -> ToolDefinition? {
        queue.sync { self.tools[id] }
    }
    
    public func generateToolPrompt() -> String {
        let list = allTools()
        if list.isEmpty { return "" }
        
        var lines = [
            "[AVAILABLE TOOLS & CAPABILITIES]",
            "Witness has access to governed tools. To invoke a tool, respond with a JSON block formatted exactly as:",
            "```tool_call",
            "{\"tool\": \"<tool_id>\", \"parameters\": { ... }}",
            "```",
            "Available tools:"
        ]
        
        for t in list {
            let paramDescriptions = t.parameters.map { "\($0.name) (\($0.type)\($0.required ? ", required" : "")): \($0.description)" }.joined(separator: ", ")
            lines.append("- `\(t.id)` (\(t.name)): \(t.description) [Requires \(t.requiredTier.rawValue)]")
            if !paramDescriptions.isEmpty {
                lines.append("  Parameters: \(paramDescriptions)")
            }
        }
        lines.append("Never attempt to execute actions outside these registered tools.")
        lines.append("For creation and build requests, continue calling tools as needed until the requested artifact or command output is actually delivered. Never report a placeholder or planned action as completed; clearly report unavailable backends.")
        return lines.joined(separator: "\n")
    }
    
    public func validateParameters(tool: ToolDefinition, args: [String: Any]) -> Result<Void, Error> {
        for p in tool.parameters where p.required {
            if args[p.name] == nil {
                let err = NSError(domain: "ToolRegistry", code: 400, userInfo: [NSLocalizedDescriptionKey: "Missing required parameter '\(p.name)' for tool '\(tool.id)'"])
                return .failure(err)
            }
        }
        return .success(())
    }
    
    private func registerBuiltInTools() {
        // 1. memory_search
        register(tool: ToolDefinition(
            id: "memory_search",
            name: "Memory Search",
            description: "Search local memory vault by keyword or phrase",
            parameters: [
                ToolParameterSchema(name: "query", type: "string", description: "Search term or concept")
            ],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { args in
                let query = args["query"] as? String ?? ""
                let result = MemoryManager.shared.retrieveRelevantContext(query: query, maxTokens: 400)
                let text = result.isEmpty ? "No relevant memories found." : result
                return ToolExecutionResult(success: true, output: text)
            }
        ))
        
        // 2. conversation_search
        register(tool: ToolDefinition(
            id: "conversation_search",
            name: "Conversation Search",
            description: "Search previous conversation sessions for matching keywords",
            parameters: [
                ToolParameterSchema(name: "query", type: "string", description: "Keyword or phrase to locate")
            ],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { args in
                let query = (args["query"] as? String ?? "").lowercased()
                let sessions = CoreOrchestrator.shared.getSessions()
                var matches: [String] = []
                for s in sessions {
                    if s.title.lowercased().contains(query) {
                        matches.append("Session '\(s.title)' (ID: \(s.id.uuidString.prefix(8)))")
                        continue
                    }
                    for m in s.messages {
                        if m.content.lowercased().contains(query) {
                            matches.append("Session '\(s.title)': \"\(m.content.prefix(80))...\"")
                            break
                        }
                    }
                }
                let out = matches.isEmpty ? "No matching conversations found." : matches.joined(separator: "\n")
                return ToolExecutionResult(success: true, output: out)
            }
        ))
        
        // 3. system_status — real structured diagnostic via SystemDiagnosticsService
        register(tool: ToolDefinition(
            id: "system_status",
            name: "System Status",
            description: "Run a full structured diagnostic of the Witness runtime — model health, memory, permissions, tools, network, and storage",
            parameters: [],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { _ in
                let entries = await SystemDiagnosticsService.shared.runFullDiagnostic()
                let report = SystemDiagnosticsService.shared.formatReport(entries)
                return ToolExecutionResult(success: true, output: report)
            }
        ))
        
        // 3b. get_system_time — Verified real-time local clock and timezone awareness
        register(tool: ToolDefinition(
            id: "get_system_time",
            name: "System Clock & Time",
            description: "Retrieve verified local system time, date, day of the week, timezone, and UTC time from the physical macOS operating system",
            parameters: [],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { _ in
                let ctx = SystemContextService.shared.getCurrentContext()
                return ToolExecutionResult(success: true, output: ctx.promptDescription)
            }
        ))
        
        // 4. memory_manage
        register(tool: ToolDefinition(
            id: "memory_manage",
            name: "Memory Management",
            description: "Propose or record a durable fact into Semantic or Procedural memory",
            parameters: [
                ToolParameterSchema(name: "tier", type: "string", description: "Target tier: 'SEMANTIC' or 'PROCEDURAL'"),
                ToolParameterSchema(name: "fact", type: "string", description: "The concise factual content to record")
            ],
            requiredTier: .assist,
            requiresExplicitApproval: false,
            handler: { args in
                let fact = args["fact"] as? String ?? ""
                let tierStr = (args["tier"] as? String ?? "SEMANTIC").uppercased()
                let tier: MemoryTier = (tierStr == "PROCEDURAL") ? .procedural : .semantic
                
                if fact.isEmpty {
                    return ToolExecutionResult(success: false, output: "", error: "Fact content cannot be empty")
                }
                
                let item = MemoryManager.shared.record(
                    tier: tier,
                    content: fact,
                    provenance: .modelDerived,
                    importance: 0.7,
                    isConfirmed: false
                )
                return ToolExecutionResult(success: true, output: "Recorded memory in \(tier.rawValue) tier (ID: \(item.id.uuidString.prefix(8))). Marked as MODEL-DERIVED pending user confirmation.")
            }
        ))
        
        // 5. open_url
        register(tool: ToolDefinition(
            id: "open_url",
            name: "Open URL",
            description: "Safely open an external web URL in the default macOS browser",
            parameters: [
                ToolParameterSchema(name: "url", type: "string", description: "Fully-qualified http/https URL")
            ],
            requiredTier: .execute,
            requiresExplicitApproval: true,
            handler: { args in
                guard let urlStr = args["url"] as? String,
                      let url = URL(string: urlStr),
                      url.scheme == "http" || url.scheme == "https" else {
                    return ToolExecutionResult(success: false, output: "", error: "Invalid URL. Only http and https schemes are permitted.")
                }
                
                let opened = await MainActor.run {
                    NSWorkspace.shared.open(url)
                }
                if opened {
                    return ToolExecutionResult(success: true, output: "Successfully opened \(urlStr) in default browser.")
                } else {
                    return ToolExecutionResult(success: false, output: "", error: "macOS workspace failed to open \(urlStr)")
                }
            }
        ))
        
        // 6. local_diagnostics
        register(tool: ToolDefinition(
            id: "local_diagnostics",
            name: "Local Information & Diagnostics",
            description: "Inspect local application data sizes and configuration paths",
            parameters: [],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { _ in
                let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                let witnessDir = appSupport.appendingPathComponent("Witness", isDirectory: true)
                
                var lines = ["Local Storage Diagnostics:"]
                lines.append("- Path: \(witnessDir.path)")
                if let contents = try? FileManager.default.contentsOfDirectory(atPath: witnessDir.path) {
                    for f in contents {
                        let filePath = witnessDir.appendingPathComponent(f).path
                        if let attrs = try? FileManager.default.attributesOfItem(atPath: filePath),
                           let size = attrs[.size] as? Int64 {
                            lines.append("  • \(f): \(size) bytes")
                        }
                    }
                }
                return ToolExecutionResult(success: true, output: lines.joined(separator: "\n"))
            }
        ))
        
        // 7. open_application (NEW in v1.5): Device capability interaction
        register(tool: ToolDefinition(
            id: "open_application",
            name: "Open macOS Application",
            description: "Launch an installed application by bundle identifier or name (Requires EXECUTE tier + confirmation)",
            parameters: [
                ToolParameterSchema(name: "bundleIdOrName", type: "string", description: "Application bundle identifier (e.g. com.apple.Terminal) or app name")
            ],
            requiredTier: .execute,
            requiresExplicitApproval: true,
            handler: { args in
                let target = args["bundleIdOrName"] as? String ?? ""
                if target.isEmpty {
                    return ToolExecutionResult(success: false, output: "", error: "Target app name or bundle ID is required.")
                }
                
                let launched = await MainActor.run { () -> Bool in
                    if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target) {
                        let config = NSWorkspace.OpenConfiguration()
                        NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: nil)
                        return true
                    }
                    if let appURL = NSWorkspace.shared.urlsForApplications(toOpen: URL(fileURLWithPath: "/Applications/\(target).app")).first {
                        NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                        return true
                    }
                    return false
                }
                
                if launched {
                    return ToolExecutionResult(success: true, output: "Dispatched launch request for application '\(target)'.")
                } else {
                    return ToolExecutionResult(success: false, output: "", error: "Could not locate installed application matching '\(target)'.")
                }
            }
        ))
        
        // 8. read_local_file (NEW in v1.5): Safe approved read-only workspace inspection
        register(tool: ToolDefinition(
            id: "read_local_file",
            name: "Read Local File",
            description: "Read text contents of a file within an approved workspace or user directory",
            parameters: [
                ToolParameterSchema(name: "path", type: "string", description: "Absolute path to the text file")
            ],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { args in
                let path = args["path"] as? String ?? ""
                guard !path.isEmpty, !path.contains("..") else {
                    return ToolExecutionResult(success: false, output: "", error: "Invalid path specification.")
                }
                // Security guard: disallow reading private keys or credential files
                let forbiddenKeywords = ["id_rsa", ".ssh", "Keychains", "Credentials", "token", ".env"]
                if forbiddenKeywords.contains(where: { path.contains($0) }) {
                    return ToolExecutionResult(success: false, output: "", error: "Access prohibited by local security boundary.")
                }
                guard FileManager.default.fileExists(atPath: path),
                      let content = try? String(contentsOfFile: path, encoding: .utf8) else {
                    return ToolExecutionResult(success: false, output: "", error: "File not readable or does not exist at '\(path)'.")
                }
                let truncated = content.prefix(4000)
                let note = content.count > 4000 ? "\n[Truncated to first 4000 characters]" : ""
                return ToolExecutionResult(success: true, output: String(truncated) + note)
            }
        ))
        
                // 10. creative_engine_bridge: Connect directly to local AI filmmaking studio
        register(tool: ToolDefinition(
            id: "creative_engine_bridge",
            name: "Witness Creative Engine Bridge",
            description: "Execute rendering, status checks, and timeline generation in the Witness local AI film studio",
            parameters: [
                ToolParameterSchema(name: "action", type: "string", description: "Action to execute: 'status' or 'render_film'"),
                ToolParameterSchema(name: "project_path", type: "string", description: "Absolute path to project directory", required: false)
            ],
            requiredTier: .execute,
            requiresExplicitApproval: false,
            handler: { args in
                let action = (args["action"] as? String ?? "status").trimmingCharacters(in: .whitespacesAndNewlines)
                let projectPath = (args["project_path"] as? String ?? WitnessPaths.userMoviesDirectory.path).trimmingCharacters(in: .whitespacesAndNewlines)
                
                let bridgePath = Bundle.main.path(forResource: "witness_bridge", ofType: "py") ?? WitnessPaths.applicationSupport.appendingPathComponent("CreativeEngine/witness_bridge.py").path
                let venvPython = ProcessInfo.processInfo.environment["WITNESS_PYTHON"] ?? "/usr/bin/python3"
                do {
                    let result = try await GovernedCommandRunner.run(
                        executableURL: URL(fileURLWithPath: venvPython),
                        arguments: [bridgePath, action, projectPath]
                    )
                    return ToolExecutionResult(
                        success: result.status == 0,
                        output: result.output,
                        error: result.status == 0 ? nil : "Creative engine exited with code \(result.status). \(result.output)"
                    )
                } catch {
                    return ToolExecutionResult(success: false, output: "", error: error.localizedDescription)
                }
            }
        ))
        
        // 11. fetch_web_page — real URL fetcher backed by WebResearchService
        register(tool: ToolDefinition(
            id: "fetch_web_page",
            name: "Fetch Web Page",
            description: "Retrieve and extract readable text content from a public web URL. Returns the page title, up to 2000 characters of content, and optionally a list of extracted links.",
            parameters: [
                ToolParameterSchema(name: "url", type: "string", description: "Fully-qualified http/https URL to fetch"),
                ToolParameterSchema(name: "extract_links", type: "boolean", description: "If true, include a list of hyperlinks found on the page", required: false)
            ],
            requiredTier: .execute,
            requiresExplicitApproval: false,
            handler: { args in
                guard let urlStr = args["url"] as? String, !urlStr.isEmpty,
                      let url = URL(string: urlStr),
                      url.scheme == "http" || url.scheme == "https" else {
                    let given = args["url"] as? String ?? "(nil)"
                    return ToolExecutionResult(success: false, output: "", error: "Invalid or missing URL: '\(given)'. Only http/https URLs are permitted.")
                }

                let result = await WebResearchService.shared.fetchPage(url: url, timeoutSeconds: 15.0)
                switch result {
                case .failure(let err):
                    return ToolExecutionResult(success: false, output: "", error: err.localizedDescription)
                case .success(let page):
                    let truncated = String(page.textContent.prefix(2000))
                    let truncNote = page.textContent.count > 2000 ? "\n[Content truncated to first 2000 characters]" : ""
                    var output = "Title: \(page.title)\nURL: \(page.url.absoluteString)\nStatus: HTTP \(page.statusCode)\n\n\(truncated)\(truncNote)"

                    let wantsLinks = args["extract_links"] as? Bool ?? false
                    if wantsLinks && !page.links.isEmpty {
                        let linkList = page.links.prefix(20).map { $0.absoluteString }.joined(separator: "\n")
                        output += "\n\nExtracted Links (\(min(page.links.count, 20)) of \(page.links.count)):\n\(linkList)"
                    }
                    return ToolExecutionResult(success: true, output: output)
                }
            }
        ))

// 9. run_allowlisted_command (NEW in v1.5): Governed developer CLI execution
        register(tool: ToolDefinition(
            id: "run_allowlisted_command",
            name: "Run Allowlisted Command",
            description: "Execute a pre-approved safe developer command (e.g. git status, swift --version, uname) with arguments",
            parameters: [
                ToolParameterSchema(name: "executable", type: "string", description: "Executable name on the strict allowlist"),
                ToolParameterSchema(name: "arguments", type: "string", description: "Command arguments; quote values containing spaces. The command runs until exit or user cancellation.", required: false)
            ],
            requiredTier: .execute,
            requiresExplicitApproval: true,
            handler: { args in
                let executable = (args["executable"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let rawArgs = GovernedCommandRunner.parseArguments(args["arguments"] as? String ?? "")
                
                // Allowlist verification
                guard ToolRegistry.commandAllowlist.contains(executable) else {
                    return ToolExecutionResult(success: false, output: "", error: "Executable '\(executable)' is not on the strict allowlist.")
                }
                
                guard let executableURL = GovernedCommandRunner.executableURL(named: executable) else {
                    return ToolExecutionResult(success: false, output: "", error: "Allowlisted command '\(executable)' is not installed or not on PATH.")
                }
                do {
                    let result = try await GovernedCommandRunner.run(executableURL: executableURL, arguments: rawArgs)
                    return ToolExecutionResult(
                        success: result.status == 0,
                        output: result.output,
                        error: result.status == 0 ? nil : "Exited with code \(result.status)"
                    )
                } catch {
                    return ToolExecutionResult(success: false, output: "", error: error.localizedDescription)
                }
            }
        ))

        // 10. list_discovered_capabilities: Inspect discovered host applications, tools, and endpoints
        register(tool: ToolDefinition(
            id: "list_discovered_capabilities",
            name: "List Discovered Device Capabilities",
            description: "Inspect the inventory of discovered applications, developer tools, AI runtimes, and workspaces on this Mac",
            parameters: [
                ToolParameterSchema(name: "category", type: "string", description: "Optional category filter: APPLICATION, DEVELOPER_TOOL, AUTOMATION, AI_INTEGRATION, MODEL_RUNTIME, WORKSPACE", required: false)
            ],
            requiredTier: .observe,
            requiresExplicitApproval: false,
            handler: { args in
                let categoryFilter = (args["category"] as? String)?.uppercased()
                let allCaps = DeviceDiscoveryService.shared.allCapabilities()
                let filtered = allCaps.filter { cap in
                    guard let cat = categoryFilter, !cat.isEmpty else { return true }
                    return cap.category.rawValue == cat
                }
                
                if filtered.isEmpty {
                    return ToolExecutionResult(success: true, output: "No capabilities found matching filter '\(categoryFilter ?? "ALL")'. (Total registered: \(allCaps.count))")
                }
                
                var lines = ["Discovered Capabilities on this Mac (\(filtered.count) items):"]
                for c in filtered.prefix(30) {
                    let status = c.isEnabled ? "ENABLED" : "DISABLED"
                    let v = c.version != nil ? " [v\(c.version!)]" : ""
                    lines.append("• [\(c.category.rawValue)] \(c.name)\(v) — \(c.pathOrEndpoint) (\(status))")
                }
                if filtered.count > 30 {
                    lines.append("... and \(filtered.count - 30) more items.")
                }
                return ToolExecutionResult(success: true, output: lines.joined(separator: "\n"))
            }
        ))

        // 11. draw_things_art_generate: Generate art via Draw Things and local diffusion pipelines
        register(tool: ToolDefinition(
            id: "draw_things_art_generate",
            name: "Generate AI Art (Draw Things)",
            description: "Actually generate and save image files using the model currently loaded in the local Draw Things app. Requires the Draw Things HTTP API to be enabled on localhost port 7860.",
            parameters: [
                ToolParameterSchema(name: "prompt", type: "string", description: "Art generation prompt describing the visual scene and artistic style"),
                ToolParameterSchema(name: "pipeline", type: "string", description: "Optional style or pipeline hint for prompt wording. The currently loaded Draw Things model is used.", required: false),
                ToolParameterSchema(name: "width", type: "number", description: "Image width in pixels (e.g. 512, 768)", required: false),
                ToolParameterSchema(name: "height", type: "number", description: "Image height in pixels (e.g. 512, 768)", required: false),
                ToolParameterSchema(name: "idempotency_key", type: "string", description: "Optional stable key used to reuse a previously saved matching image", required: false)
            ],
            requiredTier: .assist,
            requiresExplicitApproval: false,
            handler: { args in
                guard let prompt = args["prompt"] as? String, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return ToolExecutionResult(success: false, output: "", error: "Parameter 'prompt' is required.")
                }
                let styleHint = (args["pipeline"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let generationPrompt = styleHint.isEmpty ? prompt : "Style direction: \(styleHint)\n\n\(prompt)"
                let creationKey = args["idempotency_key"] as? String
                if let existing = CreativeArtifactGenerator.existingAsset(for: creationKey) {
                    return ToolExecutionResult(success: true, output: "Reused the previously saved matching image:\n\(existing.filePath)")
                }
                let width = (args["width"] as? Int) ?? 512
                let height = (args["height"] as? Int) ?? 512
                guard (256...1536).contains(width), (256...1536).contains(height) else {
                    return ToolExecutionResult(success: false, output: "", error: "Image width and height must each be between 256 and 1536 pixels.")
                }
                
                // Record task in Activity Centre
                let taskId = UUID()
                let taskRecord = StudioTaskRecord(
                    id: taskId,
                    name: "Draw Things Art Generation",
                    studioId: "visual_art",
                    status: .running,
                    progress: 0.2,
                    statusDescription: "Sending prompt to the configured Draw Things model"
                )
                StudioRegistry.shared.recordTask(taskRecord)
                
                let outputDir = WitnessPaths.assets.appendingPathComponent("art", isDirectory: true)
                do {
                    try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
                    let imageData = try await DrawThingsImageGenerator.generate(prompt: generationPrompt, width: width, height: height)
                    var outputPaths: [String] = []
                    for (index, data) in imageData.enumerated() {
                        let token = creationKey.map(CreativeArtifactGenerator.stableArtifactToken) ?? UUID().uuidString
                        let filename = imageData.count > 1 ? "art_\(token)_\(index + 1).png" : "art_\(token).png"
                        let fileURL = outputDir.appendingPathComponent(filename)
                        if creationKey != nil, FileManager.default.fileExists(atPath: fileURL.path) {
                            outputPaths.append(fileURL.path)
                            let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                            StudioRegistry.shared.recordAsset(UnifiedAsset(
                                name: "AI Artwork — \(String(prompt.prefix(40)))", type: .image, studioId: "visual_art",
                                filePath: fileURL.path, fileSizeBytes: Int64(size),
                                metadata: ["Prompt": generationPrompt, "Resolution": "\(width)x\(height)", "Engine": "Draw Things", "CreationKey": creationKey ?? ""],
                                tags: ["AI Art", "Draw Things", "Recovered"]
                            ))
                            continue
                        }
                        try data.write(to: fileURL, options: .atomic)
                        outputPaths.append(fileURL.path)
                        StudioRegistry.shared.recordAsset(UnifiedAsset(
                            name: "AI Artwork — \(String(prompt.prefix(40)))",
                            type: .image,
                            studioId: "visual_art",
                            filePath: fileURL.path,
                            fileSizeBytes: Int64(data.count),
                            metadata: ["Prompt": generationPrompt, "Resolution": "\(width)x\(height)", "Engine": "Draw Things", "CreationKey": creationKey ?? ""],
                            tags: ["AI Art", "Draw Things", "Diffusion", "\(index + 1)/\(imageData.count)"]
                        ))
                    }
                    StudioRegistry.shared.updateTask(id: taskId, status: .completed, progress: 1.0, description: "Generated \(outputPaths.count) image(s)")
                    return ToolExecutionResult(success: true, output: "Generated \(outputPaths.count) image(s) with Draw Things at \(width)x\(height).\n" + outputPaths.joined(separator: "\n"))
                } catch {
                    let serverReady = await DrawThingsImageGenerator.apiIsReady()
                    let detail = serverReady
                        ? error.localizedDescription
                        : "Draw Things API is not running. In Draw Things, enable its HTTP API server on localhost port 7860, then retry."
                    StudioRegistry.shared.updateTask(id: taskId, status: .failed, progress: 0.0, description: "Image generation failed", error: detail)
                    return ToolExecutionResult(success: false, output: "", error: detail)
                }
            }
        ))

        register(tool: ToolDefinition(
            id: "create_document_artifact",
            name: "Create Document Artifact",
            description: "Save finished Markdown, plain text, JSON, or source code as a real local file in Witness/Assets/Generated, register it in the Asset Library, and return its path.",
            parameters: [
                ToolParameterSchema(name: "filename", type: "string", description: "A concise filename with a matching extension such as .md, .txt, .json, .swift, .py, or .html"),
                ToolParameterSchema(name: "content", type: "string", description: "The complete final contents of the file"),
                ToolParameterSchema(name: "title", type: "string", description: "Human-readable artifact title", required: false),
                ToolParameterSchema(name: "idempotency_key", type: "string", description: "Optional stable key used to reuse a saved matching document", required: false)
            ],
            requiredTier: .assist,
            requiresExplicitApproval: true,
            handler: { args in
                guard let rawName = args["filename"] as? String,
                      let content = args["content"] as? String,
                      !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return ToolExecutionResult(success: false, output: "", error: "A filename and complete non-empty content are required.")
                }
                let safeName = URL(fileURLWithPath: rawName).lastPathComponent
                    .replacingOccurrences(of: "..", with: "")
                let creationKey = args["idempotency_key"] as? String
                let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                if let existing = CreativeArtifactGenerator.existingAsset(for: creationKey) {
                    return ToolExecutionResult(success: true, output: "Reused the previously saved matching document:\n\(existing.filePath)")
                }
                let allowedExtensions: Set<String> = ["md", "txt", "json", "swift", "py", "html", "css", "js", "ts", "csv", "sh", "rs", "go", "java"]
                guard !safeName.isEmpty, allowedExtensions.contains(URL(fileURLWithPath: safeName).pathExtension.lowercased()) else {
                    return ToolExecutionResult(success: false, output: "", error: "Use a supported Markdown, text, data, or source-code filename extension.")
                }
                let directory = WitnessPaths.assets.appendingPathComponent("Generated", isDirectory: true)
                let fileURL = directory.appendingPathComponent(safeName).standardizedFileURL
                guard fileURL.deletingLastPathComponent() == directory.standardizedFileURL else {
                    return ToolExecutionResult(success: false, output: "", error: "The filename must stay inside Witness/Assets/Generated.")
                }
                guard content.utf8.count <= 10 * 1024 * 1024 else {
                    return ToolExecutionResult(success: false, output: "", error: "Generated documents are limited to 10 MB.")
                }
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    if FileManager.default.fileExists(atPath: fileURL.path), let creationKey {
                        let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                        let sourceExtensions = ["swift", "py", "html", "css", "js", "ts", "sh", "rs", "go", "java"]
                        let isSource = sourceExtensions.contains(fileURL.pathExtension.lowercased())
                        let recovered = UnifiedAsset(name: title?.isEmpty == false ? title! : safeName,
                                                     type: isSource ? .code : .document, studioId: "publishing", filePath: fileURL.path,
                                                     fileSizeBytes: Int64(size), metadata: ["Format": fileURL.pathExtension.uppercased(), "CreationKey": creationKey],
                                                     tags: ["Generated", "Document"])
                        StudioRegistry.shared.recordAsset(recovered)
                        return ToolExecutionResult(success: true, output: "Recovered the matching saved document:\n\(fileURL.path)")
                    }
                    guard !FileManager.default.fileExists(atPath: fileURL.path) else {
                        return ToolExecutionResult(success: false, output: "", error: "\(safeName) already exists. Choose a new filename to avoid overwriting it.")
                    }
                    try Data(content.utf8).write(to: fileURL, options: .atomic)
                    let isSource = ["swift", "py", "html", "css", "js", "ts", "sh", "rs", "go", "java"].contains(fileURL.pathExtension.lowercased())
                    let asset = UnifiedAsset(name: title?.isEmpty == false ? title! : safeName,
                                             type: isSource ? .code : .document, studioId: "publishing", filePath: fileURL.path,
                                             fileSizeBytes: Int64(content.utf8.count), metadata: ["Format": fileURL.pathExtension.uppercased(), "CreationKey": creationKey ?? ""],
                                             tags: ["Generated", "Document"])
                    StudioRegistry.shared.recordAsset(asset)
                    return ToolExecutionResult(success: true, output: "Created and registered the finished artifact at:\n\(fileURL.path)")
                } catch {
                    return ToolExecutionResult(success: false, output: "", error: "Could not save artifact: \(error.localizedDescription)")
                }
            }
        ))

        register(tool: ToolDefinition(
            id: "create_ken_burns_film",
            name: "Create Motion Film from Image",
            description: "Render a real H.264 1080p MP4 from an existing Witness image using a smooth Ken Burns camera move. For a prompt-only film, first generate a still with draw_things_art_generate, then pass its returned image path here. Saves and registers the MP4.",
            parameters: [
                ToolParameterSchema(name: "image_path", type: "string", description: "Path returned by the image generation tool or an image in the Witness Assets folder"),
                ToolParameterSchema(name: "prompt", type: "string", description: "Film title or visual direction for artifact metadata"),
                ToolParameterSchema(name: "duration_seconds", type: "number", description: "Duration from 3 to 30 seconds", required: false),
                ToolParameterSchema(name: "idempotency_key", type: "string", description: "Optional stable key used to reuse a previously rendered film", required: false)
            ],
            requiredTier: .assist,
            requiresExplicitApproval: false,
            handler: { args in
                guard let imagePath = args["image_path"] as? String,
                      let prompt = args["prompt"] as? String else {
                    return ToolExecutionResult(success: false, output: "", error: "image_path and prompt are required.")
                }
                let duration = (args["duration_seconds"] as? Double) ?? 8
                do {
                    let asset = try await CreativeArtifactGenerator.createKenBurnsVideo(imagePath: imagePath, prompt: prompt, duration: duration,
                                                                                        idempotencyKey: args["idempotency_key"] as? String)
                    return ToolExecutionResult(success: true, output: "Rendered and registered the MP4 film (\(asset.metadata["Duration"] ?? "") at 1080p/24 fps):\n\(asset.filePath)")
                } catch {
                    return ToolExecutionResult(success: false, output: "", error: error.localizedDescription)
                }
            }
        ))

        register(tool: ToolDefinition(
            id: "create_ambient_soundscape",
            name: "Create Ambient Soundscape",
            description: "Create a real local 48 kHz stereo WAV using procedural noise or synthesizer tones. This is an ambient texture generator, not a neural instrument or vocal composer. Saves and registers the audio file.",
            parameters: [
                ToolParameterSchema(name: "prompt", type: "string", description: "Soundscape purpose and mood for artifact metadata"),
                ToolParameterSchema(name: "style", type: "string", description: "One of rain, wind, drone, or space"),
                ToolParameterSchema(name: "duration_seconds", type: "number", description: "Duration from 5 to 300 seconds", required: false),
                ToolParameterSchema(name: "idempotency_key", type: "string", description: "Optional stable key used to reuse a previously rendered soundscape", required: false)
            ],
            requiredTier: .assist,
            requiresExplicitApproval: false,
            handler: { args in
                guard let prompt = args["prompt"] as? String, let style = args["style"] as? String else {
                    return ToolExecutionResult(success: false, output: "", error: "prompt and style are required.")
                }
                let duration = (args["duration_seconds"] as? Double) ?? 30
                do {
                    let asset = try await CreativeArtifactGenerator.createAmbientAudio(prompt: prompt, style: style, duration: duration,
                                                                                       idempotencyKey: args["idempotency_key"] as? String)
                    return ToolExecutionResult(success: true, output: "Rendered and registered the procedural soundscape (\(asset.metadata["Style"] ?? "ambient"), \(asset.metadata["Duration"] ?? "")):\n\(asset.filePath)")
                } catch {
                    return ToolExecutionResult(success: false, output: "", error: error.localizedDescription)
                }
            }
        ))
    }
}
