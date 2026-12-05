// TranscriptTail.swift
// Singularity-specific: pull the last assistant message out of a Claude
// transcript JSONL (video-parity plan task F) — Stop/SessionEnd hook
// payloads carry `transcript_path`, and the tail's assistant text is
// the done-card summary. Foundation-only: also compiled into
// SingularityHooksTest.

import Foundation

enum TranscriptTail {
    /// Read the final assistant text from a transcript JSONL, scanning
    /// only the last `maxBytes` so huge transcripts stay cheap.
    static func lastAssistantText(path: String, maxBytes: Int = 131_072) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }

        let size = (try? handle.seekToEnd()) ?? 0
        let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: start)
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return nil }

        for line in data.split(separator: UInt8(ascii: "\n")).reversed() {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  object["type"] as? String == "assistant",
                  let message = object["message"] as? [String: Any],
                  let content = message["content"] as? [[String: Any]] else { continue }
            let texts = content.compactMap { block -> String? in
                guard block["type"] as? String == "text" else { return nil }
                return block["text"] as? String
            }
            let joined = texts.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                return String(joined.prefix(280))
            }
        }
        return nil
    }
}
