import SwiftUI
import AppKit
import AVDCore

public enum InteractionMode: String, CaseIterable, Sendable {
    case text = "TEXT MODE"
    case presence = "PRESENCE MODE"
}

@MainActor
final class AppViewModel: ObservableObject {
    @Published var activeInteractionMode: InteractionMode = .text
    
    @Published var sessions: [ConversationSession] = []
    @Published var activeSession: ConversationSession?
    @Published var currentStreamingText: String = ""
    @Published var isStreaming: Bool = false
    @Published var statusMessage: String = ""
    @Published var connectionStatus: String = "Checking..."
    @Published var isConnected: Bool = false
    @Published var conversationSearchQuery: String = ""
    
    // Model configuration
    @Published var selectedProvider: ModelProviderType = .ollama
    @Published var host: String = "127.0.0.1"
    @Published var portString: String = "11434"
    @Published var modelName: String = "qwen3.5:4b"
    @Published var localMLXModels: [LocalMLXModel] = []
    @Published var temperature: Double = 0.7
    @Published var useRuntimeKernel: Bool = true
    
    // Permission tier
    @Published var permissionTier: PermissionTier = .assist
    @Published var auditRecords: [PermissionAuditRecord] = []
    
    // Governed Agency & Tools
    @Published var registeredTools: [ToolDefinition] = []
    @Published var pendingToolAction: PendingToolAction? = nil
    @Published var runRecords: [WitnessRunRecord] = []
    @Published var currentRunID: UUID? = nil
    @Published var isRunPaused: Bool = false
    @Published var diagnosticEntries: [DiagnosticEntry] = []
    @Published var isRunningDiagnostics: Bool = false
    
    // Memory
    @Published var memoryItems: [MemoryItem] = []
    @Published var selectedMemoryTier: MemoryTier? = nil
    @Published var memorySearchQuery: String = ""
    
    // Identity
    @Published var identity: WitnessIdentity = WitnessIdentity.default
    
    // Voice Subsystem
    @ObservedObject var voiceManager = VoiceManager.shared
    @Published var voiceEnabled: Bool = false
    
    // Device Intelligence & Capabilities
    @Published var discoveredCapabilities: [DiscoveredCapability] = []
    @Published var selectedCapabilityCategory: DeviceItemCategory? = nil
    @Published var specialistAgentProfiles: [SpecialistAgentProfile] = []
    @Published var modelRegistryEntries: [ModelRegistryEntry] = []
    @Published var activeAgentAssessment: TaskComplexityAssessment? = nil
    @Published var isDiscoveringDevices: Bool = false
    
    // Studios, Projects & Tasks Ecosystem
    @Published var studios: [StudioManifest] = []
    @Published var assets: [UnifiedAsset] = []
    @Published var projects: [StudioProject] = []
    @Published var tasks: [StudioTaskRecord] = []
    @Published var selectedStudioId: String? = "creative"
    
    // Generation Timing & Analytics
    @Published var generationStartTime: Date? = nil
    @Published var lastResponseDuration: TimeInterval? = nil
    
    // Constant Computing (v1.7.1)
    @Published var operatingProfile: OperatingProfile = .balanced
    @Published var indicatorState: MultiTierIndicatorState = MultiTierIndicatorState()
    @Published var contextItems: [ContextItem] = []
    @Published var activePredictions: [PredictiveItem] = []
    @Published var telemetryRecords: [TaskTelemetryRecord] = []
    
    // External Model Interface & Pending Queue (v1.7.1 Refinement)
    @Published var externalProviders: [ExternalModelProvider] = []
    @Published var delegationAuditLogs: [DelegationAuditRecord] = []
    @Published var pendingMessageQueue: [String] = []
    
    private let externalModelBridge = ExternalModelBridge.shared
    
    private let constantComputing = ConstantComputingKernel.shared
    private let contextualKernel = ContextualKernel.shared
    private let predictiveEngine = PredictiveOperationsEngine.shared
    private let telemetry = OperationalTelemetry.shared
    
    private let orchestrator = CoreOrchestrator.shared
    private let memoryManager = MemoryManager.shared
    private let permissionEngine = PermissionEngine.shared
    private let modelRouter = ModelRouter.shared
    private let identityLoader = WitnessIdentityLoader.shared
    private let toolRegistry = ToolRegistry.shared
    private let discoveryService = DeviceDiscoveryService.shared
    private let decisionLayer = DecisionLayer.shared
    private let modelRegistry = ModelRegistry.shared
    private let studioRegistry = StudioRegistry.shared
    private let notificationService = WitnessNotificationService.shared
    private let runJournal = RunJournal.shared
    private var runAssetBaseline: [UUID: Set<UUID>] = [:]
    
    init() {
        seedDefaultExtensionsIfNeeded()
        seedCreativeEngineIfNeeded()
        refreshState()
        checkConnection()
        triggerDeviceDiscovery()
    }

    // MARK: - First-launch seeding

    /// Copies bundled DefaultExtensions into the user's Extensions directory on first launch.
    /// Only copies an extension if it does not already exist there (preserves user edits).
    private func seedDefaultExtensionsIfNeeded() {
        guard let defaultsURL = Bundle.main.url(forResource: "DefaultExtensions", withExtension: nil) else { return }
        let extDest = WitnessPaths.extensions
        do {
            try FileManager.default.createDirectory(at: extDest, withIntermediateDirectories: true)
            let items = try FileManager.default.contentsOfDirectory(at: defaultsURL, includingPropertiesForKeys: nil)
            for item in items {
                let dest = extDest.appendingPathComponent(item.lastPathComponent)
                if !FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.copyItem(at: item, to: dest)
                }
            }
        } catch {
            // Non-fatal: extensions directory seeding failure should not crash on first launch
            print("[AppViewModel] Extension seeding error: \(error)")
        }
    }

    /// Copies the bundled Creative Engine scripts into Application Support on first launch.
    /// Uses the bundle copy so the app is not tied to the developer's workspace.
    private func seedCreativeEngineIfNeeded() {
        let engineDest = WitnessPaths.applicationSupport.appendingPathComponent("CreativeEngine")
        let bridgeDest = engineDest.appendingPathComponent("witness_bridge.py")
        guard !FileManager.default.fileExists(atPath: bridgeDest.path) else { return }
        guard let bundledBridge = Bundle.main.url(forResource: "witness_bridge", withExtension: "py"),
              let bundledModule = Bundle.main.url(forResource: "witness_creative", withExtension: nil) else { return }
        do {
            try FileManager.default.createDirectory(at: engineDest, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: bundledBridge, to: bridgeDest)
            let moduleDest = engineDest.appendingPathComponent("witness_creative")
            if !FileManager.default.fileExists(atPath: moduleDest.path) {
                try FileManager.default.copyItem(at: bundledModule, to: moduleDest)
            }
        } catch {
            print("[AppViewModel] Creative Engine seeding error: \(error)")
        }
    }
    
    func refreshState() {
        self.localMLXModels = LocalMLXModelCatalog.discover()
        self.runRecords = runJournal.all()
        if conversationSearchQuery.isEmpty {
            self.sessions = orchestrator.getSessions()
        self.studios = studioRegistry.allStudios()
        self.assets = studioRegistry.allAssets()
        self.projects = studioRegistry.allProjects()
        self.tasks = studioRegistry.allTasks()
        } else {
            self.sessions = orchestrator.searchConversations(query: conversationSearchQuery)
        }
        self.activeSession = orchestrator.getActiveSession()
        self.permissionTier = permissionEngine.currentTier
        self.auditRecords = permissionEngine.auditLog
        self.memoryItems = memoryManager.allItems()
        self.identity = identityLoader.getIdentity()
        self.registeredTools = toolRegistry.allTools()
        self.discoveredCapabilities = discoveryService.allCapabilities()
        self.specialistAgentProfiles = decisionLayer.allProfiles()
        self.modelRegistryEntries = modelRegistry.allModels()
        
        let cfg = modelRouter.config
        self.selectedProvider = cfg.providerType
        self.host = cfg.host
        self.portString = "\(cfg.port)"
        self.modelName = cfg.modelName
        self.temperature = cfg.temperature
        
        // Constant Computing refresh
        self.operatingProfile = constantComputing.getProfile()
        self.contextItems = contextualKernel.allContextItems()
        self.telemetryRecords = telemetry.recentRecords(limit: 15)
        self.indicatorState = constantComputing.evaluateReadiness(
            modelConnected: isConnected,
            diagnosticsHealthy: true,
            activeTasksCount: self.tasks.filter { $0.status == .running }.count
        )
        refreshPredictions()
        refreshExternalProviders()
    }
    
    // MARK: - External Model Interface Methods
    
    func refreshExternalProviders() {
        self.externalProviders = externalModelBridge.allProviders()
        self.delegationAuditLogs = externalModelBridge.recentAuditLogs()
    }
    
    func addExternalProvider(name: String, type: ToolSourceType, endpoint: String, model: String, apiKey: String, permissionProfile: DelegationPermissionProfile) {
        var credKey = ""
        if !apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
            credKey = "ext_prov_\(UUID().uuidString.prefix(8))"
            _ = KeychainVaultService.shared.storeSecret(key: credKey, secret: apiKey)
        }
        let p = ExternalModelProvider(
            name: name,
            connectionType: type,
            endpointURL: endpoint,
            credentialKey: credKey,
            selectedModel: model,
            permissionProfile: permissionProfile,
            supportedCapabilities: ["chat", "inference"]
        )
        externalModelBridge.registerProvider(p)
        refreshExternalProviders()
    }
    
    func removeExternalProvider(id: String) {
        externalModelBridge.removeProvider(id: id)
        refreshExternalProviders()
    }
    
    // MARK: - Constant Computing Methods
    
    func setOperatingProfile(_ profile: OperatingProfile) {
        constantComputing.setProfile(profile)
        self.operatingProfile = profile
    }
    
    func setContextItem(key: String, value: String, projectId: UUID? = nil, provenance: ContextProvenance = .userInstruction) {
        contextualKernel.setContext(key: key, value: value, projectId: projectId, provenance: provenance)
        self.contextItems = contextualKernel.allContextItems()
    }
    
    func markContextStale(id: UUID) {
        contextualKernel.markStale(id: id)
        self.contextItems = contextualKernel.allContextItems()
    }
    
    func deleteContextItem(id: UUID) {
        contextualKernel.deleteContext(id: id)
        self.contextItems = contextualKernel.allContextItems()
    }
    
    func refreshPredictions() {
        let mem = ProcessInfo.processInfo.physicalMemory
        let freeMemMB = Double(mem) / (1024.0 * 1024.0) // Estimate physical RAM for heuristics
        self.activePredictions = predictiveEngine.evaluatePredictions(
            activeProjects: self.projects,
            studios: self.studios,
            hardwareFreeMemoryMB: freeMemMB > 16384 ? 4096 : 1024,
            diskFreeSpaceGB: 45.0,
            modelConnected: isConnected
        )
        self.indicatorState = constantComputing.evaluateReadiness(
            modelConnected: isConnected,
            diagnosticsHealthy: true,
            activeTasksCount: self.tasks.filter { $0.status == .running }.count
        )
    }
    
    func dismissPrediction(id: UUID) {
        predictiveEngine.dismissPrediction(id: id)
        self.activePredictions = predictiveEngine.allActivePredictions()
        self.indicatorState = constantComputing.evaluateReadiness(
            modelConnected: isConnected,
            diagnosticsHealthy: true,
            activeTasksCount: self.tasks.filter { $0.status == .running }.count
        )
    }
    
    func checkConnection() {
        connectionStatus = "Testing connection to \(host):\(portString)..."
        isConnected = false
        Task {
            let res = await modelRouter.checkHealth()
            await MainActor.run {
                switch res {
                case .success(let info):
                    self.connectionStatus = "🟢 \(info)"
                    self.isConnected = true
                case .failure(let err):
                    self.connectionStatus = "🔴 Disconnected: \(err.localizedDescription)"
                    self.isConnected = false
                }
            }
        }
    }
    
    func triggerDeviceDiscovery() {
        isDiscoveringDevices = true
        Task {
            _ = await discoveryService.performDiscovery()
            _ = await modelRegistry.refreshModelInventory()
            await MainActor.run {
                self.isDiscoveringDevices = false
                self.refreshState()
            }
        }
    }
    
    func toggleCapability(_ item: DiscoveredCapability) {
        discoveryService.toggleCapability(id: item.id, enabled: !item.isEnabled)
        refreshState()
    }
    
    func toggleInteractionMode() {
        activeInteractionMode = (activeInteractionMode == .text) ? .presence : .text
    }
    
    func saveModelConfig() {
        let portInt = Int(portString) ?? 11434
        var cfg = modelRouter.config
        cfg.providerType = selectedProvider
        cfg.host = host
        cfg.port = portInt
        cfg.modelName = modelName
        cfg.temperature = temperature
        modelRouter.config = cfg
        checkConnection()
    }
    
    func updatePermissionTier(_ newTier: PermissionTier) {
        permissionEngine.currentTier = newTier
        self.permissionTier = newTier
        self.auditRecords = permissionEngine.auditLog
    }
    
    // MARK: - Conversations (Shared Lifecycle)
    
    func createNewSession() {
        let newSession = orchestrator.createNewSession(title: "New Conversation")
        self.sessions = orchestrator.getSessions()
        self.activeSession = newSession
    }
    
    func selectSession(_ session: ConversationSession) {
        orchestrator.selectSession(id: session.id)
        self.activeSession = orchestrator.getActiveSession()
    }
    
    func deleteSession(_ session: ConversationSession) {
        orchestrator.deleteSession(id: session.id)
        refreshState()
    }
    
    func sendMessage(_ text: String, retryingCreationKey: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        // If already streaming, append to pendingMessageQueue so it never disappears
        if isStreaming {
            pendingMessageQueue.append(trimmed)
            return
        }
        if pendingToolAction != nil {
            pendingMessageQueue.append(trimmed)
            statusMessage = "Queued until the pending approval is resolved"
            return
        }
        
        let assessment = decisionLayer.assessTask(userQuery: trimmed)
        self.activeAgentAssessment = assessment
        let creationPlan = CreationPlanner.plan(for: trimmed, idempotencyKey: retryingCreationKey ?? UUID().uuidString)
        
        isStreaming = true
        generationStartTime = Date()
        let runID = runJournal.start(prompt: trimmed, creationKey: creationPlan?.idempotencyKey)
        currentRunID = runID
        isRunPaused = false
        let knownAssets = studioRegistry.allAssets()
        let reusableKeys = creationPlan.map { [$0.idempotencyKey, $0.idempotencyKey + "-source"] } ?? []
        runAssetBaseline[runID] = Set(knownAssets.filter { !reusableKeys.contains($0.metadata["CreationKey"] ?? "") }.map(\.id))
        runRecords = runJournal.all()
        currentStreamingText = ""
        statusMessage = "Witness (\(assessment.recommendedAgentRole.rawValue)) contemplating..."
        
        if activeInteractionMode == .presence {
            voiceManager.presenceState = .contemplating
        }
        
        orchestrator.processUserMessage(
            text: trimmed,
            useRuntimeKernel: self.useRuntimeKernel,
            onToken: { [weak self] token in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.currentStreamingText += token
                    if self.voiceEnabled || self.activeInteractionMode == .presence {
                        self.voiceManager.appendStreamingSpeech(token: token)
                    }
                }
            },
            onToolActionProposed: { [weak self] action in
                Task { @MainActor [weak self] in
                    self?.pendingToolAction = action
                    if let id = self?.currentRunID {
                        self?.runJournal.update(id, status: .waitingForApproval,
                                                phase: "Waiting for approval: \(action.toolName)")
                        self?.runRecords = self?.runJournal.all() ?? []
                    }
                }
            },
            onComplete: { [weak self] result in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.isStreaming = false
                    self.isRunPaused = false
                    self.currentStreamingText = ""
                    if self.voiceEnabled || self.activeInteractionMode == .presence {
                        self.voiceManager.finishStreamingSpeech()
                    }
                    if let start = self.generationStartTime {
                        self.lastResponseDuration = Date().timeIntervalSince(start)
                    }
                    switch result {
                    case .success(let reply):
                        let waiting = self.pendingToolAction != nil || reply.localizedCaseInsensitiveContains("waiting for approval")
                        self.statusMessage = waiting ? "Waiting for your approval" : ""
                        if let id = self.currentRunID {
                            let newAssets = self.studioRegistry.allAssets().filter { !self.runAssetBaseline[id, default: []].contains($0.id) }
                            let paths = newAssets.map(\.filePath)
                            if waiting {
                                self.runJournal.update(id, status: .waitingForApproval, phase: "Waiting for approval", artifactPaths: paths)
                            } else {
                                self.runJournal.update(id, status: .completed, phase: "Delivered", artifactPaths: paths, finish: true)
                                self.currentRunID = nil
                                self.runAssetBaseline.removeValue(forKey: id)
                            }
                            self.runRecords = self.runJournal.all()
                        }
                        self.notificationService.notifyResponseCompleted(
                            title: self.activeSession?.title ?? "Conversation",
                            preview: reply
                        )
                    case .failure(let err):
                        if err is CancellationError {
                            self.statusMessage = "Interrupted"
                        } else {
                            self.statusMessage = "Error: \(err.localizedDescription)"
                        }
                        if self.activeInteractionMode == .presence {
                            self.voiceManager.presenceState = .error
                        }
                        if let id = self.currentRunID {
                            let cancelled = err is CancellationError
                            self.runJournal.update(id, status: cancelled ? .cancelled : .failed,
                                                   phase: cancelled ? "Stopped by user" : "Run failed",
                                                   error: cancelled ? nil : err.localizedDescription, finish: true)
                            self.currentRunID = nil
                            self.runAssetBaseline.removeValue(forKey: id)
                            self.runRecords = self.runJournal.all()
                        }
                    }
                    self.refreshState()
                    
                    // Automatically process next message from queue if available
                    if !self.pendingMessageQueue.isEmpty {
                        let nextMsg = self.pendingMessageQueue.removeFirst()
                        self.sendMessage(nextMsg)
                    }
                }
                },
            onProgress: { [weak self] phase in
                Task { @MainActor [weak self] in
                    guard let self, let id = self.currentRunID else { return }
                    self.statusMessage = phase
                    self.runJournal.update(id, status: .running, phase: phase)
                    self.runRecords = self.runJournal.all()
                }
            }
        )
        refreshState()
    }
    
    func stopGeneration() {
        guard isStreaming else { return }
        orchestrator.cancelActiveStream()
        isStreaming = false
        if let start = generationStartTime {
            lastResponseDuration = Date().timeIntervalSince(start)
        }
        statusMessage = "Interrupted by user"
        isRunPaused = false
        if let id = currentRunID {
            runJournal.update(id, status: .cancelled, phase: "Stopped by user", finish: true)
            currentRunID = nil
            runAssetBaseline.removeValue(forKey: id)
            runRecords = runJournal.all()
        }
        refreshState()
    }

    func cancelCurrentRun() {
        if pendingToolAction != nil {
            rejectPendingAction()
        } else {
            stopGeneration()
        }
    }

    func toggleRunPause() {
        guard let id = currentRunID else { return }
        if isRunPaused {
            orchestrator.resumeActiveRun()
            isRunPaused = false
            statusMessage = "Resuming run…"
            runJournal.update(id, status: .running, phase: "Resumed")
        } else {
            orchestrator.pauseActiveRun()
            isRunPaused = true
            statusMessage = "Paused after current step"
            runJournal.update(id, status: .running, phase: "Paused after current step; resume to continue")
        }
        runRecords = runJournal.all()
    }

    func retryRun(_ run: WitnessRunRecord) {
        guard !run.prompt.isEmpty else { return }
        guard !isStreaming, pendingToolAction == nil else {
            statusMessage = "Finish or stop the current run before retrying this one"
            return
        }
        sendMessage(run.prompt, retryingCreationKey: run.creationKey)
    }

    func runSystemDiagnostics() {
        guard !isRunningDiagnostics else { return }
        isRunningDiagnostics = true
        Task {
            let entries = await SystemDiagnosticsService.shared.runFullDiagnostic()
            await MainActor.run {
                self.diagnosticEntries = entries
                self.isRunningDiagnostics = false
            }
        }
    }
    
    func regenerateLastResponse() {
        guard let session = activeSession, !isStreaming else { return }
        // Find last user prompt
        guard let lastUserMsg = session.messages.last(where: { $0.role == "user" }) else { return }
        sendMessage(lastUserMsg.content)
    }
    
    func copyMessageText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
    
    func exportCurrentConversationMarkdown() -> String? {
        guard let session = activeSession else { return nil }
        var md = "# \(session.title)\n"
        md += "*Created: \(session.createdAt.formatted())*\n\n"
        for msg in session.messages {
            let sender = msg.role == "user" ? "### You" : "### Witness"
            md += "\(sender) — \(msg.timestamp.formatted(date: .omitted, time: .shortened))\n\n"
            md += "\(msg.content)\n\n---\n\n"
        }
        return md
    }
    
    func saveConversationToFile() {
        guard let md = exportCurrentConversationMarkdown(), let session = activeSession else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Witness_\(session.title.replacingOccurrences(of: " ", with: "_")).md"
        panel.allowedContentTypes = [.plainText]
        if panel.runModal() == .OK, let url = panel.url {
            try? md.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Tool Approvals
    
    func approvePendingAction() {
        guard let action = pendingToolAction else { return }
        self.pendingToolAction = nil
        self.isStreaming = true
        self.currentStreamingText = ""
        self.generationStartTime = Date()
        self.statusMessage = "Running \(action.toolName) until it finishes…"
        Task {
            let result = await orchestrator.executePendingAction(action)
            await MainActor.run {
                if self.isStreaming {
                    self.isStreaming = false
                    self.statusMessage = result.success ? "Command completed" : "Command failed: \(result.error ?? "see output")"
                }
                self.refreshState()
            }
        }
    }
    
    func rejectPendingAction() {
        guard let action = pendingToolAction else { return }
        self.pendingToolAction = nil
        _ = permissionEngine.evaluate(actionTier: .prohibited, description: "User declined tool proposal: \(action.toolName)")
        if let id = currentRunID {
            runJournal.update(id, status: .cancelled, phase: "Approval declined; run cancelled", finish: true)
            currentRunID = nil
            runAssetBaseline.removeValue(forKey: id)
            runRecords = runJournal.all()
        }
        refreshState()
        if !pendingMessageQueue.isEmpty {
            let nextMessage = pendingMessageQueue.removeFirst()
            sendMessage(nextMessage)
        }
    }
    
    // MARK: - Memory Vault Actions
    
    func confirmMemory(_ item: MemoryItem) {
        memoryManager.confirmMemory(id: item.id)
        refreshState()
    }
    
    func deleteMemory(_ item: MemoryItem) {
        memoryManager.delete(id: item.id)
        refreshState()
    }
    
    func exportMemories() -> String {
        return memoryManager.exportJSON()
    }
    
    func importMemories(_ json: String) -> (Int, String?) {
        let result = memoryManager.importJSON(json)
        refreshState()
        return result
    }
}
