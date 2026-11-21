// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

// MARK: - Domain Types

public struct WebPage: Sendable {
    public let url: URL
    public let title: String
    public let textContent: String
    public let links: [URL]
    public let fetchedAt: Date
    public let statusCode: Int

    public init(url: URL, title: String, textContent: String, links: [URL], fetchedAt: Date, statusCode: Int) {
        self.url = url
        self.title = title
        self.textContent = textContent
        self.links = links
        self.fetchedAt = fetchedAt
        self.statusCode = statusCode
    }
}

public enum WebResearchError: Error, Sendable {
    case networkUnavailable
    case timeout
    case oversized
    case requiresAuth(Int)
    case fetchFailed(Int, String)
    case invalidURL

    public var localizedDescription: String {
        switch self {
        case .networkUnavailable:    return "Network unavailable — cannot reach the requested URL."
        case .timeout:               return "Request timed out."
        case .oversized:             return "Response body too large (> 5 MB)."
        case .requiresAuth(let c):   return "Authentication required (HTTP \(c))."
        case .fetchFailed(let c, let m): return "HTTP \(c): \(m)"
        case .invalidURL:            return "The provided URL string is invalid."
        }
    }
}

// MARK: - Service

public final class WebResearchService: @unchecked Sendable {
    public static let shared = WebResearchService()

    private let maxBodyBytes = 5 * 1024 * 1024  // 5 MB safety cap

    public init() {}

    // MARK: - Fetch

    public func fetchPage(url: URL, timeoutSeconds: Double = 15.0) async -> Result<WebPage, WebResearchError> {
        guard url.scheme == "http" || url.scheme == "https" else {
            return .failure(.invalidURL)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = timeoutSeconds
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15 WitnessAI/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")

        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.timeoutIntervalForRequest = timeoutSeconds
        sessionConfig.timeoutIntervalForResource = timeoutSeconds + 5.0
        let session = URLSession(configuration: sessionConfig)

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                return .failure(.fetchFailed(0, "Non-HTTP response received"))
            }

            let statusCode = httpResponse.statusCode

            if statusCode == 401 || statusCode == 403 {
                return .failure(.requiresAuth(statusCode))
            }

            guard (200..<400).contains(statusCode) else {
                let phrase = HTTPURLResponse.localizedString(forStatusCode: statusCode)
                return .failure(.fetchFailed(statusCode, phrase))
            }

            if data.count > maxBodyBytes {
                return .failure(.oversized)
            }

            // Determine charset from Content-Type header
            let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type") ?? ""
            let encoding: String.Encoding
            if contentType.lowercased().contains("utf-8") {
                encoding = .utf8
            } else if contentType.lowercased().contains("iso-8859-1") {
                encoding = .isoLatin1
            } else {
                encoding = .utf8
            }

            let htmlString = String(data: data, encoding: encoding)
                          ?? String(data: data, encoding: .isoLatin1)
                          ?? ""

            let title = extractTitle(from: htmlString)
            let textContent = extractText(from: htmlString)
            let links = extractLinks(from: htmlString, baseURL: url)

            let page = WebPage(
                url: url,
                title: title,
                textContent: textContent,
                links: links,
                fetchedAt: Date(),
                statusCode: statusCode
            )
            return .success(page)

        } catch let urlError as URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .dnsLookupFailed:
                return .failure(.networkUnavailable)
            case .timedOut:
                return .failure(.timeout)
            default:
                return .failure(.fetchFailed(urlError.code.rawValue, urlError.localizedDescription))
            }
        } catch {
            return .failure(.fetchFailed(-1, error.localizedDescription))
        }
    }

    // MARK: - HTML Processing

    /// Strip HTML tags and decode common entities; returns clean plain text.
    public func extractText(from html: String) -> String {
        var text = html

        // Remove <head>...</head> entirely
        text = removeTagBlock("head", from: text)
        // Remove <script>...</script> and <style>...</style> blocks
        text = removeTagBlock("script", from: text)
        text = removeTagBlock("style", from: text)
        text = removeTagBlock("noscript", from: text)
        text = removeTagBlock("nav", from: text)
        text = removeTagBlock("footer", from: text)

        // Replace block-level tags with newlines for readability
        let blockTags = ["</p>", "</div>", "</li>", "</h1>", "</h2>", "</h3>",
                         "</h4>", "</h5>", "</h6>", "<br>", "<br/>", "<br />",
                         "</tr>", "</td>", "</th>"]
        for tag in blockTags {
            text = text.replacingOccurrences(of: tag, with: "\n", options: .caseInsensitive)
        }

        // Strip all remaining HTML tags
        text = stripHTMLTags(from: text)

        // Decode common HTML entities
        text = decodeHTMLEntities(text)

        // Collapse excess whitespace
        let lines = text.components(separatedBy: "\n")
        let cleaned = lines
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        text = cleaned.joined(separator: "\n")

        // Collapse 3+ consecutive blank lines
        while text.contains("\n\n\n") {
            text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n")
        }

        return text
    }

    private func extractTitle(from html: String) -> String {
        let lower = html.lowercased()
        guard let startRange = lower.range(of: "<title"),
              let tagEnd = lower.range(of: ">", range: startRange.upperBound..<lower.endIndex),
              let closeRange = lower.range(of: "</title>", range: tagEnd.upperBound..<lower.endIndex)
        else { return "" }

        let titleSlice = html[tagEnd.upperBound..<closeRange.lowerBound]
        return decodeHTMLEntities(String(titleSlice)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractLinks(from html: String, baseURL: URL) -> [URL] {
        var urls: [URL] = []
        var searchRange = html.startIndex..<html.endIndex
        let lower = html.lowercased()

        while let hrefRange = lower.range(of: "href=\"", range: searchRange) {
            let valueStart = hrefRange.upperBound
            guard let closeQuote = html.range(of: "\"", range: valueStart..<html.endIndex) else {
                searchRange = hrefRange.upperBound..<html.endIndex
                continue
            }
            let href = String(html[valueStart..<closeQuote.lowerBound])
            searchRange = closeQuote.upperBound..<html.endIndex

            // Resolve relative URLs
            if let absolute = URL(string: href, relativeTo: baseURL)?.absoluteURL,
               absolute.scheme == "http" || absolute.scheme == "https" {
                urls.append(absolute)
            }
            if urls.count >= 50 { break }  // cap at 50 links
        }
        return urls
    }

    // MARK: - Helpers

    private func removeTagBlock(_ tag: String, from html: String) -> String {
        var result = html
        let open = "<\(tag)"
        let close = "</\(tag)>"
        let lowerResult = result.lowercased()
        var searchStart = lowerResult.startIndex
        var lower = lowerResult

        while let openRange = lower.range(of: open.lowercased(), range: searchStart..<lower.endIndex) {
            if let closeRange = lower.range(of: close.lowercased(), range: openRange.lowerBound..<lower.endIndex) {
                // Map ranges back to result (same indices since only content changes)
                result.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
                lower = result.lowercased()
                searchStart = openRange.lowerBound
            } else {
                break
            }
        }
        return result
    }

    private func stripHTMLTags(from text: String) -> String {
        var result = ""
        var inTag = false
        for ch in text {
            if ch == "<" { inTag = true; continue }
            if ch == ">" { inTag = false; continue }
            if !inTag { result.append(ch) }
        }
        return result
    }

    private func decodeHTMLEntities(_ text: String) -> String {
        var result = text
        let entities: [(String, String)] = [
            ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
            ("&nbsp;", " "), ("&ndash;", "–"), ("&mdash;", "—"),
            ("&laquo;", "«"), ("&raquo;", "»"), ("&copy;", "©"),
            ("&reg;", "®"), ("&trade;", "™"), ("&hellip;", "…"),
            ("&rsquo;", "\u{2019}"), ("&lsquo;", "\u{2018}"), ("&rdquo;", "\u{201D}"),
            ("&ldquo;", "\u{201C}"), ("&eacute;", "é"), ("&egrave;", "è"),
            ("&ecirc;", "ê"), ("&agrave;", "à"), ("&aacute;", "á"),
        ]
        for (entity, char) in entities {
            result = result.replacingOccurrences(of: entity, with: char, options: .caseInsensitive)
        }
        // Numeric entities &#NNN; and &#xHHH;
        // Simple pass for most common ones (space, dash, etc.)
        result = result.replacingOccurrences(of: "&#160;", with: " ")
        result = result.replacingOccurrences(of: "&#8211;", with: "–")
        result = result.replacingOccurrences(of: "&#8212;", with: "—")
        return result
    }
}
