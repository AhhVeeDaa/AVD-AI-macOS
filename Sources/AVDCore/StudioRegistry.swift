// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public final class StudioRegistry: @unchecked Sendable {
    public static let shared = StudioRegistry()
    
    private let queue = DispatchQueue(label: "com.awitness.studioregistry", attributes: .concurrent)
    private var studios: [StudioManifest] = []
    private var assets: [UnifiedAsset] = []
    private var projects: [StudioProject] = []
    private var tasks: [StudioTaskRecord] = []
    private var studioInstances: [String: WitnessStudio] = [:]
    private var assetRegistryURL: URL {
        WitnessPaths.applicationSupport.appendingPathComponent("asset_registry.json")
    }
    
    private init() {
        registerDefaultStudioInstances()
        registerDefaultStudios()
        registerDefaultAssets()
        registerDefaultProjects()
    }
    
    // MARK: - Studios
    
    // MARK: - Studio SDK Dynamic Registration
    
    public func registerStudio(_ studio: WitnessStudio) {
        queue.sync(flags: .barrier) {
            let manifest = studio.manifest
            self.studioInstances[manifest.id] = studio
            
            if let idx = self.studios.firstIndex(where: { $0.id == manifest.id }) {
                self.studios[idx] = manifest
            } else {
                self.studios.append(manifest)
            }
        }
    }
    
    public func studioInstance(byId id: String) -> WitnessStudio? {
        queue.sync { self.studioInstances[id] }
    }
    
    public func executeStudioTask(studioId: String, task: StudioTask, context: StudioContext) async throws -> StudioResult {
        guard let studio = studioInstance(byId: studioId) else {
            throw NSError(domain: "Witness.StudioRegistry", code: 404, userInfo: [NSLocalizedDescriptionKey: "Studio not registered"])
        }
        
        let taskRecord = StudioTaskRecord(
            id: task.id,
            name: task.name,
            studioId: studioId,
            conversationId: context.conversationId,
            status: .running,
            progress: 0.1,
            statusDescription: "Dispatching to \(studio.manifest.name)"
        )
        recordTask(taskRecord)
        
        do {
            let result = try await studio.execute(task, context: context)
            updateTask(id: task.id, status: .completed, progress: 1.0, description: result.outputSummary)
            for asset in result.producedAssets {
                recordAsset(asset)
            }
            return result
        } catch {
            updateTask(id: task.id, status: .failed, progress: 0.0, description: "Execution failed", error: error.localizedDescription)
            throw error
        }
    }
    
    public func cancelStudioTask(studioId: String, taskId: UUID) async {
        if let studio = studioInstance(byId: studioId) {
            await studio.cancel(taskID: taskId)
            updateTask(id: taskId, status: .cancelled, progress: 0.0, description: "Cancelled by user")
        }
    }

    public func allStudios() -> [StudioManifest] {
        queue.sync { self.studios }
    }
    
    public func studio(byId id: String) -> StudioManifest? {
        queue.sync { self.studios.first { $0.id == id } }
    }
    
    public func updateStudioStatus(id: String, status: StudioStatus, reason: String) {
        queue.async(flags: .barrier) {
            if let idx = self.studios.firstIndex(where: { $0.id == id }) {
                self.studios[idx].status = status
                self.studios[idx].statusReason = reason
            }
        }
    }
    
    // MARK: - Assets
    
    public func allAssets() -> [UnifiedAsset] {
        queue.sync { self.assets }
    }
    
    public func recordAsset(_ asset: UnifiedAsset) {
        queue.async(flags: .barrier) {
            self.assets.removeAll { $0.id == asset.id || $0.filePath == asset.filePath }
            self.assets.insert(asset, at: 0)
            self.persistAssets()
        }
    }

    private func persistAssets() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(assets) else { return }
        try? data.write(to: assetRegistryURL, options: .atomic)
    }
    
    // MARK: - Projects
    
    public func allProjects() -> [StudioProject] {
        queue.sync { self.projects }
    }
    
    public func recordProject(_ project: StudioProject) {
        queue.async(flags: .barrier) {
            self.projects.insert(project, at: 0)
        }
    }
    
    // MARK: - Task & Activity Centre
    
    public func allTasks() -> [StudioTaskRecord] {
        queue.sync { self.tasks }
    }
    
    public func recordTask(_ task: StudioTaskRecord) {
        queue.async(flags: .barrier) {
            self.tasks.insert(task, at: 0)
        }
    }
    
    public func updateTask(id: UUID, status: TaskStatus, progress: Double, description: String, error: String? = nil) {
        queue.async(flags: .barrier) {
            if let idx = self.tasks.firstIndex(where: { $0.id == id }) {
                self.tasks[idx].status = status
                self.tasks[idx].progress = progress
                self.tasks[idx].statusDescription = description
                self.tasks[idx].errorMessage = error
                if status == .completed || status == .failed || status == .cancelled {
                    self.tasks[idx].completedAt = Date()
                }
            }
        }
    }
    
    // MARK: - Natural Language Intent Router
    
    public func routeIntent(query: String) -> (studio: StudioManifest, rationale: String)? {
        let q = query.lowercased()
        let list = allStudios()
        
        // Check visual art & diffusion keywords
        if q.contains("draw things") || q.contains("stable diffusion") || q.contains("art") || q.contains("painting") || q.contains("generate image") || q.contains("illustration") || q.contains("portrait") || q.contains("mochi") {
            if let s = list.first(where: { $0.id == "visual_art" }) {
                return (s, "Detected Draw Things / visual art diffusion request.")
            }
        }
        
        // Check design specific keywords first (e.g. movie poster)
        if q.contains("poster") || q.contains("logo") || q.contains("typography") || q.contains("graphic") || q.contains("key art") {
            if let s = list.first(where: { $0.id == "design" }) {
                return (s, "Detected visual identity/graphic design workflow request.")
            }
        }
        if q.contains("film") || q.contains("video") || q.contains("render") || q.contains("fcpxml") || q.contains("movie") || q.contains("shot") || q.contains("cinematic") {
            if let s = list.first(where: { $0.id == "creative" }) {
                return (s, "Detected cinematic/film workflow request.")
            }
        }
        if q.contains("music") || q.contains("soundtrack") || q.contains("audio") || q.contains("beat") || q.contains("song") || q.contains("score") {
            if let s = list.first(where: { $0.id == "music" }) {
                return (s, "Detected music composition/soundtrack workflow request.")
            }
        }
        if q.contains("design") || q.contains("brand") {
            if let s = list.first(where: { $0.id == "design" }) {
                return (s, "Detected visual identity/graphic design workflow request.")
            }
        }
        if q.contains("code") || q.contains("app") || q.contains("software") || q.contains("swift") || q.contains("python") || q.contains("build") || q.contains("api") {
            if let s = list.first(where: { $0.id == "software" }) {
                return (s, "Detected software engineering or code workflow request.")
            }
        }
        if q.contains("publish") || q.contains("book") || q.contains("document") || q.contains("report") || q.contains("script") || q.contains("paper") {
            if let s = list.first(where: { $0.id == "publishing" }) {
                return (s, "Detected publishing/editorial workflow request.")
            }
        }
        if q.contains("research") || q.contains("literature") || q.contains("patent") || q.contains("hypothesis") {
            if let s = list.first(where: { $0.id == "research" }) {
                return (s, "Detected scientific research or discovery workflow request.")
            }
        }
        if q.contains("3d") || q.contains("blender") || q.contains("mesh") || q.contains("model") || q.contains("environment") {
            if let s = list.first(where: { $0.id == "3d" }) {
                return (s, "Detected 3D & Worldbuilding workflow request.")
            }
        }
        
        return nil
    }
    
    // MARK: - Registration Defaults
    
    private func registerDefaultStudioInstances() {
        let defaultInstances: [WitnessStudio] = [
            VisualArtDiffusionStudio.shared,
            CreativeFilmStudio.shared,
            MusicSoundtrackStudio.shared,
            DesignIdentityStudio.shared,
            PublishingEditorialStudio.shared,
            Worldbuilding3DStudio.shared
        ]
        for s in defaultInstances {
            self.studioInstances[s.manifest.id] = s
        }
    }

    private func registerDefaultStudios() {
        self.studios = [
            VisualArtDiffusionStudio.shared.manifest,
            StudioManifest(
                id: "creative",
                name: "Creative & Film Studio",
                description: "Autonomous cinematic film production, screenplay generation, shot conforming, neural video generation, and FCPXML synchronization.",
                category: .creative,
                iconName: "film.stack.fill",
                capabilities: [
                    "Screenplay & Shot Lists",
                    "FastMetal-QAD 1.3B Neural Video",
                    "Ken Burns Parallax Compositing",
                    "FCPXML 12.4 Final Cut Pro Export",
                    "4-Layer Soundscape Master Rendering"
                ],
                requiredTools: ["creative_engine_bridge", "ffmpeg", "ffprobe"],
                requiredModels: ["qwen3.5:4b", "FastMetal-QAD-1.3B"],
                supportedInputs: ["Prompt", "Screenplay", "Audio Stems"],
                supportedOutputs: [".mp4", ".fcpxml", ".wav", ".png"],
                status: .ready,
                statusReason: "Witness Creative Engine online (M4 Apple Silicon)"
            ),
            StudioManifest(
                id: "music",
                name: "Music & Soundtrack Studio",
                description: "Binaural soundscape design, musical scoring, ambient composition, stem arrangement and audio mastering.",
                category: .creative,
                iconName: "waveform.badge.magnifyingglass",
                capabilities: [
                    "Cinematic Ambience Synthesizer",
                    "Binaural Rain & Sub-Bass Generator",
                    "Stems & Multitrack WAV Mixer",
                    "Audio Mastering Pipeline"
                ],
                requiredTools: ["ffmpeg", "python3"],
                requiredModels: ["qwen3.5:4b"],
                supportedInputs: ["Score Brief", "WAV/MP3 Audio"],
                supportedOutputs: [".wav (24-bit 48kHz)", ".mp3", ".flac"],
                status: .ready,
                statusReason: "Local CoreAudio & FFmpeg DSP pipeline ready"
            ),
            StudioManifest(
                id: "design",
                name: "Design & Identity Studio",
                description: "Cinematic key art, movie posters, brand identities, typography systems, and visual direction moodboards.",
                category: .creative,
                iconName: "paintpalette.fill",
                capabilities: [
                    "Cinematic Key Art & Posters",
                    "Design System Architecture",
                    "Typography & Color Palettes",
                    "SVG & High-Res Graphics Export"
                ],
                requiredTools: ["python3"],
                requiredModels: ["qwen3.5:4b"],
                supportedInputs: ["Creative Brief", "Visual References"],
                supportedOutputs: [".png", ".svg", ".pdf"],
                status: .ready,
                statusReason: "Local image & design layout pipeline ready"
            ),
            StudioManifest(
                id: "publishing",
                name: "Publishing & Editorial Studio",
                description: "Production bibles, technical dossiers, screenplay formatting, white papers, and Markdown/PDF publication export.",
                category: .creative,
                iconName: "book.pages.fill",
                capabilities: [
                    "Film Production Dossiers",
                    "Fountain/Final Draft Screenplay Sync",
                    "Technical Documentation & Whitepapers",
                    "Markdown & PDF Publication"
                ],
                requiredTools: [],
                requiredModels: ["qwen3.5:4b"],
                supportedInputs: ["Raw Notes", "Project Manifests"],
                supportedOutputs: [".md", ".pdf", ".fountain"],
                status: .ready,
                statusReason: "Native Swift Markdown & PDF engine active"
            ),
            StudioManifest(
                id: "software",
                name: "App & Software Studio",
                description: "Architecture analysis, Swift & Python code generation, repository inspection, and testing harness execution.",
                category: .technical,
                iconName: "chevron.left.forwardslash.chevron.right",
                capabilities: [
                    "Architecture Specification",
                    "Swift & Python Code Generation",
                    "AST & Workspace Inspection",
                    "Automated Test Harness Execution"
                ],
                requiredTools: ["workspace_shell", "ast_search"],
                requiredModels: ["qwen3.5:4b"],
                supportedInputs: ["Task Brief", "Repository Path"],
                supportedOutputs: [".swift", ".py", ".json"],
                status: .ready,
                statusReason: "Integrated with local compiler & shell sandbox"
            ),
            StudioManifest(
                id: "research",
                name: "Research & Invention Studio",
                description: "Deep literature synthesis, hypothesis generation, patent landscaping, and technical concept modeling.",
                category: .research,
                iconName: "atom",
                capabilities: [
                    "Technical Literature Synthesis",
                    "Hypothesis Formulation",
                    "Cross-Discipline Prior Art Mapping",
                    "Structured Research Dossiers"
                ],
                requiredTools: [],
                requiredModels: ["qwen3.5:4b"],
                supportedInputs: ["Research Query", "Source Documents"],
                supportedOutputs: [".md", ".json"],
                status: .ready,
                statusReason: "BM25 memory & knowledge kernel operational"
            ),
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
            ),
            StudioManifest(
                id: "business",
                name: "Business & Venture Studio",
                description: "Commercialization roadmaps, unit economic modeling, venture pitch decks, and operational launch strategy.",
                category: .business,
                iconName: "chart.line.uptrend.xyaxis",
                capabilities: [
                    "Venture Strategy & Monetization",
                    "Unit Economics & TAM Estimation",
                    "Executive Pitch Deck Synthesis",
                    "Go-to-Market Milestones"
                ],
                requiredTools: [],
                requiredModels: ["qwen3.5:4b"],
                supportedInputs: ["Market Query", "Company Profile"],
                supportedOutputs: [".md", ".csv"],
                status: .ready,
                statusReason: "Strategic reasoning kernel ready"
            )
        ]
    }
    
    private func registerDefaultAssets() {
        if let data = try? Data(contentsOf: assetRegistryURL),
           let saved = try? JSONDecoder().decode([UnifiedAsset].self, from: data) {
            self.assets = saved.filter { FileManager.default.fileExists(atPath: $0.filePath) }
            return
        }
        // Assets from Integrated Production Test
        let testAssets = [
            UnifiedAsset(
                name: "THE CHRONO PROTOCOL — Master Film",
                type: .video,
                studioId: "creative",
                projectId: "WITNESS-IPT-2026-001",
                filePath: WitnessPaths.assets.appendingPathComponent("the_chrono_protocol_master.mp4").path,
                fileSizeBytes: 1_266_623,
                metadata: ["Resolution": "1920x1080", "FPS": "24.0", "Aspect": "2.39:1 CinemaScope", "Duration": "60.0s"],
                tags: ["Film", "Master", "Sci-Fi", "Integrated Test"]
            ),
            UnifiedAsset(
                name: "THE CHRONO PROTOCOL — Final Cut Pro Project",
                type: .project,
                studioId: "creative",
                projectId: "WITNESS-IPT-2026-001",
                filePath: WitnessPaths.assets.appendingPathComponent("the_chrono_protocol.fcpxml").path,
                fileSizeBytes: 1_420,
                metadata: ["Format": "FCPXML 1.11", "ConformedDuration": "60.0s"],
                tags: ["Timeline", "FCPXML", "Final Cut Pro"]
            ),
            UnifiedAsset(
                name: "THE CHRONO PROTOCOL — Binaural Soundtrack",
                type: .audio,
                studioId: "music",
                projectId: "WITNESS-IPT-2026-001",
                filePath: WitnessPaths.assets.appendingPathComponent("soundtrack_master.wav").path,
                fileSizeBytes: 8_640_102,
                metadata: ["SampleRate": "48000Hz", "Bits": "24-bit PCM", "Duration": "60.0s"],
                tags: ["Soundtrack", "Binaural", "Score", "Audio"]
            ),
            UnifiedAsset(
                name: "THE CHRONO PROTOCOL — Theatrical Poster Art",
                type: .image,
                studioId: "design",
                projectId: "WITNESS-IPT-2026-001",
                filePath: WitnessPaths.assets.appendingPathComponent("poster_master.svg").path,
                fileSizeBytes: 3_745,
                metadata: ["Dimensions": "1200x1800", "Format": "Vector SVG"],
                tags: ["Key Art", "Poster", "Design", "Typography"]
            ),
            UnifiedAsset(
                name: "THE CHRONO PROTOCOL — Production Dossier",
                type: .document,
                studioId: "publishing",
                projectId: "WITNESS-IPT-2026-001",
                filePath: WitnessPaths.assets.appendingPathComponent("production_dossier.md").path,
                fileSizeBytes: 2_240,
                metadata: ["Format": "Markdown", "Status": "Conformed"],
                tags: ["Dossier", "Documentation", "Screenplay", "Manifest"]
            )
        ]

        self.assets = (testAssets + [
            UnifiedAsset(
                name: "THE LAST SIGNAL — Master Cut",
                type: .video,
                studioId: "creative",
                filePath: WitnessPaths.assets.appendingPathComponent("the_last_signal_master.mp4").path,
                fileSizeBytes: 24_117_248,
                metadata: ["Resolution": "1920x1080", "FPS": "24.0", "Aspect": "2.39:1 CinemaScope", "Duration": "60.5s"],
                tags: ["Film", "Master", "Sci-Fi", "Kampala 2048"]
            ),
            UnifiedAsset(
                name: "THE LAST SIGNAL — Final Cut Pro Project",
                type: .project,
                studioId: "creative",
                filePath: WitnessPaths.assets.appendingPathComponent("the_last_signal.fcpxml").path,
                fileSizeBytes: 5_734,
                metadata: ["Format": "FCPXML 12.4", "Tracks": "Video + 4 Audio Layers"],
                tags: ["FCPXML", "Timeline", "Final Cut Pro"]
            ),
            UnifiedAsset(
                name: "Sub-Bass Atmosphere & Kampala Rain",
                type: .audio,
                studioId: "music",
                filePath: WitnessPaths.assets.appendingPathComponent("rain_ambience.wav").path,
                fileSizeBytes: 12_582_912,
                metadata: ["Channels": "Stereo 48kHz 24-bit", "Duration": "60.5s"],
                tags: ["Soundscape", "Ambience", "Score"]
            ),
            UnifiedAsset(
                name: "THE LAST SIGNAL — Official Theatrical Poster",
                type: .image,
                studioId: "design",
                filePath: WitnessPaths.assets.appendingPathComponent("poster_master.png").path,
                fileSizeBytes: 4_194_304,
                metadata: ["Dimensions": "2048x3072", "ColorSpace": "Display P3"],
                tags: ["Key Art", "Poster", "Typography"]
            ),
            UnifiedAsset(
                name: "THE LAST SIGNAL — Production & Technical Dossier",
                type: .document,
                studioId: "publishing",
                filePath: WitnessPaths.assets.appendingPathComponent("the_last_signal_dossier.md").path,
                fileSizeBytes: 18_432,
                metadata: ["Format": "Markdown", "Words": "2,450"],
                tags: ["Dossier", "Screenplay", "Manifest"]
            )
        ]).filter { FileManager.default.fileExists(atPath: $0.filePath) }
        discoverExistingGeneratedAssets()
        persistAssets()
    }

    private func discoverExistingGeneratedAssets() {
        let roots = [WitnessPaths.assets.appendingPathComponent("Generated", isDirectory: true),
                     WitnessPaths.assets.appendingPathComponent("art", isDirectory: true)]
        let knownPaths = Set(assets.map(\.filePath))
        for root in roots {
            guard let files = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else { continue }
            for url in files where !knownPaths.contains(url.path) {
                let ext = url.pathExtension.lowercased()
                let type: AssetType
                switch ext {
                case "png", "jpg", "jpeg", "webp": type = .image
                case "mp4", "mov", "m4v": type = .video
                case "wav", "mp3", "m4a", "flac": type = .audio
                case "md", "txt", "pdf", "json", "html", "csv": type = .document
                case "swift", "py", "js", "ts", "css": type = .code
                default: continue
                }
                let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                assets.append(UnifiedAsset(name: url.deletingPathExtension().lastPathComponent, type: type,
                                           studioId: "local", filePath: url.path, fileSizeBytes: Int64(bytes),
                                           metadata: ["Imported": "Discovered from Witness assets folder"], tags: ["Local", "Generated"]))
            }
        }
    }
    
    private func registerDefaultProjects() {
        let testProject = StudioProject(
            title: "WITNESS — INTEGRATED PRODUCTION TEST",
            description: "Cross-Studio autonomous demonstration of 60-second sci-fi film production: screenplay by Creative, poster art by Design, binaural soundtrack by Music, 2.39:1 CinemaScope master render by Film Studio, and production dossier by Publishing.",
            activeStudioIds: ["creative", "music", "design", "publishing"],
            status: "Complete",
            assetIds: self.assets.filter { $0.projectId == "WITNESS-IPT-2026-001" }.map { $0.id }
        )

        self.projects = [testProject, 
            StudioProject(
                title: "THE LAST SIGNAL",
                description: "Autonomous cinematic sci-fi film set in near-future Kampala 2048. Multi-Studio production encompassing film rendering, soundscape scoring, theatrical poster art, and production documentation.",
                activeStudioIds: ["creative", "music", "design", "publishing"],
                status: "Complete",
                assetIds: self.assets.map { $0.id }
            ),
            StudioProject(
                title: "Witness Core Evolution",
                description: "In-place application upgrade unifying Witness intelligence into modular production studios with native task management and user control.",
                activeStudioIds: ["software", "research"],
                status: "In Production"
            )
        ]
    }
}
