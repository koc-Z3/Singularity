import AppKit
import SwiftTerm

// Smoke tests for the SwiftTerm primitives the app builds on.
//
// Part 1 (original): spawn a shell via LocalProcess (Notchy's approach),
// send a few commands, let it exit.  The terminal UI is owned by
// `HermesTerminalView` in production; this exercises the same primitives
// without SwiftUI.
//
// Part 2: verify the two assumptions behind `TerminalManager`'s shell
// teardown (BUG_SWEEP_PLAN bug 1):
//   a. the internal `LocalProcess` of a `LocalProcessTerminalView` is
//      reachable via Mirror (SwiftTerm keeps it non-public; the app
//      pins SwiftTerm to 1.13.0 so the property name is stable), and
//   b. SIGHUP actually kills an interactive login zsh — SIGTERM does
//      not; interactive shells ignore it.
// Exits nonzero on failure so scripts can gate on it.

func localProcess(of terminal: LocalProcessTerminalView) -> LocalProcess? {
    var mirror: Mirror? = Mirror(reflecting: terminal)
    while let current = mirror {
        if let child = current.children.first(where: { $0.label == "process" }) {
            return child.value as? LocalProcess
        }
        mirror = current.superclassMirror
    }
    return nil
}

func pumpRunLoop(seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

/// true once the pid no longer exists as a live (non-zombie) child.
func childHasExited(_ pid: pid_t) -> Bool {
    var status: Int32 = 0
    let result = waitpid(pid, &status, WNOHANG)
    if result == pid { return true }                      // we reaped it
    if result == -1 && errno == ECHILD { return true }    // already reaped
    return false
}

var failures = 0

// MARK: - Part 1: echo smoke test

let logPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "\(NSHomeDirectory())/.singularity-app/test.log"

let parentDir = (logPath as NSString).deletingLastPathComponent
try? FileManager.default.createDirectory(
    atPath: parentDir,
    withIntermediateDirectories: true
)

let terminal = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 720, height: 460))
terminal.startProcess(
    executable: "/bin/sh",
    args: ["-i"],
    environment: ["TERM=dumb", "PATH=/usr/bin:/bin"],
    execName: nil
)

terminal.send(txt: "echo hello from local process terminal view\n")
pumpRunLoop(seconds: 0.5)
terminal.send(txt: "whoami\n")
pumpRunLoop(seconds: 0.5)
terminal.send(txt: "exit 0\n")
pumpRunLoop(seconds: 1.0)
print("part 1 done; log path: \(logPath)")

// MARK: - Part 2: Mirror + SIGHUP teardown check

let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
let killTerm = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 720, height: 460))
killTerm.startProcess(
    executable: shell,
    args: ["--login"],
    environment: ["TERM=xterm-256color", "PATH=/usr/bin:/bin"],
    execName: "-" + (shell as NSString).lastPathComponent
)
pumpRunLoop(seconds: 0.5)

if let process = localProcess(of: killTerm) {
    let pid = process.shellPid
    if pid > 0 {
        print("part 2: shell pid \(pid) (\(shell))")

        // Informational: interactive shells ignore SIGTERM (why the app
        // uses SIGHUP). Not a failure either way.
        kill(pid, SIGTERM)
        pumpRunLoop(seconds: 1.0)
        let survivedTERM = !childHasExited(pid)
        print("part 2: after SIGTERM → \(survivedTERM ? "still alive (expected for interactive zsh)" : "exited")")

        if survivedTERM {
            kill(pid, SIGHUP)
            var exited = false
            for _ in 0..<30 {
                pumpRunLoop(seconds: 0.1)
                if childHasExited(pid) {
                    exited = true
                    break
                }
            }
            if exited {
                print("part 2: PASS — shell exited after SIGHUP")
            } else {
                print("part 2: FAIL — shell survived SIGHUP")
                failures += 1
            }
        } else {
            print("part 2: PASS — shell already gone after SIGTERM")
        }
    } else {
        print("part 2: FAIL — shellPid not set after startProcess")
        failures += 1
    }
} else {
    print("part 2: FAIL — Mirror could not find LocalProcess ('process' property)")
    failures += 1
}

// MARK: - Part 3: scrollback depth check
//
// SwiftTerm's default scrollback is 500 lines; TerminalManager bumps it
// to 10k via changeScrollback. Feed 1500 lines into a control terminal
// (default) and a fixed terminal (10k) and compare how much history the
// buffer actually retains (yDisp tracks the bottom == scrollback used).

func fedHistoryDepth(scrollback: Int?) -> Int {
    let view = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 720, height: 460))
    if let scrollback {
        view.getTerminal().changeScrollback(scrollback)
    }
    for line in 1...1_500 {
        view.getTerminal().feed(text: "line \(line)\r\n")
    }
    return view.getTerminal().buffer.yDisp
}

let controlDepth = fedHistoryDepth(scrollback: nil)
let fixedDepth = fedHistoryDepth(scrollback: 10_000)
print("part 3: history depth default=\(controlDepth) with-10k=\(fixedDepth)")
if controlDepth <= 500, fixedDepth > 1_000 {
    print("part 3: PASS — 10k scrollback retains full history (default prunes at \(controlDepth))")
} else {
    print("part 3: FAIL — expected default ≤500 and fixed >1000")
    failures += 1
}

exit(failures == 0 ? 0 : 1)
