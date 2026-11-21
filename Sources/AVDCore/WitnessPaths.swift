// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

/// Centralized, portable directory and file path resolver for Witness.
/// Guarantees that no developer-specific or hardcoded user paths are used.
/// Supports standard macOS directories:
/// ~/Library/Application Support/Witness/
///   ├── Configuration/
///   ├── Models/
///   ├── Extensions/
///   ├── Projects/
///   ├── Assets/
///   ├── Logs/
///   ├── Cache/
///   └── Backups/
public enum WitnessPaths {

    /// Base Application Support directory: ~/Library/Application Support/Witness
    public static var applicationSupport: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Witness", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Configuration directory: ~/Library/Application Support/Witness/Configuration
    public static var configuration: URL {
        let dir = applicationSupport.appendingPathComponent("Configuration", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Extensions directory: ~/Library/Application Support/Witness/Extensions
    public static var extensions: URL {
        let dir = applicationSupport.appendingPathComponent("Extensions", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Projects directory: ~/Library/Application Support/Witness/Projects
    public static var projects: URL {
        let dir = applicationSupport.appendingPathComponent("Projects", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Assets directory: ~/Library/Application Support/Witness/Assets
    public static var assets: URL {
        let dir = applicationSupport.appendingPathComponent("Assets", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Logs directory: ~/Library/Application Support/Witness/Logs
    public static var logs: URL {
        let dir = applicationSupport.appendingPathComponent("Logs", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Cache directory: ~/Library/Caches/com.awitness.Witness
    public static var cache: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = caches.appendingPathComponent("com.awitness.Witness", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Backups directory: ~/Library/Application Support/Witness/Backups
    public static var backups: URL {
        let dir = applicationSupport.appendingPathComponent("Backups", isDirectory: true)
        ensureDirectoryExists(dir)
        return dir
    }

    /// Standard user Movies export folder: ~/Movies/Witness/
    public static var userMoviesDirectory: URL {
        if let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first {
            let dir = movies.appendingPathComponent("Witness", isDirectory: true)
            ensureDirectoryExists(dir)
            return dir
        }
        return projects
    }

    /// Safe check & create directory helper
    @discardableResult
    public static func ensureDirectoryExists(_ url: URL) -> Bool {
        if !FileManager.default.fileExists(atPath: url.path) {
            do {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                return true
            } catch {
                return false
            }
        }
        return true
    }
}
