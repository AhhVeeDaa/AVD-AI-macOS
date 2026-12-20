import Foundation

public struct WitnessMessage: Identifiable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let role: String // "user", "assistant", "system", "tool"
    public let content: String
    public var toolActionId: String?
    public var toolResult: String?
    
    public init(id: UUID = UUID(), timestamp: Date = Date(), role: String, content: String, toolActionId: String? = nil, toolResult: String? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.role = role
        self.content = content
        self.toolActionId = toolActionId
        self.toolResult = toolResult
    }
}

public struct ConversationSession: Identifiable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var messages: [WitnessMessage]
    public let createdAt: Date
    public var updatedAt: Date
    
    public init(id: UUID = UUID(), title: String, messages: [WitnessMessage] = [], createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public final class CoreOrchestrator: @unchecked Sendable {
    public static let shared = CoreOrchestrator()
    
    private let queue = DispatchQueue(label: "com.awitness.orchestrator", attributes: .concurrent)
    private var sessions: [ConversationSession] = []
    private var currentSessionId: UUID?
    private let storageURL: URL
    
    // Dependencies
    private let memoryManager = MemoryManager.shared
    private let permissionEngine = PermissionEngine.shared
    private let modelRouter = ModelRouter.shared
    private let identityLoader = WitnessIdentityLoader.shared
    private let toolRegistry = ToolRegistry.shared
    private let studioRegistry = StudioRegistry.shared
    private var activeStreamTask: Task<Void, Never>? = nil
    private var activeToolTask: Task<ToolExecutionResult, Never>? = nil
    private var activeToolTaskID: UUID?
    private var runPaused = false
    private var pendingToolWorkflows: [UUID: PendingToolWorkflow] = [:]

    private struct PendingToolWorkflow: @unchecked Sendable {
        let contextMessages: [ChatMessagePayload]
        let originalReply: String
        let toolCallCount: Int
        let lastToolSignature: String
        let onToken: @Sendable (String) -> Void
        let onToolActionProposed: (@Sendable (PendingToolAction) -> Void)?
        let onComplete: @Sendable (Result<String, Error>) -> Void
    }
    
    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let witnessDir = appSupport.appendingPathComponent("Witness", isDirectory: true)
        try? FileManager.default.createDirectory(at: witnessDir, withIntermediateDirectories: true)
        self.storageURL = witnessDir.appendingPathComponent("conversations.json")
        loadConversations()
    }
    
    // MARK: - Conversation Management
    
    public func getSessions() -> [ConversationSession] {
        queue.sync { self.sessions }
    }
    
    public func getActiveSession() -> ConversationSession? {
        queue.sync {
            if let id = currentSessionId {
                return sessions.first(where: { $0.id == id })
            }
            return sessions.first
        }
    }
    
    public func selectSession(id: UUID) {
        queue.sync {
            if sessions.contains(where: { $0.id == id }) {
                currentSessionId = id
            }
        }
    }
    
    public func createNewSession(title: String = "New Conversation") -> ConversationSession {
        return queue.sync {
            let session = ConversationSession(title: title)
            sessions.insert(session, at: 0)
            currentSessionId = session.id
            saveConversations()
            return session
        }
    }
    
    public func deleteSession(id: UUID) {
        queue.sync {
            sessions.removeAll { $0.id == id }
            if currentSessionId == id {
                currentSessionId = sessions.first?.id
            }
            if sessions.isEmpty {
                let fallback = ConversationSession(title: "Default Conversation")
                sessions.append(fallback)
                currentSessionId = fallback.id
            }
            saveConversations()
        }
    }
    
    public func searchConversations(query: String) -> [ConversationSession] {
        let q = query.lowercased()
        guard !q.isEmpty else { return getSessions() }
        return queue.sync {
            self.sessions.filter { session in
                if session.title.lowercased().contains(q) { return true }
                return session.messages.contains(where: { $0.content.lowercased().contains(q) })
            }
        }
    }
    
    // MARK: - Message Processing & Governed Tool Pipeline
    
    public func cancelActiveStream() {
        queue.async(flags: .barrier) {
            self.runPaused = false
            self.activeStreamTask?.cancel()
            self.activeStreamTask = nil
            self.activeToolTask?.cancel()
            self.activeToolTask = nil
            self.activeToolTaskID = nil
        }
    }

    /// Pauses model/workflow transitions. A command already running is allowed to
    /// finish; the workflow waits before requesting the next model step.
    public func pauseActiveRun() {
        queue.sync(flags: .barrier) { self.runPaused = true }
    }

    public func resumeActiveRun() {
        queue.sync(flags: .barrier) { self.runPaused = false }
    }

    private func waitIfPaused() async throws {
        while queue.sync(flags: .barrier, execute: { runPaused }) {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    public func processUserMessage(
        text: String,
        useRuntimeKernel: Bool = true,
        onToken: @escaping @Sendable (String) -> Void,
        onToolActionProposed: (@Sendable (PendingToolAction) -> Void)? = nil,
        onComplete: @escaping @Sendable (Result<String, Error>) -> Void,
        onProgress: (@Sendable (String) -> Void)? = nil
    ) {
        queue.sync(flags: .barrier) { runPaused = false }
        // Enforce permissions: processing dialogue is ASSIST tier
        guard permissionEngine.evaluate(actionTier: .assist, description: "Process user query and generate response") else {
            let deniedMsg = "Action was prevented by active permission level (\(permissionEngine.currentTier.rawValue))."
            onComplete(.failure(NSError(domain: "Witness", code: 403, userInfo: [NSLocalizedDescriptionKey: deniedMsg])))
            return
        }
        
        let userMsg = WitnessMessage(role: "user", content: text)
        
        // Append user message to active session
        queue.sync {
            if let idx = sessions.firstIndex(where: { $0.id == currentSessionId }) {
                sessions[idx].messages.append(userMsg)
                sessions[idx].updatedAt = Date()
                if sessions[idx].messages.count == 1 {
                    let preview = String(text.prefix(32))
                    sessions[idx].title = preview.isEmpty ? "Conversation" : preview
                }
                saveConversations()
            }
        }
        
        // Record Working Memory (transient, in-session)
        _ = memoryManager.record(tier: .working, content: "Query: \(text)", provenance: .userStatement, importance: 0.5)
        
        // Assemble Prompt Context
        // Use runtime identity kernel for fast inference unless deep prompt is requested
        let systemPrompt = useRuntimeKernel ? identityLoader.getRuntimeKernelPrompt() : identityLoader.getSystemPrompt()
        
        // Dynamic real-time system clock
        let temporalContext = SystemContextService.shared.getCurrentContext().promptDescription
        
        // Active Discovered Device Capabilities (Applications, CLI tools, AI runtimes, Workspaces)
        let activeCaps = DeviceDiscoveryService.shared.allCapabilities().filter { $0.isEnabled }
        var capabilitiesPrompt = ""
        if !activeCaps.isEmpty {
            let capSummary = activeCaps.prefix(20).map { "• [\($0.category.rawValue)] \($0.name) (\($0.pathOrEndpoint))" }.joined(separator: "\n")
            capabilitiesPrompt = "[DISCOVERED HOST CAPABILITIES (\(activeCaps.count) active)]\n" + capSummary
            if activeCaps.count > 20 {
                capabilitiesPrompt += "\n... and \(activeCaps.count - 20) more available capabilities."
            }
        }
        
        // BM25/Lexical intelligent memory retrieval based on user query
        let memoryContext = memoryManager.retrieveRelevantContext(query: text, maxTokens: 800)
        
        // Tool registry prompt
        let toolPrompt = toolRegistry.generateToolPrompt()
        
        var fullSystemInstruction = systemPrompt + "\n\n" + temporalContext
        if !capabilitiesPrompt.isEmpty {
            fullSystemInstruction += "\n\n" + capabilitiesPrompt
        }
        if !memoryContext.isEmpty {
            fullSystemInstruction += "\n\n" + memoryContext
        }
        if !toolPrompt.isEmpty {
            fullSystemInstruction += "\n\n" + toolPrompt
        }
        
        // History payload with bounded sliding context window (last 10 messages)
        var payloads: [ChatMessagePayload] = [
            ChatMessagePayload(role: "system", content: fullSystemInstruction)
        ]
        
        queue.sync {
            if let active = sessions.first(where: { $0.id == currentSessionId }) {
                let recents = active.messages.suffix(10)
                for m in recents {
                    payloads.append(ChatMessagePayload(role: m.role, content: m.content))
                }
            }
        }
        
        // Stream from Model Router
        let task = Task { [weak self] in
            guard let self = self else { return }
            if let plan = CreationPlanner.plan(for: text) {
                await self.executePlannedCreation(plan, contextMessages: payloads, onToken: onToken,
                                                  onComplete: onComplete, onProgress: onProgress)
                return
            }
            var fullAssistantReply = ""
            do {
                let stream = self.modelRouter.streamResponse(messages: payloads)
                for try await token in stream {
                    if Task.isCancelled {
                        break
                    }
                    fullAssistantReply += token
                }
                try await self.waitIfPaused()
                
                if Task.isCancelled {
                    if !fullAssistantReply.isEmpty {
                        self.recordAssistantMessage(fullAssistantReply + " [Interrupted]")
                    }
                    onComplete(.failure(CancellationError()))
                    return
                }
                
                // Inspect for tool invocations formatted in ```tool_call ... ```
                if let toolAction = self.extractToolCall(from: fullAssistantReply) {
                    await self.handleToolCall(
                        action: toolAction,
                        originalReply: fullAssistantReply,
                        contextMessages: payloads,
                        onToken: onToken,
                        onProposed: onToolActionProposed,
                        onComplete: onComplete
                    )
                    return
                }

                // Tool instructions are generated in-band by local models. Keep the
                // response buffered until parsing finishes so a tool_call envelope
                // is never shown to the user as ordinary assistant text.
                onToken(fullAssistantReply)
                
                // Regular response completion
                self.recordAssistantMessage(fullAssistantReply)
                
                // Consolidate episodic memory only if response is meaningful (>25 chars)
                if fullAssistantReply.count > 25 {
                    _ = self.memoryManager.record(
                        tier: .episodic,
                        content: "Witness responded: \"\(fullAssistantReply.prefix(120))...\"",
                        provenance: .modelDerived,
                        importance: 0.4
                    )
                }
                
                onComplete(.success(fullAssistantReply))
            } catch {
                onComplete(.failure(error))
            }
        }
        queue.async(flags: .barrier) {
            self.activeStreamTask = task
        }
    }
    
    private func executePlannedCreation(
        _ plan: CreationPlan,
        contextMessages: [ChatMessagePayload],
        onToken: @escaping @Sendable (String) -> Void,
        onComplete: @escaping @Sendable (Result<String, Error>) -> Void,
        onProgress: (@Sendable (String) -> Void)?
    ) async {
        let reusable = CreativeArtifactGenerator.existingAsset(for: plan.idempotencyKey)
        if let reusable {
            let message = "Reused the finished artifact from this matching request:\n\(reusable.filePath)"
            recordAssistantMessage(message)
            onToken(message)
            onComplete(.success(message))
            return
        }

        let taskID = UUID()
        studioRegistry.recordTask(StudioTaskRecord(id: taskID, name: "Create \(plan.kind.rawValue.capitalized)",
                                                   studioId: "creation_planner", status: .running, progress: 0.05,
                                                   statusDescription: "Checking the required local tools"))
        do {
            try Task.checkCancellation()
            onProgress?("Checking local creation tools…")
            var output = ""
            switch plan.kind {
            case .image:
                guard await DrawThingsImageGenerator.apiIsReady() else {
                    throw NSError(domain: "Witness.CreationPlanner", code: 503,
                                  userInfo: [NSLocalizedDescriptionKey: "Image creation needs the Draw Things local HTTP API. Open Draw Things and enable its API server on localhost port 7860, then retry."])
                }
                onProgress?("Generating the image with Draw Things…")
                output = try await runPlannedTool("draw_things_art_generate", args: [
                    "prompt": plan.prompt, "width": 768, "height": 768, "idempotency_key": plan.idempotencyKey
                ])
                try await waitIfPaused()
            case .video:
                var source = CreativeArtifactGenerator.existingAsset(for: plan.idempotencyKey + "-source")
                let imageBackendReady = source != nil ? true : await DrawThingsImageGenerator.apiIsReady()
                guard imageBackendReady else {
                    throw NSError(domain: "Witness.CreationPlanner", code: 503,
                                  userInfo: [NSLocalizedDescriptionKey: "A prompt-only motion film needs Draw Things to make its source image. Enable its local HTTP API on port 7860, then retry. Existing Witness images can be animated directly from the Creative Studio."])
                }
                guard GovernedCommandRunner.executableURL(named: "ffmpeg") != nil else {
                    throw NSError(domain: "Witness.CreationPlanner", code: 404, userInfo: [NSLocalizedDescriptionKey: "FFmpeg is needed to render the MP4. Install FFmpeg and retry."])
                }
                onProgress?("Generating the film’s source image…")
                if source == nil {
                    _ = try await runPlannedTool("draw_things_art_generate", args: [
                        "prompt": "Cinematic storyboard still for: \(plan.prompt)", "width": 1024, "height": 576,
                        "idempotency_key": plan.idempotencyKey + "-source"
                    ])
                    source = CreativeArtifactGenerator.existingAsset(for: plan.idempotencyKey + "-source")
                    try await waitIfPaused()
                }
                guard let source else {
                    throw NSError(domain: "Witness.CreationPlanner", code: 500, userInfo: [NSLocalizedDescriptionKey: "Draw Things returned without registering its source image."])
                }
                try await waitIfPaused()
                onProgress?("Rendering a 1080p motion film from that still…")
                output = try await runPlannedTool("create_ken_burns_film", args: [
                    "image_path": source.filePath, "prompt": plan.prompt, "duration_seconds": 8,
                    "idempotency_key": plan.idempotencyKey
                ])
                try await waitIfPaused()
            case .audio:
                guard GovernedCommandRunner.executableURL(named: "ffmpeg") != nil else {
                    throw NSError(domain: "Witness.CreationPlanner", code: 404, userInfo: [NSLocalizedDescriptionKey: "FFmpeg is needed to render the WAV. Install FFmpeg and retry."])
                }
                let lower = plan.prompt.lowercased()
                let style = ["wind", "drone", "space", "rain"].first { lower.contains($0) } ?? "rain"
                onProgress?("Rendering a local \(style) soundscape…")
                output = try await runPlannedTool("create_ambient_soundscape", args: [
                    "prompt": plan.prompt, "style": style, "duration_seconds": 30,
                    "idempotency_key": plan.idempotencyKey
                ])
                try await waitIfPaused()
            case .document:
                onProgress?("Drafting the complete document with the selected model…")
                switch await modelRouter.checkHealth() {
                case .success: break
                case .failure(let error): throw error
                }
                var documentContext = contextMessages
                if let first = documentContext.first, first.role == "system" {
                    let formatInstruction = plan.fileExtension == "md"
                        ? "Return only the complete document body in Markdown."
                        : "Return only the complete source file in the requested \(plan.fileExtension.uppercased()) format, with no Markdown fences."
                    documentContext[0] = ChatMessagePayload(role: "system", content: first.content + "\n\n[DOCUMENT DELIVERY PLAN]\nCreate the complete finished artifact requested by the user. \(formatInstruction) Do not call tools and do not claim it is saved; Witness will save and verify the file after drafting.")
                }
                var content = ""
                for try await token in modelRouter.streamResponse(messages: documentContext) {
                    try Task.checkCancellation()
                    content += token
                }
                try await waitIfPaused()
                guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw NSError(domain: "Witness.CreationPlanner", code: 502, userInfo: [NSLocalizedDescriptionKey: "The model returned an empty document."])
                }
                onProgress?("Saving and verifying the document artifact…")
                output = try await runPlannedTool("create_document_artifact", args: [
                    "filename": "witness-\(plan.idempotencyKey).\(plan.fileExtension)", "content": content,
                    "title": String(plan.prompt.prefix(80)), "idempotency_key": plan.idempotencyKey
                ])
                try await waitIfPaused()
            }
            try Task.checkCancellation()
            studioRegistry.updateTask(id: taskID, status: .completed, progress: 1, description: "Artifact created and registered")
            let message = "Creation complete. The finished artifact is saved and registered in the Asset Library.\n\n\(output)"
            recordAssistantMessage(message)
            onToken(message)
            onComplete(.success(message))
        } catch is CancellationError {
            studioRegistry.updateTask(id: taskID, status: .cancelled, progress: 0, description: "Stopped by user", error: "Cancelled")
            onComplete(.failure(CancellationError()))
        } catch {
            studioRegistry.updateTask(id: taskID, status: .failed, progress: 0, description: "Creation failed", error: error.localizedDescription)
            onComplete(.failure(error))
        }
    }

    private func runPlannedTool(_ id: String, args: [String: Any]) async throws -> String {
        guard let tool = toolRegistry.tool(named: id) else {
            throw NSError(domain: "Witness.CreationPlanner", code: 404, userInfo: [NSLocalizedDescriptionKey: "Required tool '\(id)' is unavailable."])
        }
        guard permissionEngine.evaluate(actionTier: tool.requiredTier, description: "Planned creation step: \(tool.name)") else {
            throw NSError(domain: "Witness.CreationPlanner", code: 403, userInfo: [NSLocalizedDescriptionKey: "Current permission level blocks \(tool.name)."])
        }
        let result = try await tool.handler(args)
        guard result.success else {
            throw NSError(domain: "Witness.CreationPlanner", code: 500, userInfo: [NSLocalizedDescriptionKey: result.error ?? "\(tool.name) failed."])
        }
        return result.output
    }

    // MARK: - Tool Calling & Governed Execution
    
    private func extractToolCall(from text: String) -> (toolId: String, args: [String: Any])? {
        // Accept fenced calls and common local-model tool tokens. Find the end
        // of the JSON object by balancing braces (arguments may contain objects).
        let candidates: [String] = {
            var values: [String] = []
            if let r = text.range(of: "```tool_call"),
               let end = text.range(of: "```", range: r.upperBound..<text.endIndex) {
                values.append(String(text[r.upperBound..<end.lowerBound]))
            }
            if let r = text.range(of: "<|tool_call") {
                values.append(String(text[r.upperBound...]))
            }
            return values
        }()
        for candidate in candidates {
            guard let open = candidate.firstIndex(of: "{") else { continue }
            var depth = 0
            var inString = false
            var escaped = false
            var end: String.Index?
            for i in candidate[open...].indices {
                let c = candidate[i]
                if inString {
                    if escaped { escaped = false }
                    else if c == "\\" { escaped = true }
                    else if c == "\"" { inString = false }
                    continue
                }
                if c == "\"" { inString = true }
                else if c == "{" { depth += 1 }
                else if c == "}" {
                    depth -= 1
                    if depth == 0 { end = candidate.index(after: i); break }
                }
            }
            guard let end,
                  let data = String(candidate[open..<end]).data(using: .utf8),
                  let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let toolId = dict["tool"] as? String ?? dict["tool_id"] as? String ?? dict["name"] as? String
            else { continue }
            let params = dict["parameters"] as? [String: Any]
                ?? dict["arguments"] as? [String: Any]
                ?? dict["input"] as? [String: Any]
                ?? [:]
            return (toolId, params)
        }
        return nil
    }

    private func userFacingToolText(_ text: String) -> String {
        guard let start = text.range(of: "```tool_call"),
              let end = text.range(of: "```", range: start.upperBound..<text.endIndex) else { return "" }
        return String(text[..<start.lowerBound] + text[end.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func handleToolCall(
        action: (toolId: String, args: [String: Any]),
        originalReply: String,
        contextMessages: [ChatMessagePayload],
        onToken: @escaping @Sendable (String) -> Void,
        onProposed: (@Sendable (PendingToolAction) -> Void)?,
        onComplete: @escaping @Sendable (Result<String, Error>) -> Void,
        toolCallCount: Int = 0,
        lastToolSignature: String = ""
    ) async {
        do { try await waitIfPaused() }
        catch {
            onComplete(.failure(error))
            return
        }
        let visibleReply = userFacingToolText(originalReply)
        let visiblePrefix = visibleReply.isEmpty ? "" : visibleReply + "\n\n"
        // --- Tool call count guard ---
        let currentCount = toolCallCount + 1
        guard currentCount <= 20 else {
            let abortMsg = "\n\n⚠️ Tool call limit reached after 20 steps. The workflow stopped to prevent an uncontrolled loop."
            recordAssistantMessage(visiblePrefix + abortMsg.trimmingCharacters(in: .whitespacesAndNewlines))
            onComplete(.success(visiblePrefix + abortMsg.trimmingCharacters(in: .whitespacesAndNewlines)))
            return
        }

        // --- Loop detection: identical tool+args signature ---
        let argsData = (try? JSONSerialization.data(withJSONObject: action.args, options: [.sortedKeys])) ?? Data()
        let signature = "\(action.toolId):\(String(data: argsData, encoding: .utf8) ?? "")"
        if !lastToolSignature.isEmpty && signature == lastToolSignature {
            let loopMsg = "\n\n⚠️ Loop detected: the same tool call ('\(action.toolId)' with identical arguments) was invoked twice consecutively. Aborting to prevent an infinite loop."
            recordAssistantMessage(visiblePrefix + loopMsg.trimmingCharacters(in: .whitespacesAndNewlines))
            onComplete(.success(visiblePrefix + loopMsg.trimmingCharacters(in: .whitespacesAndNewlines)))
            return
        }

        guard let toolDef = toolRegistry.tool(named: action.toolId) else {
            let errMsg = "Tool '\(action.toolId)' not found in registry."
            recordAssistantMessage("\(visiblePrefix)[Tool Error: \(errMsg)]")
            onComplete(.success(visiblePrefix))
            return
        }

        // Parameter schema validation
        if case .failure(let err) = toolRegistry.validateParameters(tool: toolDef, args: action.args) {
            recordAssistantMessage("\(visiblePrefix)[Schema Validation Error: \(err.localizedDescription)]")
            onComplete(.success(visiblePrefix))
            return
        }

        // Check permission boundary
        guard permissionEngine.evaluate(actionTier: toolDef.requiredTier, description: "Invoke tool '\(toolDef.name)'") else {
            let deniedMsg = "\n\n⚠️ Action '\(toolDef.name)' was prevented by permission level (\(permissionEngine.currentTier.rawValue))."
            recordAssistantMessage(visiblePrefix + deniedMsg.trimmingCharacters(in: .whitespacesAndNewlines))
            onComplete(.success(visiblePrefix + deniedMsg.trimmingCharacters(in: .whitespacesAndNewlines)))
            return
        }

        // If explicit approval required or restricted tier, propose action
        if toolDef.requiresExplicitApproval || permissionEngine.currentTier == .restricted {
            let pending = PendingToolAction(
                toolId: toolDef.id,
                toolName: toolDef.name,
                arguments: action.args,
                requiredTier: toolDef.requiredTier
            )
            let workflow = PendingToolWorkflow(
                contextMessages: contextMessages,
                originalReply: originalReply,
                toolCallCount: currentCount,
                lastToolSignature: signature,
                onToken: onToken,
                onToolActionProposed: onProposed,
                onComplete: onComplete
            )
            queue.sync(flags: .barrier) {
                pendingToolWorkflows[pending.id] = workflow
            }
            onProposed?(pending)
            onComplete(.success("Waiting for approval to run \(toolDef.name)."))
            return
        }

        // --- Activity Centre: record task start ---
        let taskId = UUID()
        let taskRecord = StudioTaskRecord(
            id: taskId,
            name: "Tool: \(toolDef.name)",
            studioId: "orchestrator",
            status: .running,
            progress: 0.1,
            statusDescription: "Executing \(toolDef.id) with \(action.args.count) parameter(s)"
        )
        studioRegistry.recordTask(taskRecord)

        // --- Authorized: execute the tool, then continue the model workflow ---
        do {
            let res = try await toolDef.handler(action.args)

            // Activity Centre: success
            studioRegistry.updateTask(id: taskId, status: .completed, progress: 1.0,
                                      description: res.success ? "Completed successfully" : (res.error ?? "Returned failure"))

            await continueWorkflow(
                toolName: toolDef.name,
                result: res,
                contextMessages: contextMessages,
                originalReply: originalReply,
                toolCallCount: currentCount,
                lastToolSignature: signature,
                onToken: onToken,
                onProposed: onProposed,
                onComplete: onComplete
            )
        } catch is CancellationError {
            studioRegistry.updateTask(id: taskId, status: .failed, progress: 0.0,
                                      description: "Cancelled", error: "Stopped by user")
            onComplete(.failure(CancellationError()))
        } catch {
            studioRegistry.updateTask(id: taskId, status: .failed, progress: 0.0,
                                      description: "Execution failed", error: error.localizedDescription)
            let errBlock = "\n\n[Tool Execution Failed]: \(error.localizedDescription)"
            recordAssistantMessage(visiblePrefix + errBlock)
            onComplete(.success(visiblePrefix + errBlock))
        }
    }

    private func continueWorkflow(
        toolName: String,
        result: ToolExecutionResult,
        contextMessages: [ChatMessagePayload],
        originalReply: String,
        toolCallCount: Int,
        lastToolSignature: String,
        onToken: @escaping @Sendable (String) -> Void,
        onProposed: (@Sendable (PendingToolAction) -> Void)?,
        onComplete: @escaping @Sendable (Result<String, Error>) -> Void
    ) async {
        let resultText = result.success ? result.output : (result.error ?? result.output)
        let nextContext = contextMessages + [
            ChatMessagePayload(role: "assistant", content: originalReply),
            ChatMessagePayload(role: "tool", content: "Tool '\(toolName)' finished (success: \(result.success)).\n\(resultText)")
        ]
        do {
            var nextReply = ""
            let stream = modelRouter.streamResponse(messages: nextContext)
            for try await token in stream {
                try Task.checkCancellation()
                nextReply += token
            }
            try await waitIfPaused()
            if let nextAction = extractToolCall(from: nextReply) {
                await handleToolCall(
                    action: nextAction,
                    originalReply: nextReply,
                    contextMessages: nextContext,
                    onToken: onToken,
                    onProposed: onProposed,
                    onComplete: onComplete,
                    toolCallCount: toolCallCount,
                    lastToolSignature: lastToolSignature
                )
            } else {
                let visible = userFacingToolText(nextReply)
                onToken(visible)
                recordAssistantMessage(visible)
                onComplete(.success(visible))
            }
        } catch {
            onComplete(.failure(error))
        }
    }
    
    public func executePendingAction(_ action: PendingToolAction) async -> ToolExecutionResult {
        let taskID = UUID()
        let task = Task { await self.executePendingActionWork(action) }
        queue.sync(flags: .barrier) {
            activeToolTask = task
            activeToolTaskID = taskID
        }
        let result = await task.value
        queue.sync(flags: .barrier) {
            if activeToolTaskID == taskID {
                activeToolTask = nil
                activeToolTaskID = nil
            }
        }
        return result
    }

    private func executePendingActionWork(_ action: PendingToolAction) async -> ToolExecutionResult {
        guard let toolDef = toolRegistry.tool(named: action.toolId) else {
            return ToolExecutionResult(success: false, output: "", error: "Tool not registered")
        }

        let workflow = queue.sync(flags: .barrier) {
            pendingToolWorkflows.removeValue(forKey: action.id)
        }
        
        // Audit log explicit user approval
        _ = permissionEngine.evaluate(actionTier: toolDef.requiredTier, description: "User explicitly approved tool '\(toolDef.name)'")
        
        let taskID = UUID()
        studioRegistry.recordTask(StudioTaskRecord(
            id: taskID,
            name: "Tool: \(toolDef.name)",
            studioId: "orchestrator",
            status: .running,
            progress: 0.1,
            statusDescription: "Running approved action until completion"
        ))

        do {
            let result = try await toolDef.handler(action.arguments)
            studioRegistry.updateTask(
                id: taskID,
                status: result.success ? .completed : .failed,
                progress: result.success ? 1.0 : 0.0,
                description: result.success ? "Completed successfully" : (result.error ?? "Command failed"),
                error: result.success ? nil : result.error
            )
            if let workflow {
                await continueWorkflow(
                    toolName: toolDef.name,
                    result: result,
                    contextMessages: workflow.contextMessages,
                    originalReply: workflow.originalReply,
                    toolCallCount: workflow.toolCallCount,
                    lastToolSignature: workflow.lastToolSignature,
                    onToken: workflow.onToken,
                    onProposed: workflow.onToolActionProposed,
                    onComplete: workflow.onComplete
                )
            } else {
                recordAssistantMessage("[Approved Tool '\(toolDef.name)' Executed]:\n\(result.output)")
            }
            return result
        } catch {
            studioRegistry.updateTask(id: taskID, status: .failed, progress: 0.0, description: "Execution failed", error: error.localizedDescription)
            let errResult = ToolExecutionResult(success: false, output: "", error: error.localizedDescription)
            if let workflow {
                await continueWorkflow(
                    toolName: toolDef.name,
                    result: errResult,
                    contextMessages: workflow.contextMessages,
                    originalReply: workflow.originalReply,
                    toolCallCount: workflow.toolCallCount,
                    lastToolSignature: workflow.lastToolSignature,
                    onToken: workflow.onToken,
                    onProposed: workflow.onToolActionProposed,
                    onComplete: workflow.onComplete
                )
            } else {
                recordAssistantMessage("[Approved Tool '\(toolDef.name)' Failed]: \(error.localizedDescription)")
            }
            return errResult
        }
    }
    
    private func recordAssistantMessage(_ text: String) {
        let assistantMsg = WitnessMessage(role: "assistant", content: text)
        queue.sync {
            if let idx = self.sessions.firstIndex(where: { $0.id == self.currentSessionId }) {
                self.sessions[idx].messages.append(assistantMsg)
                self.sessions[idx].updatedAt = Date()
                self.saveConversations()
            }
        }
    }
    
    private func loadConversations() {
        guard let data = try? Data(contentsOf: storageURL) else {
            initDefaultSession()
            return
        }
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        if let list = try? decoder.decode([ConversationSession].self, from: data), !list.isEmpty {
            self.sessions = list
            self.currentSessionId = list.first?.id
            return
        }
        
        // Fallback for sessions encoded with secondary date strategy
        let secondaryDecoder = JSONDecoder()
        if let list = try? secondaryDecoder.decode([ConversationSession].self, from: data), !list.isEmpty {
            self.sessions = list
            self.currentSessionId = list.first?.id
            return
        }
        
        initDefaultSession()
    }
    
    private func initDefaultSession() {
        let defaultSession = ConversationSession(title: "Initial Session")
        self.sessions = [defaultSession]
        self.currentSessionId = defaultSession.id
        saveConversations()
    }
    
    private func saveConversations() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(self.sessions) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
