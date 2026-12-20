// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public enum DiagnosticHealth: String, Codable, Sendable {
    case healthy     = "HEALTHY"
    case degraded    = "DEGRADED"
    case offline     = "OFFLINE"
    case needsSetup  = "NEEDS_SETUP"
    case unknown     = "UNKNOWN"
}

public struct DiagnosticEntry: Codable, Sendable {
    public let component: String
    public let health: DiagnosticHealth
    public let observation: String
    public let timestamp: Date
    public let error: String?
    public let recommendation: String?

    public init(
        component: String,
        health: DiagnosticHealth,
        observation: String,
        timestamp: Date = Date(),
        error: String? = nil,
        recommendation: String? = nil
    ) {
        self.component = component
        self.health = health
        self.observation = observation
        self.timestamp = timestamp
        self.error = error
        self.recommendation = recommendation
    }
}

public final class SystemDiagnosticsService: @unchecked Sendable {
    public static let shared = SystemDiagnosticsService()

    private let queue = DispatchQueue(label: "com.awitness.diagnostics")

    public init() {}

    // MARK: - Full Diagnostic Run

    public func runFullDiagnostic() async -> [DiagnosticEntry] {
        var entries: [DiagnosticEntry] = []

        // 1. Model / inference engine
        entries.append(await checkModelRouter())

        // 2. Memory subsystem
        entries.append(checkMemorySubsystem())

        // 3. Conversation persistence
        entries.append(checkConversationPersistence())

        // 4. Permission engine
        entries.append(checkPermissionEngine())

        // 5. Tool registry
        entries.append(checkToolRegistry())

        // 6. Network reachability (lightweight port probe)
        entries.append(await checkNetworkReachability())

        // 7. Local storage paths
        entries.append(checkLocalStorage())

        // 8. Local image generation backend
        let drawThingsReady = await DrawThingsImageGenerator.apiIsReady()
        entries.append(DiagnosticEntry(
            component: "Draw Things Image Backend",
            health: drawThingsReady ? .healthy : .needsSetup,
            observation: drawThingsReady ? "Local Draw Things HTTP API is responding on port 7860." : "Draw Things is not responding on localhost port 7860.",
            recommendation: drawThingsReady ? nil : "Open Draw Things and enable its local HTTP API server to use prompt-to-image generation."
        ))

        return entries
    }

    // MARK: - Individual Checks

    private func checkModelRouter() async -> DiagnosticEntry {
        let cfg = ModelRouter.shared.config
        if cfg.providerType == .mlx {
            let selectedModel = LocalMLXModelCatalog.discover().first { $0.path == cfg.modelName }
            return DiagnosticEntry(
                component: "Model Router",
                health: selectedModel != nil ? .healthy : .needsSetup,
                observation: selectedModel.map { "On-device MLX checkpoint selected: \($0.displayName), \($0.sizeDescription), \($0.quantization). No model server required." }
                    ?? "On-device MLX provider selected with model ID \(cfg.modelName). A remote ID may require a first-use download.",
                recommendation: selectedModel != nil ? nil : "Choose a checkpoint under Downloaded MLX models to stay fully offline."
            )
        }
        let result = await ModelRouter.shared.checkHealth()
        switch result {
        case .success(let msg):
            return DiagnosticEntry(
                component: "Model Router",
                health: .healthy,
                observation: "Provider \(cfg.providerType.rawValue) at \(cfg.baseURL.absoluteString) — \(cfg.modelName). \(msg)"
            )
        case .failure(let err):
            return DiagnosticEntry(
                component: "Model Router",
                health: .offline,
                observation: "Cannot reach \(cfg.providerType.rawValue) at \(cfg.baseURL.absoluteString)",
                error: err.localizedDescription,
                recommendation: "Start the local inference server (e.g. `ollama serve`) and ensure port \(cfg.port) is accessible."
            )
        }
    }

    private func checkMemorySubsystem() -> DiagnosticEntry {
        let items = MemoryManager.shared.allItems()
        let health: DiagnosticHealth = items.isEmpty ? .needsSetup : .healthy
        return DiagnosticEntry(
            component: "Memory Subsystem",
            health: health,
            observation: "\(items.count) memory item(s) across all tiers",
            recommendation: items.isEmpty ? "No memories recorded yet — the agent will populate memory as conversations progress." : nil
        )
    }

    private func checkConversationPersistence() -> DiagnosticEntry {
        let sessions = CoreOrchestrator.shared.getSessions()
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dbPath = appSupport
            .appendingPathComponent("Witness")
            .appendingPathComponent("conversations.json").path
        let exists = FileManager.default.fileExists(atPath: dbPath)
        let health: DiagnosticHealth = exists ? .healthy : .degraded
        return DiagnosticEntry(
            component: "Conversation Store",
            health: health,
            observation: "\(sessions.count) session(s); persistence file \(exists ? "present" : "missing") at \(dbPath)",
            error: exists ? nil : "conversations.json not found — data may not persist across restarts",
            recommendation: exists ? nil : "Ensure the Application Support/Witness directory is writable."
        )
    }

    private func checkPermissionEngine() -> DiagnosticEntry {
        let tier = PermissionEngine.shared.currentTier
        let health: DiagnosticHealth
        let observation: String
        switch tier {
        case .prohibited:
            health = .offline
            observation = "Permission engine is in PROHIBITED lockdown — all actions blocked."
        case .restricted:
            health = .degraded
            observation = "Permission engine is in RESTRICTED mode — explicit approval required for all actions."
        case .observe, .assist, .execute:
            health = .healthy
            observation = "Active permission tier: \(tier.rawValue) — \(tier.description)"
        }
        return DiagnosticEntry(
            component: "Permission Engine",
            health: health,
            observation: observation,
            recommendation: health == .offline ? "Raise permission tier from Settings to allow agent actions." : nil
        )
    }

    private func checkToolRegistry() -> DiagnosticEntry {
        let tools = ToolRegistry.shared.allTools()
        let health: DiagnosticHealth = tools.isEmpty ? .degraded : .healthy
        return DiagnosticEntry(
            component: "Tool Registry",
            health: health,
            observation: "\(tools.count) tool(s) registered: \(tools.map { $0.id }.joined(separator: ", "))",
            recommendation: tools.isEmpty ? "No tools registered — check ToolRegistry.registerBuiltInTools()." : nil
        )
    }

    private func checkNetworkReachability() async -> DiagnosticEntry {
        var request = URLRequest(url: URL(string: "https://www.google.com")!)
        request.timeoutInterval = 5
        request.httpMethod = "HEAD"
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return DiagnosticEntry(component: "Network Reachability", health: .healthy,
                                   observation: "HTTPS reachable (HTTP \(http.statusCode)); network dependent tools can make requests.")
        } catch {
            return DiagnosticEntry(component: "Network Reachability", health: .degraded,
                                   observation: "Internet probe did not succeed.", error: error.localizedDescription,
                                   recommendation: "Check network access if you use tools that fetch web content.")
        }
    }

    private func checkLocalStorage() -> DiagnosticEntry {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let witnessDir = appSupport.appendingPathComponent("Witness", isDirectory: true)
        let exists = FileManager.default.fileExists(atPath: witnessDir.path)
        guard exists, let contents = try? FileManager.default.contentsOfDirectory(atPath: witnessDir.path) else {
            return DiagnosticEntry(
                component: "Local Storage",
                health: .needsSetup,
                observation: "Witness data directory not found at \(witnessDir.path)",
                recommendation: "Ensure the app has write access to ~/Library/Application Support/Witness"
            )
        }
        var totalBytes: Int64 = 0
        for f in contents {
            let fp = witnessDir.appendingPathComponent(f).path
            if let attrs = try? FileManager.default.attributesOfItem(atPath: fp),
               let sz = attrs[.size] as? Int64 {
                totalBytes += sz
            }
        }
        return DiagnosticEntry(
            component: "Local Storage",
            health: .healthy,
            observation: "\(contents.count) file(s) in \(witnessDir.path) — total \(totalBytes) bytes"
        )
    }

    // MARK: - Report Formatter

    public func formatReport(_ entries: [DiagnosticEntry]) -> String {
        let formatter = ISO8601DateFormatter()
        var lines = ["=== Witness System Diagnostic Report ===",
                     "Generated: \(formatter.string(from: Date()))",
                     ""]
        for entry in entries {
            let icon: String
            switch entry.health {
            case .healthy:    icon = "✅"
            case .degraded:   icon = "⚠️"
            case .offline:    icon = "🔴"
            case .needsSetup: icon = "🔧"
            case .unknown:    icon = "❓"
            }
            lines.append("\(icon) [\(entry.health.rawValue)] \(entry.component)")
            lines.append("   \(entry.observation)")
            if let err = entry.error { lines.append("   Error: \(err)") }
            if let rec = entry.recommendation { lines.append("   → \(rec)") }
            lines.append("")
        }
        let healthy = entries.filter { $0.health == .healthy }.count
        lines.append("Summary: \(healthy)/\(entries.count) components healthy")
        return lines.joined(separator: "\n")
    }
}
