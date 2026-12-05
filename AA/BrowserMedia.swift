// BrowserMedia.swift
// Singularity-specific (PLAN.md §42): media playing in a notch browser tab.
// WKWebView in a third-party app does not publish to macOS Now Playing, so
// Singularity reads the page itself and merges it with the system's media.
// Foundation only: also compiled into SingularityHooksTest.

import Foundation

enum BrowserMedia {
    /// bundleId of a NowPlayingInfo that comes from a notch browser tab.
    static let bundleId = "singularity.notch-browser"

    /// Reads the page's media: navigator.mediaSession.metadata first, the page
    /// title as a fallback, and the first <video>/<audio> element.
    static let pageScript = """
    (() => {
      const m = document.querySelector('video, audio');
      const md = navigator.mediaSession && navigator.mediaSession.metadata;
      let art = '';
      if (md && md.artwork && md.artwork.length) { art = md.artwork[md.artwork.length - 1].src || ''; }
      return JSON.stringify({
        hasMedia: !!m,
        title: (md && md.title) || document.title || '',
        artist: (md && md.artist) || location.hostname || '',
        album: (md && md.album) || '',
        duration: (m && isFinite(m.duration)) ? m.duration : 0,
        currentTime: m ? m.currentTime : 0,
        paused: m ? m.paused : true,
        artwork: art
      });
    })()
    """

    /// Plays or pauses the page's first media element.
    static let toggleScript = "(() => { const m = document.querySelector('video, audio'); if (!m) return false; if (m.paused) { m.play(); } else { m.pause(); } return true; })()"

    /// The page script's JSON → NowPlayingInfo (bundleId = BrowserMedia.bundleId,
    /// elapsed = currentTime, timestamp = now, isPlaying = !paused). nil when the
    /// JSON is malformed, hasMedia is false, or the title is empty.
    static func parse(json: String, now: Date = Date()) -> NowPlayingInfo? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (object["hasMedia"] as? Bool) == true,
              let title = object["title"] as? String, !title.isEmpty else { return nil }
        var info = NowPlayingInfo()
        info.bundleId = bundleId
        info.title = title
        info.artist = object["artist"] as? String ?? ""
        info.album = object["album"] as? String ?? ""
        info.duration = (object["duration"] as? NSNumber)?.doubleValue ?? 0
        info.elapsed = (object["currentTime"] as? NSNumber)?.doubleValue ?? 0
        info.timestamp = now
        info.isPlaying = !((object["paused"] as? Bool) ?? true)
        return info
    }

    /// The artwork URL in the page script's JSON, or nil.
    static func artworkURL(json: String) -> URL? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["artwork"] as? String, !text.isEmpty else { return nil }
        return URL(string: text)
    }

    /// What the media item shows: a playing item wins; both playing → the
    /// browser (it is in the notch); neither playing → the browser item if
    /// there is one (the user just paused it), else the system's.
    static func pick(system: NowPlayingInfo?, browser: NowPlayingInfo?) -> NowPlayingInfo? {
        if let browser, browser.isPlaying { return browser }
        if let system, system.isPlaying { return system }
        return browser ?? system
    }
}
