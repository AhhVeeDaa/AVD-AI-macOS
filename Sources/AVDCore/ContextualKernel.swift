// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class ContextualKernel: @unchecked Sendable {
    public static let shared = ContextualKernel()
    
    private let queue = DispatchQueue(label: "com.awitness.contextualkernel", attributes: .concurrent)
    private var contextItems: [UUID: ContextItem] = [:]
    private var projectContextIndex: [UUID: Set<UUID>] = [:] // O(1) indexed lookup per project
    private let storageURL: URL
    
    private init() {
        self.storageURL = WitnessPaths.configuration.appendingPathComponent("contextual_kernel.json")
        loadFromDisk()
    }
    
    // MARK: - CRUD & O(1) Hash Map Indexed Retrieval
    
    public func setContext(
        key: String,
        value: String,
        projectId: UUID? = nil,
        provenance: ContextProvenance = .confirmedFact,
        confidence: Double = 1.0
    ) {
        queue.sync(flags: .barrier) {
            // Check for existing matching key in scope
            let existingId = self.contextItems.values.first(where: { $0.key == key && $0.projectId == projectId })?.id
            let id = existingId ?? UUID()
            
            let item = ContextItem(
                id: id,
                projectId: projectId,
                key: key,
                value: value,
                provenance: provenance,
                confidence: confidence,
                timestamp: self.contextItems[id]?.timestamp ?? Date(),
                lastUpdated: Date(),
                isStale: false
            )
            
            self.contextItems[id] = item
            
            if let pId = projectId {
                var set = self.projectContextIndex[pId] ?? Set<UUID>()
                set.insert(id)
                self.projectContextIndex[pId] = set
            }
            
            self.saveToDisk()
        }
    }
    
    public func getContext(key: String, projectId: UUID? = nil) -> ContextItem? {
        queue.sync {
            if let pId = projectId, let ids = self.projectContextIndex[pId] {
                for id in ids {
                    if let item = self.contextItems[id], item.key == key {
                        return item
                    }
                }
            }
            return self.contextItems.values.first(where: { $0.key == key && $0.projectId == projectId })
        }
    }
    
    public func getProjectContext(projectId: UUID) -> [ContextItem] {
        queue.sync {
            guard let ids = self.projectContextIndex[projectId] else { return [] }
            return ids.compactMap { self.contextItems[$0] }
                .sorted(by: { $0.lastUpdated > $1.lastUpdated })
        }
    }
    
    public func allContextItems() -> [ContextItem] {
        queue.sync {
            Array(self.contextItems.values).sorted(by: { $0.lastUpdated > $1.lastUpdated })
        }
    }
    
    public func markStale(id: UUID) {
        queue.sync(flags: .barrier) {
            if var item = self.contextItems[id] {
                item.isStale = true
                self.contextItems[id] = item
                self.saveToDisk()
            }
        }
    }
    
    public func deleteContext(id: UUID) {
        queue.sync(flags: .barrier) {
            if let item = self.contextItems.removeValue(forKey: id), let pId = item.projectId {
                self.projectContextIndex[pId]?.remove(id)
            }
            self.saveToDisk()
        }
    }
    
    // MARK: - Persistence (Atomic Writes)
    
    private func saveToDisk() {
        let items = Array(self.contextItems.values)
        do {
            let data = try JSONEncoder().encode(items)
            try data.write(to: self.storageURL, options: .atomic)
        } catch {
            print("[ContextualKernel] Failed to atomically save context items: \(error)")
        }
    }
    
    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            let items = try JSONDecoder().decode([ContextItem].self, from: data)
            self.contextItems.removeAll()
            self.projectContextIndex.removeAll()
            for item in items {
                self.contextItems[item.id] = item
                if let pId = item.projectId {
                    var set = self.projectContextIndex[pId] ?? Set<UUID>()
                    set.insert(item.id)
                    self.projectContextIndex[pId] = set
                }
            }
        } catch {
            print("[ContextualKernel] Error reading context store: \(error)")
        }
    }
}
