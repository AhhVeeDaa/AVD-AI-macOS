import Foundation

public enum CreationKind: String, Codable, Sendable {
    case image, video, audio, document
}

public struct CreationPlan: Sendable {
    public let kind: CreationKind
    public let prompt: String
    public let idempotencyKey: String
    public let fileExtension: String

    public init(kind: CreationKind, prompt: String, idempotencyKey: String? = nil) {
        self.kind = kind
        self.prompt = prompt
        let lower = prompt.lowercased()
        let languageExtensions: [(String, String)] = [
            ("python", "py"), ("swift", "swift"), ("typescript", "ts"), ("javascript", "js"),
            ("website", "html"), ("webpage", "html"), ("html", "html"), ("css", "css"), ("json", "json"), ("csv", "csv"),
            ("bash", "sh"), ("shell script", "sh"), ("rust", "rs"), ("golang", "go"), ("java", "java")
        ]
        let dataExtension = [("json", "json"), ("csv", "csv")].first(where: { lower.contains($0.0) })?.1
        let sourceRequested = ["code", "script", "program", "source file", "function", "class", "website", "webpage"]
            .contains(where: { lower.contains($0) })
        let sourceExtension = sourceRequested ? languageExtensions.first(where: { lower.contains($0.0) })?.1 ?? "txt" : nil
        self.fileExtension = kind == .document ? (dataExtension ?? sourceExtension ?? "md") : ""
        let normalized = prompt.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let source = "\(kind.rawValue):\(normalized)"
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in source.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        self.idempotencyKey = idempotencyKey ?? String(format: "%016llx", hash)
    }
}

/// Deliberately recognizes only direct creation requests. Questions and general
/// discussion continue through the normal conversational model path.
public enum CreationPlanner {
    public static func plan(for prompt: String, idempotencyKey: String? = nil) -> CreationPlan? {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        guard !text.isEmpty, !isExplanatoryQuestion(lower), hasCreationVerb(lower) else { return nil }

        let kind: CreationKind
        if containsAny(lower, ["video", "film", "movie", "mp4", "clip", "short film", "short video", "youtube short"]) {
            kind = .video
        } else if containsAny(lower, ["soundscape", "ambient", "audio", "music", "soundtrack", "wav"]) {
            kind = .audio
        } else if containsAny(lower, ["image", "picture", "drawing", "painting", "artwork", "illustration", "poster", "key art", "logo", "wallpaper", "thumbnail", "graphic"]) {
            kind = .image
        } else if containsAny(lower, ["document", "report", "markdown", "readme", "proposal", "script", "code", "file", "brief", "dossier", "whitepaper", "white paper", "website", "webpage"]) ||
                    lower.hasPrefix("write ") || lower.hasPrefix("draft ") {
            kind = .document
        } else {
            return nil
        }
        return CreationPlan(kind: kind, prompt: text, idempotencyKey: idempotencyKey)
    }

    private static func isExplanatoryQuestion(_ text: String) -> Bool {
        ["how do i ", "how can i ", "how does ", "what is ", "why does ", "why is ", "explain ", "teach me "]
            .contains { text.hasPrefix($0) }
    }

    private static func hasCreationVerb(_ text: String) -> Bool {
        let direct = ["create ", "make ", "generate ", "draw ", "render ", "produce ", "compose ", "build ", "write ", "draft ", "design ", "export "]
        if direct.contains(where: { text.hasPrefix($0) }) { return true }
        return ["can you create ", "can you make ", "can you generate ", "can you write ",
                "could you create ", "could you make ", "could you generate ", "could you write ",
                "please create ", "please make ", "please generate ", "please write "]
            .contains(where: { text.hasPrefix($0) })
    }

    private static func containsAny(_ text: String, _ terms: [String]) -> Bool {
        terms.contains { text.range(of: "\\b" + NSRegularExpression.escapedPattern(for: $0) + "\\b", options: .regularExpression) != nil }
    }
}
