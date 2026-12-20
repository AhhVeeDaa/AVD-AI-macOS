import Foundation

public enum WitnessRunStatus: String, Codable, Sendable {
    case running, waitingForApproval, completed, failed, cancelled, interrupted
}

public struct WitnessRunRecord: Identifiable, Codable, Sendable {
    public let id: UUID
    public var prompt: String
    public var creationKey: String?
    public var status: WitnessRunStatus
    public var phase: String
    public let startedAt: Date
    public var updatedAt: Date
    public var completedAt: Date?
    public var error: String?
    public var artifactPaths: [String]

    public init(id: UUID = UUID(), prompt: String, creationKey: String? = nil, status: WitnessRunStatus = .running,
                phase: String = "Starting", startedAt: Date = Date(), updatedAt: Date = Date(),
                completedAt: Date? = nil, error: String? = nil, artifactPaths: [String] = []) {
        self.id = id
        self.prompt = prompt
        self.creationKey = creationKey
        self.status = status
        self.phase = phase
        self.startedAt = startedAt
        self.updatedAt = updatedAt
        self.completedAt = completedAt
        self.error = error
        self.artifactPaths = artifactPaths
    }
}

/// Durable, local-only run history. On launch, unfinished runs are marked interrupted
/// and can be retried from their original prompt in the Activity Centre.
public final class RunJournal: @unchecked Sendable {
    public static let shared = RunJournal()
    private let queue = DispatchQueue(label: "com.awitness.runjournal")
    private let fileURL = WitnessPaths.applicationSupport.appendingPathComponent("run_history.json")
    private var records: [WitnessRunRecord] = []

    private init() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([WitnessRunRecord].self, from: data) {
            records = decoded
        }
        for index in records.indices where records[index].status == .running || records[index].status == .waitingForApproval {
            records[index].status = .interrupted
            records[index].phase = "App closed before delivery; retry is available"
            records[index].updatedAt = Date()
            records[index].completedAt = Date()
        }
        persist()
    }

    public func all() -> [WitnessRunRecord] { queue.sync { records } }

    @discardableResult
    public func start(prompt: String, creationKey: String? = nil) -> UUID {
        queue.sync {
            let reusedPaths = creationKey.flatMap { key in records.first { $0.creationKey == key && $0.status == .completed }?.artifactPaths } ?? []
            let record = WitnessRunRecord(prompt: prompt, creationKey: creationKey, artifactPaths: reusedPaths)
            records.insert(record, at: 0)
            trimAndPersist()
            return record.id
        }
    }

    public func update(_ id: UUID, status: WitnessRunStatus? = nil, phase: String,
                       error: String? = nil, artifactPaths: [String]? = nil, finish: Bool = false) {
        queue.sync {
            guard let index = records.firstIndex(where: { $0.id == id }) else { return }
            if let status { records[index].status = status }
            records[index].phase = phase
            records[index].error = error
            if let artifactPaths {
                records[index].artifactPaths = Array(Set(records[index].artifactPaths + artifactPaths)).sorted()
            }
            records[index].updatedAt = Date()
            if finish { records[index].completedAt = Date() }
            trimAndPersist()
        }
    }

    private func trimAndPersist() {
        if records.count > 100 { records = Array(records.prefix(100)) }
        persist()
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(records) { try? data.write(to: fileURL, options: .atomic) }
    }
}
