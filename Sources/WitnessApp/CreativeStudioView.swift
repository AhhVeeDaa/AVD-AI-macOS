// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AppKit
import AVDCore

struct CreativeStudioView: View {
    @ObservedObject var vm: AppViewModel
    @State private var bridgeStatus: String = "Online (Pressure: normal)"
    @State private var isRendering: Bool = false
    @State private var renderLog: String = ""
    @State private var diskHeadroom: String = "229.85 GB Free"
    
    init(vm: AppViewModel) {
        self.vm = vm
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().background(WitnessTheme.borderSubtle)
            contentBody
        }
        .background(WitnessTheme.bgDeep)
        .onAppear {
            refreshBridgeStatus()
        }
    }
    
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "film.stack.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(WitnessTheme.cyanAccent)
                    Text("Witness Creative Engine • Film Studio")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(WitnessTheme.textPrimary)
                }
                Text("Local AI Filmmaking Studio (Apple Silicon M4 • FastMetal-QAD 1.3B • FCPXML 12.4)")
                    .font(.system(size: 12))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            Spacer()
            
            Button(action: refreshBridgeStatus) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text("Refresh Status")
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(WitnessTheme.bgSurface)
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .background(WitnessTheme.bgElevated)
    }
    
    private var contentBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                telemetrySection
                latestProductionSection
                pipelineSection
            }
            .padding(20)
        }
    }
    
    private var telemetrySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ENGINE TELEMETRY & HARDWARE HEALTH")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(WitnessTheme.cyanAccent)
                .tracking(1.0)
            
            HStack(spacing: 16) {
                telemetryTile(label: "Bridge Link", value: bridgeStatus, icon: "bolt.horizontal.circle.fill", color: WitnessTheme.cyanAccent)
                telemetryTile(label: "Available Storage", value: diskHeadroom, icon: "internaldrive.fill", color: .green)
                telemetryTile(label: "Neural Video Engine", value: "FastMetal-1.3B", icon: "brain.head.profile", color: .orange)
            }
        }
        .padding(16)
        .background(WitnessTheme.bgSurface)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
    }
    
    private var latestProductionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("LATEST FILM PRODUCTION")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .tracking(1.0)
                    Text("THE LAST SIGNAL (Kampala 2048)")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(WitnessTheme.textPrimary)
                }
                Spacer()
                
                HStack(spacing: 10) {
                    Button(action: playMasterFilm) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.circle.fill")
                            Text("Play Master MP4")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(WitnessTheme.cyanAccent)
                        .foregroundColor(WitnessTheme.bgDeep)
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: openFinalCut) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Open in Final Cut Pro")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(WitnessTheme.bgDeep)
                        .foregroundColor(WitnessTheme.cyanAccent)
                        .cornerRadius(6)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(WitnessTheme.cyanAccent, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            
            Text("Specification: 1920x1080 @ 24.00 fps Rec.709 • 2.39:1 CinemaScope • Runtime: 60.50s • FastMetal-QAD 1.3B Neural Video Shots + 4-Layer Binaural Soundscape.")
                .font(.system(size: 12))
                .foregroundColor(WitnessTheme.textMuted)
            
            Button(action: revealInFinder) {
                HStack(spacing: 4) {
                    Image(systemName: "folder.fill")
                    Text("Reveal Project in Finder")
                }
                .font(.system(size: 11))
                .foregroundColor(WitnessTheme.textMuted)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(WitnessTheme.bgSurface)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
    }
    
    private var pipelineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("AUTOMATED PRODUCTION PIPELINE")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(WitnessTheme.cyanAccent)
                .tracking(1.0)
            
            Text("Trigger timeline assembly, conforming, speech synthesis, and FCPXML synchronization directly from Witness App.")
                .font(.system(size: 12))
                .foregroundColor(WitnessTheme.textMuted)
            
            Button(action: triggerFullRender) {
                HStack(spacing: 8) {
                    if isRendering {
                        ProgressView().scaleEffect(0.8)
                    } else {
                        Image(systemName: "gearshape.arrow.triangle.2.circlepath")
                    }
                    Text(isRendering ? "Rendering Pipeline Active..." : "Run Autonomous Render Pipeline")
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(isRendering ? Color.gray : WitnessTheme.cyanAccent)
                .foregroundColor(WitnessTheme.bgDeep)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(isRendering)
            
            if !renderLog.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Execution Log:")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(WitnessTheme.textMuted)
                    ScrollView {
                        Text(renderLog)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(WitnessTheme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 120)
                    .background(WitnessTheme.bgDeep)
                    .cornerRadius(6)
                }
            }
        }
        .padding(16)
        .background(WitnessTheme.bgSurface)
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WitnessTheme.borderSubtle, lineWidth: 1))
    }
    
    private func telemetryTile(label: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(WitnessTheme.textMuted)
                Text(value)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
            }
            Spacer()
        }
        .padding(12)
        .background(WitnessTheme.bgDeep)
        .cornerRadius(8)
    }
    
    private func refreshBridgeStatus() {
        Task {
            let bridgePath = Bundle.main.path(forResource: "witness_bridge", ofType: "py") ?? WitnessPaths.applicationSupport.appendingPathComponent("CreativeEngine/witness_bridge.py").path
            let venvPython = ProcessInfo.processInfo.environment["WITNESS_PYTHON"] ?? "/usr/bin/python3"
            
            let process = Process()
            process.executableURL = URL(fileURLWithPath: venvPython)
            process.arguments = [bridgePath, "status"]
            
            let pipe = Pipe()
            process.standardOutput = pipe
            
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let str = String(data: data, encoding: .utf8),
                   let dict = (try? JSONSerialization.jsonObject(with: Data(str.utf8))) as? [String: Any] {
                    await MainActor.run {
                        let pressure = dict["memory_pressure"] as? String ?? "normal"
                        let freeDisk = dict["free_disk_gb"] as? Double ?? 0.0
                        self.bridgeStatus = "Online (Pressure: \(pressure))"
                        self.diskHeadroom = "\(freeDisk) GB Free"
                    }
                }
            } catch {
                await MainActor.run {
                    self.bridgeStatus = "Offline: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func playMasterFilm() {
        let master = URL(fileURLWithPath: WitnessPaths.userMoviesDirectory.appendingPathComponent("the_last_signal_master.mp4").path)
        NSWorkspace.shared.open(master)
    }
    
    private func openFinalCut() {
        let fcpxml = URL(fileURLWithPath: WitnessPaths.userMoviesDirectory.appendingPathComponent("the_last_signal.fcpxml").path)
        let fcpApp = URL(fileURLWithPath: "/Applications/Final Cut Pro Creator Studio.app")
        NSWorkspace.shared.open([fcpxml], withApplicationAt: fcpApp, configuration: NSWorkspace.OpenConfiguration())
    }
    
    private func revealInFinder() {
        let dir = URL(fileURLWithPath: WitnessPaths.userMoviesDirectory.path)
        NSWorkspace.shared.activateFileViewerSelecting([dir])
    }
    
    private func triggerFullRender() {
        isRendering = true
        renderLog = "Starting autonomous render pipeline...\n"
        Task {
            let bridgePath = Bundle.main.path(forResource: "witness_bridge", ofType: "py") ?? WitnessPaths.applicationSupport.appendingPathComponent("CreativeEngine/witness_bridge.py").path
            let venvPython = ProcessInfo.processInfo.environment["WITNESS_PYTHON"] ?? "/usr/bin/python3"
            
            let process = Process()
            process.executableURL = URL(fileURLWithPath: venvPython)
            process.arguments = [bridgePath, "render_film", WitnessPaths.userMoviesDirectory.path]
            
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let str = String(data: data, encoding: .utf8) ?? ""
                await MainActor.run {
                    self.isRendering = false
                    self.renderLog += str
                }
            } catch {
                await MainActor.run {
                    self.isRendering = false
                    self.renderLog += "Error: \(error.localizedDescription)\n"
                }
            }
        }
    }
}
