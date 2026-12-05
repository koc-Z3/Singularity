// TerminalTab.swift
// Singularity-specific: exact-tab jump for terminal apps (PLAN.md §6a).
// - ProcessTTY: the controlling terminal of the agent behind a hook. Hooks
//   run with piped stdio, so the bridge walks up its parent processes to
//   the first one that has a terminal.
// - TerminalTabScript: the AppleScript that selects the tab with that
//   terminal in Terminal.app or iTerm2.
// Foundation-only: compiled into the bridge, the app and the tests.

import Foundation

enum ProcessTTY {
    /// The /dev/ttysNNN path of `pid` or its nearest ancestor with a
    /// controlling terminal; nil when none has one (a GUI-launched agent).
    static func controllingTTY(startingAt pid: pid_t = getppid(), maxDepth: Int = 16) -> String? {
        var current = pid
        for _ in 0..<maxDepth {
            guard current > 1, let info = processInfo(current) else { return nil }
            let device = info.kp_eproc.e_tdev
            if device != -1, let raw = devname(device, S_IFCHR) {
                let name = String(cString: raw)
                if !name.isEmpty, name != "??" { return "/dev/" + name }
            }
            current = info.kp_eproc.e_ppid
        }
        return nil
    }

    private static func processInfo(_ pid: pid_t) -> kinfo_proc? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info
    }
}

enum TerminalTabScript {
    static let terminalBundleId = "com.apple.Terminal"
    static let iTermBundleId = "com.googlecode.iterm2"

    /// Only plain pty device paths go into a script, so a hook payload
    /// can't inject AppleScript.
    static func isValidTTY(_ tty: String) -> Bool {
        tty.range(of: #"^/dev/ttys?[0-9]+$"#, options: .regularExpression) != nil
    }

    /// Script that brings forward the tab whose tty matches and returns
    /// "ok", or returns "notfound". Nil for other apps or a bad tty.
    static func source(bundleId: String, tty: String) -> String? {
        guard isValidTTY(tty) else { return nil }
        switch bundleId {
        case terminalBundleId:
            return """
            tell application id "\(terminalBundleId)"
              repeat with w in windows
                repeat with t in tabs of w
                  if tty of t is "\(tty)" then
                    set selected of t to true
                    set index of w to 1
                    activate
                    return "ok"
                  end if
                end repeat
              end repeat
            end tell
            return "notfound"
            """
        case iTermBundleId:
            return """
            tell application id "\(iTermBundleId)"
              repeat with w in windows
                repeat with t in tabs of w
                  repeat with s in sessions of t
                    if tty of s is "\(tty)" then
                      select w
                      select t
                      select s
                      activate
                      return "ok"
                    end if
                  end repeat
                end repeat
              end repeat
            end tell
            return "notfound"
            """
        default:
            return nil
        }
    }
}
