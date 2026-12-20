import Foundation
import MLXLLM
import MLXLMCommon
import MLXHuggingFace
import HuggingFace
import Tokenizers

public enum ModelProviderType: String, Codable, CaseIterable, Sendable {
    case ollama = "OLLAMA"
    case lmstudio = "LM_STUDIO"
    case custom = "CUSTOM_OPENAI_COMPATIBLE"
    case mlx = "APPLE_SILICON_LOCAL"
}

public struct ModelEndpointConfig: Codable, Sendable {
    public var providerType: ModelProviderType
    public var host: String
    public var port: Int
    public var modelName: String
    public var temperature: Double
    public var timeoutSeconds: TimeInterval
    
    public init(
        providerType: ModelProviderType = .ollama,
        host: String = "127.0.0.1",
        port: Int = 11434,
        modelName: String = "qwen3.5:4b",
        temperature: Double = 0.7,
        timeoutSeconds: TimeInterval = 120.0
    ) {
        self.providerType = providerType
        self.host = host
        self.port = port
        self.modelName = modelName
        self.temperature = temperature
        self.timeoutSeconds = timeoutSeconds
    }
    
    public var baseURL: URL {
        URL(string: "http://\(host):\(port)")!
    }
}

public struct ChatMessagePayload: Codable, Sendable {
    public let role: String
    public let content: String
    
    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public struct LocalMLXModel: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let path: String
    public let architecture: String
    public let contextLength: Int?
    public let weightSizeBytes: Int64
    public let quantization: String

    public init(id: String, displayName: String, path: String, architecture: String = "MLX checkpoint",
                contextLength: Int? = nil, weightSizeBytes: Int64 = 0, quantization: String = "Unknown") {
        self.id = id
        self.displayName = displayName
        self.path = path
        self.architecture = architecture
        self.contextLength = contextLength
        self.weightSizeBytes = weightSizeBytes
        self.quantization = quantization
    }

    public var sizeDescription: String {
        guard weightSizeBytes > 0 else { return "Size unavailable" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: weightSizeBytes)
    }
}

public enum LocalMLXModelCatalog {
    /// Finds complete MLX checkpoints already present in LM Studio or the
    /// Hugging Face Hub cache. GGUF/Ollama files are deliberately excluded.
    public static func discover() -> [LocalMLXModel] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default
        var found: [String: LocalMLXModel] = [:]

        let lmStudioRoot = home.appendingPathComponent(".lmstudio/models", isDirectory: true)
        if let organizations = try? fm.contentsOfDirectory(
            at: lmStudioRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) {
            for organization in organizations {
                guard (try? organization.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                      let repositories = try? fm.contentsOfDirectory(
                        at: organization, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
                      ) else { continue }
                for directory in repositories where isMLXCheckpoint(directory) {
                    let path = directory.standardizedFileURL.path
                    let details = metadata(for: directory)
                    found[path] = LocalMLXModel(
                        id: path,
                        displayName: "\(organization.lastPathComponent)/\(directory.lastPathComponent)",
                        path: path,
                        architecture: details.architecture,
                        contextLength: details.contextLength,
                        weightSizeBytes: details.weightSizeBytes,
                        quantization: details.quantization
                    )
                }
            }
        }

        let hubRoot = home.appendingPathComponent(".cache/huggingface/hub", isDirectory: true)
        if let repositories = try? fm.contentsOfDirectory(
            at: hubRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) {
            for repository in repositories where repository.lastPathComponent.hasPrefix("models--") {
                let snapshots = repository.appendingPathComponent("snapshots", isDirectory: true)
                guard let revisions = try? fm.contentsOfDirectory(
                    at: snapshots, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
                ) else { continue }
                for directory in revisions where isMLXCheckpoint(directory) {
                    let path = directory.standardizedFileURL.path
                    let name = repository.lastPathComponent
                        .replacingOccurrences(of: "models--", with: "")
                        .replacingOccurrences(of: "--", with: "/")
                    let details = metadata(for: directory)
                    found[path] = LocalMLXModel(id: path, displayName: name, path: path,
                                                architecture: details.architecture, contextLength: details.contextLength,
                                                weightSizeBytes: details.weightSizeBytes, quantization: details.quantization)
                }
            }
        }

        return found.values.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private static func isMLXCheckpoint(_ directory: URL) -> Bool {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue,
              fm.fileExists(atPath: directory.appendingPathComponent("config.json").path),
              let files = try? fm.contentsOfDirectory(atPath: directory.path) else { return false }
        return files.contains { $0.hasSuffix(".safetensors") }
    }

    private static func metadata(for directory: URL) -> (architecture: String, contextLength: Int?, weightSizeBytes: Int64, quantization: String) {
        let configURL = directory.appendingPathComponent("config.json")
        let config = (try? Data(contentsOf: configURL))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let architecture = (config["architectures"] as? [String])?.first
            ?? config["model_type"] as? String ?? "MLX checkpoint"
        let contextLength = config["max_position_embeddings"] as? Int
            ?? config["max_sequence_length"] as? Int ?? config["context_length"] as? Int
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles])) ?? []
        let bytes = files.filter { $0.pathExtension == "safetensors" }.reduce(Int64(0)) { total, url in
            total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        let name = directory.lastPathComponent.lowercased()
        let quantization = ["8bit", "6bit", "5bit", "4bit", "3bit", "2bit"].first { name.contains($0) } ?? "Weights"
        return (architecture, contextLength, bytes, quantization)
    }

}

public protocol ModelProviderProtocol: Sendable {
    func checkHealth(config: ModelEndpointConfig) async -> Result<String, Error>
    func sendChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) async throws -> String
    func streamChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) -> AsyncThrowingStream<String, Error>
}

public final class OllamaProvider: ModelProviderProtocol {
    public init() {}
    
    public func checkHealth(config: ModelEndpointConfig) async -> Result<String, Error> {
        let url = config.baseURL.appendingPathComponent("api/tags")
        var request = URLRequest(url: url)
        request.timeoutInterval = 5.0
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return .failure(NSError(domain: "OllamaProvider", code: 1, userInfo: [NSLocalizedDescriptionKey: "HTTP non-200"]))
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let models = json["models"] as? [[String: Any]] {
                let names = models.compactMap { $0["name"] as? String }.joined(separator: ", ")
                return .success("Connected. Available models: \(names)")
            }
            return .success("Connected to Ollama.")
        } catch {
            return .failure(error)
        }
    }
    
    public func sendChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) async throws -> String {
        let stream = streamChat(messages: messages, config: config)
        var fullText = ""
        for try await token in stream {
            fullText += token
        }
        return fullText
    }
    
    public func streamChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) -> AsyncThrowingStream<String, Error> {
        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let url = config.baseURL.appendingPathComponent("api/chat")
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.timeoutInterval = config.timeoutSeconds
                    
                    let body: [String: Any] = [
                        "model": config.modelName,
                        "messages": messages.map { ["role": $0.role, "content": $0.content] },
                        "stream": true,
                        "options": [
                            "temperature": config.temperature
                        ]
                    ]
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)
                    
                    let (asyncBytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        throw NSError(domain: "OllamaProvider", code: 2, userInfo: [NSLocalizedDescriptionKey: "Ollama returned error or non-200"])
                    }
                    
                    for try await line in asyncBytes.lines {
                        guard !line.isEmpty else { continue }
                        guard let data = line.data(using: .utf8),
                              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                            continue
                        }
                        
                        if let messageObj = json["message"] as? [String: Any] {
                            // Extract content tokens
                            if let content = messageObj["content"] as? String, !content.isEmpty {
                                continuation.yield(content)
                            }
                        }
                        
                        if let done = json["done"] as? Bool, done {
                            break
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}

public final class LMStudioProvider: ModelProviderProtocol {
    public init() {}
    
    public func checkHealth(config: ModelEndpointConfig) async -> Result<String, Error> {
        let url = config.baseURL.appendingPathComponent("api/v1/models")
        var request = URLRequest(url: url)
        request.timeoutInterval = 5.0
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return .failure(NSError(domain: "LMStudioProvider", code: 1, userInfo: [NSLocalizedDescriptionKey: "HTTP non-200"]))
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let models = json["models"] as? [[String: Any]] {
                let names = models.compactMap { $0["display_name"] as? String ?? $0["key"] as? String }.joined(separator: ", ")
                return .success("Connected. Available models: \(names)")
            }
            return .success("Connected to LM Studio.")
        } catch {
            return .failure(error)
        }
    }
    
    public func sendChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) async throws -> String {
        let url = config.baseURL.appendingPathComponent("v1/chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = config.timeoutSeconds
        
        let body: [String: Any] = [
            "model": config.modelName,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": config.temperature,
            "stream": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "LMStudioProvider", code: 2, userInfo: [NSLocalizedDescriptionKey: "LM Studio returned error HTTP status"])
        }
        
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let firstChoice = choices.first,
           let message = firstChoice["message"] as? [String: Any],
           let content = message["content"] as? String {
            return content
        }
        
        throw NSError(domain: "LMStudioProvider", code: 3, userInfo: [NSLocalizedDescriptionKey: "Malformed response format"])
    }
    
    public func streamChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) -> AsyncThrowingStream<String, Error> {
        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let url = config.baseURL.appendingPathComponent("v1/chat/completions")
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.timeoutInterval = config.timeoutSeconds
                    
                    let body: [String: Any] = [
                        "model": config.modelName,
                        "messages": messages.map { ["role": $0.role, "content": $0.content] },
                        "temperature": config.temperature,
                        "stream": true
                    ]
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)
                    
                    let (asyncBytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        throw NSError(domain: "LMStudioProvider", code: 2, userInfo: [NSLocalizedDescriptionKey: "LM Studio stream failed with non-200"])
                    }
                    
                    for try await line in asyncBytes.lines {
                        let trimmed = line.trimmingCharacters(in: .whitespaces)
                        guard trimmed.hasPrefix("data: ") else { continue }
                        let payload = String(trimmed.dropFirst(6))
                        if payload == "[DONE]" { break }
                        
                        guard let data = payload.data(using: .utf8),
                              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                              let choices = json["choices"] as? [[String: Any]],
                              let delta = choices.first?["delta"] as? [String: Any],
                              let deltaText = delta["content"] as? String else {
                            continue
                        }
                        continuation.yield(deltaText)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}

/// Runs quantized MLX models in-process on Apple Silicon. Models are downloaded
/// from Hugging Face on first use and then served from the local model cache.
public final class MLXLocalProvider: ModelProviderProtocol {
    private let runtime = MLXModelRuntime()

    public init() {}

    public func checkHealth(config: ModelEndpointConfig) async -> Result<String, Error> {
        #if arch(arm64)
        return .success("Ready for in-app loading. The selected model downloads on first use.")
        #else
        return .failure(NSError(domain: "MLXLocalProvider", code: 1, userInfo: [NSLocalizedDescriptionKey: "Native MLX inference requires an Apple Silicon Mac."]))
        #endif
    }

    public func sendChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) async throws -> String {
        var text = ""
        for try await chunk in streamChat(messages: messages, config: config) {
            text += chunk
        }
        return text
    }

    public func streamChat(messages: [ChatMessagePayload], config: ModelEndpointConfig) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    #if arch(arm64)
                    let container = try await runtime.container(modelID: config.modelName)
                    let chat = messages.map { message in
                        Chat.Message(
                            role: Chat.Message.Role(rawValue: message.role) ?? .user,
                            content: message.content,
                            images: [],
                            videos: []
                        )
                    }
                    let input = try await container.prepare(input: UserInput(chat: chat))
                    let parameters = GenerateParameters(
                        maxTokens: 8192,
                        temperature: Float(min(max(config.temperature, 0), 2))
                    )
                    let generation = try await container.generate(input: input, parameters: parameters)
                    for await event in generation {
                        if Task.isCancelled { break }
                        switch event {
                        case .chunk(let text):
                            if !text.isEmpty { continuation.yield(text) }
                        case .toolCall(let toolCall):
                            let payload: [String: Any] = [
                                "tool": toolCall.function.name,
                                "parameters": toolCall.function.arguments.mapValues(\.anyValue)
                            ]
                            let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
                            guard let json = String(data: data, encoding: .utf8) else { continue }
                            continuation.yield("```tool_call\n\(json)\n```\n")
                        case .info:
                            break
                        case .reasoning, .rejectedToolCall, .steering:
                            break
                        }
                    }
                    continuation.finish()
                    #else
                    throw NSError(domain: "MLXLocalProvider", code: 1, userInfo: [NSLocalizedDescriptionKey: "Native MLX inference requires an Apple Silicon Mac."])
                    #endif
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private actor MLXModelRuntime {
    private var loadedModelID: String?
    private var loadedContainer: ModelContainer?

    func container(modelID: String) async throws -> ModelContainer {
        guard !modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: "MLXLocalProvider", code: 2, userInfo: [NSLocalizedDescriptionKey: "Enter a Hugging Face MLX model ID, for example mlx-community/Qwen3-4B-4bit."])
        }
        if loadedModelID == modelID, let loadedContainer {
            return loadedContainer
        }
        loadedContainer = nil
        loadedModelID = nil
        let configuration: ModelConfiguration
        if modelID.hasPrefix("/") {
            configuration = ModelConfiguration(directory: URL(fileURLWithPath: modelID, isDirectory: true))
        } else {
            configuration = ModelConfiguration(id: modelID)
        }
        let container = try await #huggingFaceLoadModelContainer(configuration: configuration)
        loadedModelID = modelID
        loadedContainer = container
        return container
    }
}

public final class ModelRouter: @unchecked Sendable {
    public static let shared = ModelRouter()
    
    private let queue = DispatchQueue(label: "com.awitness.modelrouter")
    private var _config: ModelEndpointConfig
    private let configFileURL: URL
    
    private let ollama = OllamaProvider()
    private let lmStudio = LMStudioProvider()
    private let mlxLocal = MLXLocalProvider()
    
    public var config: ModelEndpointConfig {
        get { queue.sync { _config } }
        set {
            queue.sync {
                _config = newValue
                saveConfig()
            }
        }
    }
    
    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let witnessDir = appSupport.appendingPathComponent("Witness", isDirectory: true)
        try? FileManager.default.createDirectory(at: witnessDir, withIntermediateDirectories: true)
        self.configFileURL = witnessDir.appendingPathComponent("model_config.json")
        
        self._config = ModelEndpointConfig(
            providerType: .ollama,
            host: "127.0.0.1",
            port: 11434,
            modelName: "qwen3.5:4b",
            temperature: 0.7,
            timeoutSeconds: 120.0
        )
        loadConfig()
    }
    
    public func getProvider() -> ModelProviderProtocol {
        let current = config
        switch current.providerType {
        case .ollama:
            return ollama
        case .lmstudio, .custom:
            return lmStudio
        case .mlx:
            return mlxLocal
        }
    }
    
    public func checkHealth() async -> Result<String, Error> {
        let current = config
        return await getProvider().checkHealth(config: current)
    }
    
    public func streamResponse(messages: [ChatMessagePayload]) -> AsyncThrowingStream<String, Error> {
        let current = config
        return getProvider().streamChat(messages: messages, config: current)
    }
    
    private func loadConfig() {
        guard let data = try? Data(contentsOf: configFileURL),
              let saved = try? JSONDecoder().decode(ModelEndpointConfig.self, from: data) else {
            return
        }
        self._config = saved
    }
    
    private func saveConfig() {
        guard let data = try? JSONEncoder().encode(_config) else { return }
        try? data.write(to: configFileURL, options: .atomic)
    }
}
