// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public enum DelegationPermissionProfile: String, Codable, CaseIterable, Sendable {
    case manual = "MANUAL"                   // Ask before every external delegation
    case approvedOnly = "APPROVED_PROVIDERS" // Allow delegation to individually approved providers
    case restrictedAuto = "RESTRICTED_AUTO"  // Low-risk tasks delegate automatically; approval for sensitive
}

public struct ExternalModelProvider: Identifiable, Codable, Sendable {
    public let id: String
    public var name: String
    public var connectionType: ToolSourceType // .api, .mcp, .cli
    public var endpointURL: String
    public var credentialKey: String // Key in KeychainVaultService
    public var selectedModel: String
    public var isEnabled: Bool
    public var permissionProfile: DelegationPermissionProfile
    public var supportedCapabilities: [String]
    public var lastConnected: Date?
    public var healthStatus: String
    
    public init(
        id: String = UUID().uuidString,
        name: String,
        connectionType: ToolSourceType,
        endpointURL: String,
        credentialKey: String = "",
        selectedModel: String = "",
        isEnabled: Bool = true,
        permissionProfile: DelegationPermissionProfile = .manual,
        supportedCapabilities: [String] = [],
        lastConnected: Date? = nil,
        healthStatus: String = "Configured"
    ) {
        self.id = id
        self.name = name
        self.connectionType = connectionType
        self.endpointURL = endpointURL
        self.credentialKey = credentialKey
        self.selectedModel = selectedModel
        self.isEnabled = isEnabled
        self.permissionProfile = permissionProfile
        self.supportedCapabilities = supportedCapabilities
        self.lastConnected = lastConnected
        self.healthStatus = healthStatus
    }
}

public struct DelegationAuditRecord: Identifiable, Codable, Sendable {
    public let id: UUID
    public let providerId: String
    public let providerName: String
    public let timestamp: Date
    public let taskSummary: String
    public let payloadSummary: String
    public let resultSummary: String
    public let success: Bool
    public let durationSeconds: Double
    
    public init(
        id: UUID = UUID(),
        providerId: String,
        providerName: String,
        timestamp: Date = Date(),
        taskSummary: String,
        payloadSummary: String,
        resultSummary: String,
        success: Bool,
        durationSeconds: Double
    ) {
        self.id = id
        self.providerId = providerId
        self.providerName = providerName
        self.timestamp = timestamp
        self.taskSummary = taskSummary
        self.payloadSummary = payloadSummary
        self.resultSummary = resultSummary
        self.success = success
        self.durationSeconds = durationSeconds
    }
}

public final class ExternalModelBridge: @unchecked Sendable {
    public static let shared = ExternalModelBridge()
    
    private let queue = DispatchQueue(label: "com.awitness.externalmodelbridge", attributes: .concurrent)
    private var providers: [String: ExternalModelProvider] = [:]
    private var auditLogs: [DelegationAuditRecord] = []
    private let storageURL: URL
    private let auditURL: URL
    
    private init() {
        self.storageURL = WitnessPaths.configuration.appendingPathComponent("external_providers.json")
        self.auditURL = WitnessPaths.logs.appendingPathComponent("delegation_audit.json")
        loadFromDisk()
        registerDefaultProvidersIfNeeded()
    }
    
    // MARK: - Provider Registration & Discovery
    
    public func registerProvider(_ provider: ExternalModelProvider) {
        queue.sync(flags: .barrier) {
            self.providers[provider.id] = provider
            self.saveToDisk()
        }
    }
    
    public func removeProvider(id: String) {
        queue.sync(flags: .barrier) {
            if let p = self.providers.removeValue(forKey: id) {
                if !p.credentialKey.isEmpty {
                    _ = KeychainVaultService.shared.deleteSecret(key: p.credentialKey)
                }
            }
            self.saveToDisk()
        }
    }
    
    public func allProviders() -> [ExternalModelProvider] {
        queue.sync {
            Array(self.providers.values).sorted(by: { $0.name < $1.name })
        }
    }
    
    public func provider(byId id: String) -> ExternalModelProvider? {
        queue.sync { self.providers[id] }
    }
    
    // MARK: - Secure Delegation Execution
    
    public func delegateTask(
        providerId: String,
        prompt: String,
        minimalContext: String = ""
    ) async throws -> String {
        guard let p = provider(byId: providerId), p.isEnabled else {
            throw NSError(domain: "Witness.ExternalModelBridge", code: 404, userInfo: [NSLocalizedDescriptionKey: "Provider unavailable or disabled."])
        }
        
        let start = Date()
        var payloadDesc = "Prompt: \(prompt.prefix(120))"
        if !minimalContext.isEmpty {
            payloadDesc += " | Context: \(minimalContext.prefix(80))"
        }
        
        var apiKey: String = ""
        if !p.credentialKey.isEmpty {
            apiKey = KeychainVaultService.shared.getSecret(key: p.credentialKey) ?? ""
        }
        
        // Execute through APIProviderRegistry or direct URLSession
        guard let url = URL(string: p.endpointURL) else {
            throw NSError(domain: "Witness.ExternalModelBridge", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid endpoint URL."])
        }
        
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        
        let bodyPayload: [String: Any] = [
            "model": p.selectedModel.isEmpty ? "default" : p.selectedModel,
            "messages": [
                ["role": "system", "content": "You are a specialized external computation model assisting Witness macOS runtime. Focus strictly on executing the delegated task without assuming system identity."],
                ["role": "user", "content": minimalContext.isEmpty ? prompt : "[Context: \(minimalContext)]\n\n\(prompt)"]
            ]
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: bodyPayload)
        
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let duration = Date().timeIntervalSince(start)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let errText = "HTTP Error: \((resp as? HTTPURLResponse)?.statusCode ?? 500)"
                recordAudit(record: DelegationAuditRecord(
                    providerId: p.id,
                    providerName: p.name,
                    taskSummary: prompt.prefix(80).description,
                    payloadSummary: payloadDesc,
                    resultSummary: errText,
                    success: false,
                    durationSeconds: duration
                ))
                throw NSError(domain: "Witness.ExternalModelBridge", code: 500, userInfo: [NSLocalizedDescriptionKey: errText])
            }
            
            // Parse response
            var extractedContent = ""
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let first = choices.first,
               let msg = first["message"] as? [String: Any],
               let content = msg["content"] as? String {
                extractedContent = content
            } else {
                extractedContent = String(data: data, encoding: .utf8) ?? ""
            }
            
            recordAudit(record: DelegationAuditRecord(
                providerId: p.id,
                providerName: p.name,
                taskSummary: prompt.prefix(80).description,
                payloadSummary: payloadDesc,
                resultSummary: extractedContent.prefix(120).description,
                success: true,
                durationSeconds: duration
            ))
            
            return extractedContent
        } catch {
            let duration = Date().timeIntervalSince(start)
            recordAudit(record: DelegationAuditRecord(
                providerId: p.id,
                providerName: p.name,
                taskSummary: prompt.prefix(80).description,
                payloadSummary: payloadDesc,
                resultSummary: error.localizedDescription,
                success: false,
                durationSeconds: duration
            ))
            throw error
        }
    }
    
    // MARK: - Audit Trail
    
    private func recordAudit(record: DelegationAuditRecord) {
        queue.sync(flags: .barrier) {
            self.auditLogs.insert(record, at: 0)
            if self.auditLogs.count > 100 {
                self.auditLogs = Array(self.auditLogs.prefix(100))
            }
            if let data = try? JSONEncoder().encode(self.auditLogs) {
                try? data.write(to: self.auditURL, options: .atomic)
            }
        }
    }
    
    public func recentAuditLogs() -> [DelegationAuditRecord] {
        queue.sync { self.auditLogs }
    }
    
    // MARK: - Persistence
    
    private func registerDefaultProvidersIfNeeded() {
        if providers["lmstudio_local"] == nil {
            registerProvider(ExternalModelProvider(
                id: "lmstudio_local",
                name: "LM Studio Local Gateway",
                connectionType: .api,
                endpointURL: "http://127.0.0.1:1234/v1/chat/completions",
                selectedModel: "local-model",
                isEnabled: true,
                permissionProfile: .approvedOnly,
                supportedCapabilities: ["chat", "coding", "fast-inference"],
                healthStatus: "Ready (Local Port 1234)"
            ))
        }
    }
    
    private func saveToDisk() {
        let items = Array(self.providers.values)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
    
    private func loadFromDisk() {
        if let data = try? Data(contentsOf: storageURL),
           let items = try? JSONDecoder().decode([ExternalModelProvider].self, from: data) {
            for item in items { self.providers[item.id] = item }
        }
        if let auditData = try? Data(contentsOf: auditURL),
           let logs = try? JSONDecoder().decode([DelegationAuditRecord].self, from: auditData) {
            self.auditLogs = logs
        }
    }
}
