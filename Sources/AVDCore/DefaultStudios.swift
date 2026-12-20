// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

// MARK: - Visual Art & Diffusion Studio Implementation

public final class VisualArtDiffusionStudio: WitnessStudio, @unchecked Sendable {
    public static let shared = VisualArtDiffusionStudio()
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: "visual_art",
            name: "Visual Art & Diffusion Studio",
            description: "On-device Stable Diffusion & CoreML art generation powered by Draw Things and local neural pipelines (Mochi-4B, FastMetal-QAD, DevInchi).",
            category: .creative,
            iconName: "paintpalette.line.horizontal",
            capabilities: [
                "Draw Things CoreML Integration",
                "Local Stable Diffusion (Mochi-4B / DevInchi)",
                "Style Emulation (Renaissance, Cyberpunk, Concept Art)",
                "High-Resolution 768x768 Rendering",
                "Automated Prompt Engineering & Negative Guidance"
            ],
            requiredTools: ["draw_things_art_generate", "open_application"],
            requiredModels: ["qwen3.5:4b", "Mochi-4B"],
            supportedInputs: ["Art Prompt", "Style Presets", "Reference Aspect Ratio"],
            supportedOutputs: [".png", ".jpg", ".webp"],
            status: .ready,
            statusReason: "Draw Things App and local AI art workspace connected"
        )
    }
    
    public init() {}
    public func configure() async throws {}
    public func healthCheck() async -> StudioHealth {
        let ready = await DrawThingsImageGenerator.apiIsReady()
        return ready
            ? StudioHealth(status: .ready, details: "Draw Things local HTTP API is ready")
            : StudioHealth(status: .needsSetup, details: "Enable Draw Things HTTP API on localhost port 7860", missingDependencies: ["Draw Things HTTP API server"])
    }
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        let images = try await DrawThingsImageGenerator.generate(prompt: task.prompt, width: 768, height: 768)
        let outputDirectory = WitnessPaths.assets.appendingPathComponent("art", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let assets = try images.enumerated().map { index, data -> UnifiedAsset in
            let url = outputDirectory.appendingPathComponent("studio_art_\(UUID().uuidString).png")
            try data.write(to: url, options: .atomic)
            return UnifiedAsset(
                name: "Generated Artwork \(index + 1)",
                type: .image,
                studioId: "visual_art",
                filePath: url.path,
                fileSizeBytes: Int64(data.count),
                metadata: ["Prompt": task.prompt, "Resolution": "768x768", "Engine": "Draw Things"],
                tags: ["AI Art", "Draw Things"]
            )
        }
        return StudioResult(
            success: true,
            outputSummary: "Generated and saved \(assets.count) image(s) for the prompt.",
            producedAssets: assets,
            metadata: ["Prompt": task.prompt, "Engine": "Draw Things"]
        )
    }
    public func cancel(taskID: UUID) async {}
}

// MARK: - Creative & Film Studio Implementation

public final class CreativeFilmStudio: WitnessStudio, @unchecked Sendable {
    public static let shared = CreativeFilmStudio()
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: "creative",
            name: "Creative & Film Studio",
            description: "Local motion-film rendering from a still image using a cinematic Ken Burns move and FFmpeg. Prompt-only video first needs a generated still image.",
            category: .creative,
            iconName: "film.stack.fill",
            capabilities: [
                "Motion film from an existing still image",
                "Ken Burns zoom and pan",
                "H.264 1080p / 24 fps MP4"
            ],
            requiredTools: ["ffmpeg", "draw_things_art_generate"],
            requiredModels: [],
            supportedInputs: ["Witness image asset", "Prompt and local image generation"],
            supportedOutputs: [".mp4"],
            status: GovernedCommandRunner.executableURL(named: "ffmpeg") == nil ? .needsSetup : .ready,
            statusReason: GovernedCommandRunner.executableURL(named: "ffmpeg") == nil ? "Install FFmpeg to render motion films" : "Still-image motion rendering is available; Draw Things is needed for prompt-only source images"
        )
    }
    
    private var activeTasks: [UUID: Process] = [:]
    private let queue = DispatchQueue(label: "com.awitness.creativefilmstudio", attributes: .concurrent)
    
    public init() {}
    
    public func configure() async throws {
        // Verify ffmpeg exists
        let ffmpegPaths = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        let hasFFmpeg = ffmpegPaths.contains { FileManager.default.fileExists(atPath: $0) }
        guard hasFFmpeg else {
            throw NSError(domain: "Witness.CreativeStudio", code: 404, userInfo: [NSLocalizedDescriptionKey: "FFmpeg binary not found in standard paths"])
        }
    }
    
    public func healthCheck() async -> StudioHealth {
        let hasFFmpeg = GovernedCommandRunner.executableURL(named: "ffmpeg") != nil
        if hasFFmpeg {
            return StudioHealth(status: .ready, details: "FFmpeg still-to-film rendering is ready. Prompt-only films also need Draw Things HTTP API.")
        } else {
            return StudioHealth(status: .needsSetup, details: "FFmpeg binary missing", missingDependencies: ["ffmpeg"])
        }
    }
    
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        let inputAsset = StudioRegistry.shared.allAssets().first { task.inputAssetIds.contains($0.id) && $0.type == .image }
        let imagePath = context.parameters["imagePath"] ?? inputAsset?.filePath
        guard let imagePath else {
            throw NSError(domain: "Witness.CreativeStudio", code: 400, userInfo: [NSLocalizedDescriptionKey: "Supply an existing Witness image asset. Prompt-only video generation can chain Draw Things image generation with the motion-film tool."])
        }
        let duration = Double(context.parameters["durationSeconds"] ?? "8") ?? 8
        let asset = try await CreativeArtifactGenerator.createKenBurnsVideo(imagePath: imagePath, prompt: task.prompt, duration: duration)
        return StudioResult(success: true, outputSummary: "Rendered a 1080p motion film from the selected still image.", producedAssets: [asset], metadata: asset.metadata)
    }
    
    public func cancel(taskID: UUID) async {
        queue.async(flags: .barrier) {
            if let proc = self.activeTasks[taskID], proc.isRunning {
                proc.terminate()
            }
            self.activeTasks.removeValue(forKey: taskID)
        }
    }
}

// MARK: - Music & Soundtrack Studio Implementation

public final class MusicSoundtrackStudio: WitnessStudio, @unchecked Sendable {
    public static let shared = MusicSoundtrackStudio()
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: "music",
            name: "Music & Soundtrack Studio",
            description: "Procedural ambient soundscape generation with local FFmpeg (rain, wind, drone, or space textures).",
            category: .creative,
            iconName: "waveform.badge.magnifyingglass",
            capabilities: [
                "Rain, wind, drone, and space ambience",
                "48 kHz stereo PCM WAV export",
                "Local procedural synthesis"
            ],
            requiredTools: ["ffmpeg", "python3"],
            requiredModels: [],
            supportedInputs: ["Score Brief", "WAV/MP3 Audio"],
            supportedOutputs: [".wav (16-bit 48kHz)"],
            status: GovernedCommandRunner.executableURL(named: "ffmpeg") == nil ? .needsSetup : .ready,
            statusReason: "Procedural ambience is available; neural instrument and vocal composition are not included"
        )
    }
    
    public init() {}
    
    public func configure() async throws {}
    
    public func healthCheck() async -> StudioHealth {
        let ready = GovernedCommandRunner.executableURL(named: "ffmpeg") != nil
        return StudioHealth(status: ready ? .ready : .needsSetup,
                            details: ready ? "Procedural ambient WAV rendering is ready; this does not compose neural instruments or vocals." : "FFmpeg is missing.",
                            missingDependencies: ready ? [] : ["ffmpeg"])
    }
    
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        let prompt = task.prompt
        let lower = prompt.lowercased()
        let style = context.parameters["style"] ?? (["wind", "drone", "space", "rain"].first { lower.contains($0) } ?? "rain")
        let duration = Double(context.parameters["durationSeconds"] ?? "30") ?? 30
        let asset = try await CreativeArtifactGenerator.createAmbientAudio(prompt: prompt, style: style, duration: duration)
        return StudioResult(success: true, outputSummary: "Rendered a local procedural ambient soundscape.", producedAssets: [asset], metadata: asset.metadata)
    }
    
    public func cancel(taskID: UUID) async {}
}

// MARK: - Design & Identity Studio Implementation

public final class DesignIdentityStudio: WitnessStudio, @unchecked Sendable {
    public static let shared = DesignIdentityStudio()
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: "design",
            name: "Design & Identity Studio",
            description: "Render a finished single-image design brief with the currently loaded local Draw Things model.",
            category: .creative,
            iconName: "paintpalette.fill",
            capabilities: [
                "Prompt-to-image key art and posters",
                "Local image rendering through Draw Things",
                "PNG artifact registration"
            ],
            requiredTools: ["draw_things_art_generate"],
            requiredModels: [],
            supportedInputs: ["Creative Brief", "Visual References"],
            supportedOutputs: [".png", ".svg", ".pdf"],
            status: .needsSetup,
            statusReason: "Requires Draw Things local HTTP API"
        )
    }
    
    public init() {}
    public func configure() async throws {}
    public func healthCheck() async -> StudioHealth {
        let ready = await DrawThingsImageGenerator.apiIsReady()
        return StudioHealth(status: ready ? .ready : .needsSetup,
                            details: ready ? "Draw Things design image rendering is ready." : "Enable Draw Things HTTP API on localhost port 7860.",
                            missingDependencies: ready ? [] : ["Draw Things HTTP API"])
    }
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        let images = try await DrawThingsImageGenerator.generate(prompt: task.prompt, width: 768, height: 768)
        let directory = WitnessPaths.assets.appendingPathComponent("art", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let assets = try images.enumerated().map { index, data -> UnifiedAsset in
            let url = directory.appendingPathComponent("design_\(UUID().uuidString).png")
            try data.write(to: url, options: .atomic)
            return UnifiedAsset(name: "Design Artwork \(index + 1)", type: .image, studioId: "design",
                                filePath: url.path, fileSizeBytes: Int64(data.count),
                                metadata: ["Prompt": task.prompt, "Resolution": "768x768", "Engine": "Draw Things"],
                                tags: ["Design", "Generated", "Draw Things"])
        }
        return StudioResult(success: true, outputSummary: "Rendered and saved \(assets.count) design image(s).", producedAssets: assets,
                            metadata: ["Engine": "Draw Things", "Prompt": task.prompt])
    }
    public func cancel(taskID: UUID) async {}
}

// MARK: - Publishing & Editorial Studio Implementation

public final class PublishingEditorialStudio: WitnessStudio, @unchecked Sendable {
    public static let shared = PublishingEditorialStudio()
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: "publishing",
            name: "Publishing & Editorial Studio",
            description: "Save finished Markdown content to disk and register it in the Witness Asset Library.",
            category: .creative,
            iconName: "book.pages.fill",
            capabilities: [
                "Markdown document artifacts",
                "Automatic Asset Library registration",
                "Reveal deliverables in Finder"
            ],
            requiredTools: [],
            requiredModels: ["qwen3.5:4b"],
            supportedInputs: ["Raw Notes", "Project Manifests"],
            supportedOutputs: [".md", ".pdf", ".fountain"],
            status: .ready,
            statusReason: "Local Markdown artifact export is ready"
        )
    }
    
    public init() {}
    public func configure() async throws {}
    public func healthCheck() async -> StudioHealth { .ready }
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        let content = task.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else {
            throw NSError(domain: "Witness.PublishingStudio", code: 400, userInfo: [NSLocalizedDescriptionKey: "Document content is empty."])
        }
        let directory = WitnessPaths.assets.appendingPathComponent("Generated", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("publication_\(UUID().uuidString).md")
        try Data(content.utf8).write(to: fileURL, options: .atomic)
        let title = task.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let asset = UnifiedAsset(name: title.isEmpty ? "Published Document" : title, type: .document,
                                 studioId: "publishing", filePath: fileURL.path, fileSizeBytes: Int64(content.utf8.count),
                                 metadata: ["Format": "Markdown"], tags: ["Generated", "Document", "Publishing"])
        return StudioResult(success: true, outputSummary: "Saved the finished Markdown document to \(fileURL.path).",
                            producedAssets: [asset], metadata: ["Format": "Markdown", "Path": fileURL.path])
    }
    public func cancel(taskID: UUID) async {}
}

// MARK: - 3D & Worldbuilding Studio Implementation

public final class Worldbuilding3DStudio: WitnessStudio, @unchecked Sendable {
    public static let shared = Worldbuilding3DStudio()
    
    public var manifest: StudioManifest {
        StudioManifest(
            id: "3d",
            name: "3D & Worldbuilding Studio",
            description: "Spatial scene configuration, environment concepting, Blender integration, and procedural asset layout.",
            category: .interactive,
            iconName: "cube.transparent.fill",
            capabilities: [
                "Scene Hierarchy & Camera Staging",
                "Environment Lore & World Bibles",
                "Procedural Geometry Directives",
                "Blender Headless Script Generation"
            ],
            requiredTools: ["python3"],
            requiredModels: ["qwen3.5:4b"],
            supportedInputs: ["Scene Description", "Scale Parameters"],
            supportedOutputs: [".blend (script)", ".obj", ".gltf"],
            status: .needsSetup,
            statusReason: "Requires Blender 4.x CLI path configuration"
        )
    }
    
    public init() {}
    public func configure() async throws {
        let hasBlender = FileManager.default.fileExists(atPath: "/Applications/Blender.app")
        guard hasBlender else {
            throw NSError(domain: "Witness.3DStudio", code: 404, userInfo: [NSLocalizedDescriptionKey: "Blender.app is not installed"])
        }
    }
    
    public func healthCheck() async -> StudioHealth {
        let hasBlender = FileManager.default.fileExists(atPath: "/Applications/Blender.app")
        if hasBlender {
            return StudioHealth(status: .ready, details: "Blender 4.x CLI detected")
        } else {
            return StudioHealth(status: .needsSetup, details: "Blender.app missing from /Applications", missingDependencies: ["Blender.app"])
        }
    }
    
    public func execute(_ task: StudioTask, context: StudioContext) async throws -> StudioResult {
        throw NSError(domain: "Witness.3DStudio", code: 503, userInfo: [NSLocalizedDescriptionKey: "Cannot execute: Blender.app is not installed"])
    }
    
    public func cancel(taskID: UUID) async {}
}
