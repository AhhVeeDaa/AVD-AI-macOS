// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class APIProviderRegistry: @unchecked Sendable {
    public static let shared = APIProviderRegistry()
    
    private let queue = DispatchQueue(label: "com.awitness.apiproviderregistry", attributes: .concurrent)
    private var endpoints: [String: APIEndpointConfig] = [:]
    private let storageURL: URL
    
    private init() {
        self.storageURL = WitnessPaths.configuration.appendingPathComponent("api_endpoints.json")
        loadEndpoints()
        registerDefaultEndpoints()
    }
    
    public func registerEndpoint(_ config: APIEndpointConfig) {
        queue.sync(flags: .barrier) {
            self.endpoints[config.id] = config
            self.saveEndpoints()
        }
    }
    
    public func getEndpoint(id: String) -> APIEndpointConfig? {
        queue.sync { self.endpoints[id] }
    }
    
    public func allEndpoints() -> [APIEndpointConfig] {
        queue.sync { Array(self.endpoints.values).sorted(by: { $0.name < $1.name }) }
    }
    
    public func executeRequest(
        endpointId: String,
        path: String,
        method: String = "GET",
        body: Data? = nil,
        headers: [String: String] = [:]
    ) async throws -> ToolExecutionResult {
        guard let endpoint = getEndpoint(id: endpointId), endpoint.isEnabled else {
            return ToolExecutionResult(success: false, output: "", error: "Endpoint '\(endpointId)' is disabled or not found.")
        }
        
        var requestURL = endpoint.baseURL
        if !path.isEmpty {
            requestURL = requestURL.appendingPathComponent(path)
        }
        
        var req = URLRequest(url: requestURL)
        req.httpMethod = method
        req.timeoutInterval = endpoint.timeoutSeconds
        req.httpBody = body
        
        // Apply custom and caller headers
        for (k, v) in endpoint.customHeaders { req.setValue(v, forHTTPHeaderField: k) }
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            return ToolExecutionResult(success: false, output: "", error: "Non-HTTP response received.")
        }
        
        let outputStr = String(data: data, encoding: .utf8) ?? ""
        let success = (200...299).contains(http.statusCode)
        return ToolExecutionResult(
            success: success,
            output: outputStr,
            error: success ? nil : "HTTP \(http.statusCode)"
        )
    }
    
    private func registerDefaultEndpoints() {
        if endpoints["local_llm"] == nil {
            registerEndpoint(APIEndpointConfig(
                id: "local_llm",
                name: "Local LLM Gateway",
                baseURL: URL(string: "http://127.0.0.1:11434")!
            ))
        }
        if endpoints["huggingface"] == nil {
            registerEndpoint(APIEndpointConfig(
                id: "huggingface",
                name: "Hugging Face Hub API",
                baseURL: URL(string: "https://huggingface.co/api")!
            ))
        }
    }
    
    private func saveEndpoints() {
        let items = Array(self.endpoints.values)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
    
    private func loadEndpoints() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let items = try? JSONDecoder().decode([APIEndpointConfig].self, from: data) else {
            return
        }
        for item in items { self.endpoints[item.id] = item }
    }
}
