// BrowserAddress.swift
// Singularity-specific: turns what the user types into the browser tab's
// address field into a URL — a web address when it looks like one,
// otherwise a Google search (PLAN.md §7b). Only http(s) pages load
// directly; anything else typed (file:, javascript:, …) is searched.
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

enum BrowserAddress {
    static let startPage = URL(string: "https://www.google.com/")!

    static func resolve(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let url = URL(string: text), let scheme = url.scheme?.lowercased() {
            if ["http", "https"].contains(scheme), url.host != nil { return url }
            if text.lowercased() == "about:blank" { return url }
        }
        if !text.contains(" "), looksLikeHost(text),
           let url = URL(string: (isLocal(text) ? "http://" : "https://") + text), url.host != nil {
            return url
        }
        return search(text)
    }

    static func search(_ query: String) -> URL {
        var components = URLComponents(string: "https://www.google.com/search")!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        return components.url!
    }

    /// "example.com", "docs.swift.org/x", "localhost:3000", "192.168.1.5".
    private static func looksLikeHost(_ text: String) -> Bool {
        let host = String(text.split(separator: "/", maxSplits: 1).first ?? "")
            .split(separator: ":").first.map(String.init) ?? ""
        if host.lowercased() == "localhost" { return true }
        let labels = host.split(separator: ".")
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }) else { return false }
        return host.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "." || $0 == "-" }
    }

    private static func isLocal(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.hasPrefix("localhost") || lower.hasPrefix("127.") || lower.hasPrefix("192.168.")
            || lower.hasPrefix("10.") || lower.contains(".local")
    }
}
