// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class CLIExecutionEngine: @unchecked Sendable {
    public static let shared = CLIExecutionEngine()
    
    // Whitelisted binaries allowed for safe developer operations
    public static let allowedBinaries: Set<String> = [
        "git", "swift", "python3", "uv", "ffmpeg", "ffprobe", "node", "npm", "uname", "sw_vers", "echo", "pwd", "date", "whoami"
    ]
    
    private init() {}
    
    public func execute(
        binary: String,
        arguments: [String],
        workingDirectory: URL? = nil,
        environment: [String: String]? = nil,
        timeout: TimeInterval = 60.0
    ) async throws -> ToolExecutionResult {
        // 1. Validation & Allowlist check
        guard Self.allowedBinaries.contains(binary) else {
            return ToolExecutionResult(
                success: false,
                output: "",
                error: "Execution blocked: Binary '\(binary)' is not permitted by CLI governance policy."
            )
        }
        
        // 2. Discover full binary path
        let resolvedPath = try resolveBinaryPath(binary)
        
        // 3. Process Execution
        let process = Process()
        process.executableURL = URL(fileURLWithPath: resolvedPath)
        process.arguments = arguments
        
        let workDir = workingDirectory ?? WitnessPaths.applicationSupport
        process.currentDirectoryURL = workDir
        
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let customEnv = environment {
            for (k, v) in customEnv { env[k] = v }
        }
        process.environment = env
        
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        
        try process.run()
        
        // Asynchronously read stdout and stderr with timeout
        return try await withThrowingTaskGroup(of: ToolExecutionResult.self) { group in
            group.addTask {
                let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                
                let outStr = String(data: stdoutData, encoding: .utf8) ?? ""
                let errStr = String(data: stderrData, encoding: .utf8) ?? ""
                let success = process.terminationStatus == 0
                
                return ToolExecutionResult(
                    success: success,
                    output: outStr.trimmingCharacters(in: .whitespacesAndNewlines),
                    error: success ? nil : (errStr.isEmpty ? "Exit code \(process.terminationStatus)" : errStr)
                )
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if process.isRunning {
                    process.terminate()
                }
                throw NSError(domain: "Witness.CLIExecutionEngine", code: 408, userInfo: [NSLocalizedDescriptionKey: "CLI command timed out after \(timeout)s"])
            }
            
            let first = try await group.next()!
            group.cancelAll()
            return first
        }
    }
    
    private func resolveBinaryPath(_ binary: String) throws -> String {
        let commonPaths = [
            "/opt/homebrew/bin/\(binary)",
            "/usr/local/bin/\(binary)",
            "/usr/bin/\(binary)",
            "/bin/\(binary)"
        ]
        for path in commonPaths {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        throw NSError(domain: "Witness.CLIExecutionEngine", code: 404, userInfo: [NSLocalizedDescriptionKey: "Executable '\(binary)' not found on host."])
    }
}
