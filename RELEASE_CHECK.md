# Singularity — pre-release check (sprint report, 2026-11-28)

**Sprint goal:** decide whether Singularity is ready to be made public — does it run on other Macs,
which edge cases break it, and is the repository safe to publish.
**Build under test:** commit `a3a665a` (branch `claude/mac-notch-terminal-progress-90b47e`),
Debug and Release, on a MacBook Pro 16" (Apple Silicon, macOS 26) with a 27" external display.

**Verdict (after §39): ready, not notarised (signed with the free Apple Development certificate).** See "Fix status" below. First verdict: not yet — three release blockers (D1 Intel build, D2 debug auto-approver, D10 empty README)
and a signing/notarisation decision (D11). Everything else works; the fixes are small. They are
planned as PLAN.md §39 (awaiting approval).

## Sprint backlog (test stories) and results

| # | Story (as a … I want …) | Level | Acceptance criteria | Result |
|---|---|---|---|---|
| S1 | As an Intel Mac user I want the app to run | System | Release build contains x86_64 in every binary | **Fail (D1)** — DMG build is arm64 only; a universal build compiles and every binary has x86_64 + arm64 |
| S2 | As a maintainer I want the logic proven | Unit | All checks pass; coverage measured | **Pass** — 527/527 (Debug, arm64); 85 % of lines / 77 % of regions in the logic files |
| S3 | As an Intel user I want the logic to behave the same | Unit (system) | Suite built for x86_64 passes under Rosetta | **Pass** — 527/527, optimised Release build |
| S4 | As any user I want no crashes, injection or leaks | White box | No reachable traps, no shell/AppleScript injection, no secrets in logs | **Pass** with notes (private MediaRemote, see Risks) |
| S5 | As a security-minded user I want agents never auto-approved behind my back | White box | No hidden allow path | **Fail (D2)** |
| S6 | As a user on any Mac I want the notch to fit my screen | Unit (matrix) | Closed notch fits the menu bar on 21 screen setups; open notch fits | **Pass** with D4, D5 |
| S7 | As an agent user I never want my agent to hang because of Singularity | Grey box | Bridge returns fast in every case; app not running → no wait | **Fail (D6)** for requests the app can't show; all other cases pass |
| S8 | As a power user I want it stable under load | Grey box | 10 simultaneous decisions; app responsive | **Pass** — AX query 0.12 s with 10 waiting; nothing left behind |
| S9 | As a laptop user I want low idle cost | System | Idle CPU of the shipped build < 2 % | **Pass** — Release 0.2–0.4 % idle (Debug build ~40 %); footprint 164 MB |
| S10 | As a new user I want a clean first run | Black box | Fresh settings: launches, sensible defaults, Settings works | **Pass** with D8 (no Accessibility guidance) |
| S11 | As the owner I want nothing private published | Publish | No secrets / personal data in the repo or its history | **Pass** for secrets; **notes** D9, D12 |
| S12 | As a downloader I want to install and understand it | Publish | README covers install, requirements, permissions, uninstall | **Fail (D10)** — README.md is empty |

## How each level was tested

- **Unit (white box inside):** the headless `SingularityHooksTest` suite (527 checks) built with LLVM coverage
  (`-profile-generate -profile-coverage-mapping`) and run; per-file coverage from `llvm-cov`. Lowest:
  plugin runtime / network host (timeouts, error paths), battery / calendar monitors (IOKit/EventKit).
  The same suite compiled for x86_64 (Release) and run under Rosetta.
- **White box (code review):** searched all app sources for traps (`fatalError`, `try!`, forced casts),
  hard-coded paths, private APIs, scripts built from outside input, and secrets in logs.
  Found: only `init(coder:)` stubs and constant URLs (safe); the agent `tty` is checked by a strict
  `/dev/tty…` pattern before it reaches AppleScript (with an injection test); env lookups use a fixed
  whitelist; no Claude/OpenAI/GitHub keys, JWTs, bearer tokens or refresh tokens in `app.log` or
  `plugin.log`; the hook installer refuses to overwrite an unparseable `settings.json` and writes only on
  change. Found D2, D3.
- **Device matrix (unit):** `ClosedNotchFit`, `ScreenChoice` and `TopBarLayout` driven with 21 screen
  setups — MacBook Air 13"/15", MacBook Pro 14"/16" (default, "More Space", "Larger Text"), camera Mac
  with auto-hidden menu bar, notch-less Intel MacBooks (1440×900, 1280×800), iMac 24", Studio Display,
  4K at 1080p, a 1366×768 monitor, an external with auto-hidden menu bar — with and without an Apple
  Silicon reference notch. Closed sizes 139–236 pt × 24–41 pt, always inside the menu bar; top-bar room
  107–191 pt per side at the default 640 pt. Found D4, D5.
- **Grey box (bridge protocol):** the real `singularity-bridge` fed fire-and-forget events, malformed JSON,
  empty input, Unicode/emoji and a 3 MB payload (all 0.02–0.42 s, no output), a request without
  `session_id` and a malformed request (**hang** → D6), the app not running (0.02 s, no output — agent
  asks itself), and 10 simultaneous requests (responsive, cleaned up).
- **Black box (fresh install):** all Singularity settings and the five agent configs it edits backed up;
  settings cleared; Release build launched as a new user: no errors, ⌘O shortcut, closed notch 189×32,
  battery on, browser / calendar / weather / AI usage off, Settings opens; agent configs unchanged
  (hooks already present). Everything restored and verified identical (36 keys). Found D8.
- **System:** Release build (`scripts/build-dmg.sh` settings) — architectures, minimum macOS (14.0),
  size (11 MB), embedded framework, warnings; idle CPU and memory of the Release build.
- **Publish hygiene:** all 225 commits scanned for keys/tokens/private keys/credential files; tracked
  files scanned for personal data; licence and README checked.

## Defects (severity → fix)

| ID | Severity | Defect | Proposed fix (PLAN.md §39) |
|---|---|---|---|
| D1 | **Blocker** | `scripts/build-dmg.sh` produces an **arm64-only** app — won't launch on Intel Macs (macOS 14 still supports 2018–2020 Intel Macs). `xcodebuild` without a destination builds only this Mac's architecture. | Add `-destination 'generic/platform=macOS'` (universal build verified to compile; unit suite passes as x86_64). Add an `lipo` check to the script. |
| D2 | **Blocker (security)** | A debug auto-approver ships: `defaults write io.github.koc-z3.singularity debugAutoApproveHooks -bool true` (any process running as the user can do this) makes Singularity **silently allow every agent permission request**. | Compile it only in Debug (`#if DEBUG`) or remove it. |
| D10 | **Blocker** | `README.md` is empty. | Write it: what it is, requirements (macOS 14+, Apple Silicon or Intel), install (unsigned: Open Anyway), permissions and why, what it changes in agent configs, privacy (network calls), uninstall, licence and credits. |
| D11 | High (decision) | Unsigned, not notarised: Gatekeeper blocks first launch; with ad-hoc signing every update resets Accessibility / Calendar / Location permissions and Keychain "Always Allow". | Developer ID signing + notarisation (needs an active Apple Developer membership; the current certificate expired), or document the workaround in the README. |
| D3 | Medium (trust) | Hooks are written into Claude Code, Codex, OpenCode, OpenClaw and Hermes configs at every launch without asking (Claude's even when Claude Code isn't installed — it creates `~/.claude/settings.json`); there is no way in the app to remove them. | First-run consent, a "Remove Singularity hooks" button in Settings (uninstall functions already exist), README uninstall steps. |
| D6 | Medium | A decision request Singularity can't show (no `session_id`, malformed) is held until the hook's 24 h timeout — the agent hangs. | Release (no decision) any response request that doesn't become a visible pending decision. |
| D8 | Medium | No Accessibility permission check: on a new Mac the ⌘O shortcut silently does nothing; no prompt, no retry after granting. | Check `AXIsProcessTrusted` at launch, explain once, link to System Settings, retry when granted; show the state in Settings. |
| D4 | Medium | Open-notch size isn't capped to the screen (settings allow 2000×1200); a big setting on a small display (1366×768, "Larger Text") runs off-screen. | Cap the open size to the current screen's visible area. |
| D9 | Low | Apple Developer Team ID and "Apple Development" identity are in `project.yml` (and `project.pbxproj`). Not a secret, but ties the repo to the account and breaks builds for others with signing on. | Remove from `project.yml`; document `CODE_SIGNING_ALLOWED=NO` or "use your own team". |
| D5 | Low | Camera-notch Mac with an auto-hidden menu bar: closed pill drops to 24 pt, shorter than the 32 pt camera housing. | On camera screens use the camera height when the menu bar is hidden. |
| D12 | Low | Personal data in docs: the owner's name (111× in PLAN.md and in other plan files), local home-folder paths in THIRD_PARTY_LICENSES.md and plan docs. | Decide whether plan docs go public; replace local paths with "vendored copy". |
| D13 | Low | Asset catalog warning: AccentColor references the iOS-only `systemBackgroundColor`. | Use a macOS colour. |

## Risks (not defects)

- **Private framework:** "Now playing" uses MediaRemote through mediaremote-adapter (same approach as
  Boring Notch); a future macOS could block it — Music/Spotify then fall back to AppleScript.
- **ccusage downloads and runs an npm package** (`ccusage@20.0.2` via bunx/npx) for the cost lines,
  default on. Disclose it; consider default off for new users.
- **Agents wait while a decision is pending** (up to the hook's 24 h). With D6 fixed and "Ignore" this is
  the user's choice, but an optional "hand back after N minutes" would be safer for unattended agents.
- **Not covered here:** the app's UI on real Intel hardware (only the logic ran, under Rosetta), runtime on
  macOS 14 and 15 (built for 14.0; tested on 26 only — a UTM VM run is recommended), a Mac without
  Accessibility permission (code-reviewed only), Macs without a battery (code-reviewed: the item hides).

## Fix status (PLAN.md §39, 2026-11-28)

| ID | Status | Verified by |
|---|---|---|
| D1 | ✅ Fixed — `build-dmg.sh` builds arm64 + x86_64 and stops if any binary is not universal | DMG built; `lipo` on app, bridge and framework: `x86_64 arm64` |
| D2 | ✅ Fixed — the auto-approver exists only in Debug builds; the script stops if its key is in the Release binary | `strings` on the Release binary: 0 matches |
| D3 | ✅ Fixed — hooks only after **Add Hooks** (asked once at first launch; older installs keep theirs), only for installed agents; **Settings → Agents → Remove Hooks / Add Hooks** | 15 unit checks (fail when broken on purpose); live: first-run question, Not Now, Remove, Add — agent configs identical to the backup |
| D4 | ✅ Fixed — the open notch is capped to the smallest screen | 5 unit checks |
| D5 | ✅ Fixed — camera screens with a hidden menu bar keep the camera height | 3 unit checks |
| D6 | ✅ Fixed — a request that can't be shown is released at once | 4 unit checks; live: no `session_id` / empty `session_id` → 0.05 s, no output; a normal request is still held |
| D8 | ✅ Fixed — at launch Singularity checks Accessibility, asks the system once, checks every 2 s and starts the shortcut as soon as it is given (no relaunch); Settings → Shortcut Keys shows the state with **Open System Settings** | 8 unit checks (fail when broken on purpose); live on this Mac: permission given → the shortcut's event tap exists and is enabled; the "not given" path is tested in fresh VMs |
| D9 | ✅ Fixed — no Team ID or signing identity in `project.yml` / `project.pbxproj`; ad-hoc by default | `git grep` |
| D10 | ✅ Fixed — `README.md` (ASD-STE100 style) | STE lint: 0 hard findings |
| D11 | ✅ Decided again (owner, 5 Dec 2026: "do not leak any personal information") — ad-hoc signature by default; a certificate only with `SINGULARITY_SIGN_IDENTITY`. Not notarised; README documents Open Anyway and that permissions must be given again after an update. (Before: the free Apple Development certificate, whose signature shows its owner's name and Apple ID email.) | Release DMG: `codesign -dvv` shows no Authority; the script's privacy check finds no home path, name or email in any file of the DMG |
| D12 | ✅ Fixed — the owner's name, email, team ID, local paths and location removed from tracked files; the public repository starts from one fresh commit, and the old history (with pull request #1) stays in a private archive repository; third-party test data replaced with made-up values | `git grep`; scan of the new repository's single commit |
| D13 | ✅ Fixed — AccentColor is a macOS sRGB colour | `actool` compiles it with no warnings; the Release build log was not re-checked for the old warning |

Unit suite: **562/562** (was 527).

**Grey box repeated after the fixes (final build, this Mac):**

| Case | Result |
|---|---|
| Fire-and-forget events (SessionStart, PreToolUse, PostToolUse, Notification, Stop) | 0.04–0.05 s, no output |
| Malformed JSON, empty input, Unicode/emoji, 3 MB payload | 0.04–0.47 s, no output |
| Request without `session_id` / with empty `session_id` / malformed request (D6) | 0.04–0.05 s, no output — was a hang |
| Normal request | held until answered (killed by the test after 3 s) |
| 10 requests at once | all 10 held; a new event still handled in 0.04 s; nothing left behind |
| Singularity not running | 0.04 s, no output (the agent asks in its own window) |

**Black box in throwaway VMs (Tart, Cirrus Labs vanilla images, `~/SingularityVMTest`, release DMG signed with the individual certificate):**

| Check | macOS 14.8.7 | macOS 15.7.7 | macOS 26 |
|---|---|---|---|
| DMG: app, Applications link, `Licenses` (9 files) | ✅ | ✅ | ✅ (26.6.2) |
| Signature verifies (`codesign --verify --deep --strict`) | ✅ | ✅ | ✅ |
| First launch of a quarantined copy | ✅ blocked: "can't be opened because Apple cannot check it for malicious software" | image has Gatekeeper off; after turning it on the app was already known, so macOS asked "downloaded from the Internet — open?" | ✅ blocked (with Gatekeeper turned on by the test, the policy was "App Store only", so the wording was "not downloaded from the App Store") |
| Launch (fresh copy, as after Open Anyway), no crash reports | ✅ | ✅ | ✅ |
| Accessibility asked once at first launch (D8) | ✅ | ✅ | ✅ |
| First-launch hook question shown; Add Hooks with no agents creates no agent folders (D3) | ✅ | ✅ (question shown) | ✅ (question shown, no agent folders) |
| Closed notch fits the menu bar on a notch-less screen | ✅ 145×25 in a 25 pt menu bar | ✅ 145×25 | ✅ 173×30 in the 30 pt menu bar of macOS 26 |
| Open notch centred, default 640×380 | ✅ at 1280×800, 1440×900, 1512×982, 1728×1117, 1920×1080, 2560×1440 (2×) | ✅ at 1024×768 (2×), 2560×1600 and 3456×2234 (1×) | ✅ at 1280×800, 1440×900, 1728×1117, 2560×1440 (2×), 3456×2234 (1×) |
| Open notch capped to the screen (D4): 2000×1200 asked | ✅ 1264×760 on 1280×800; 1904×1015 on 1920×1055 | ✅ 1008×728 on 1024×768 | ✅ 1264×760 on 1280×800 |
| README uninstall steps leave nothing behind | ✅ except an empty 42-byte preferences file → `rm` step added to the README | ✅ same | ✅ same; with the new `rm` step nothing is left |
| Intel build under Rosetta | ✗ not possible: "Rosetta 2 update is not available" in a macOS VM | ✗ same | ✗ same |

All three VMs, the images, Tart and `~/SingularityVMTest` were deleted afterwards (80 GB freed); nothing was installed on the host.

Not covered by VMs: a camera-notch screen (VMs have none; covered by the 21-setup unit matrix), real Intel hardware, and the
Open Anyway click itself (it needs the VM's admin password, typed by a person). Licence texts of all third-party code are in `LICENSES/` and in the DMG.

## Sprint review and retrospective

- **Done:** 12 test stories; 4 levels plus system and publish checks; 13 defects logged with fixes; every
  test change to this Mac restored (settings: 36 keys identical; agent configs byte-identical; test
  sessions and bridges ended; input source back to Australian).
- **Went well:** the headless suite made the Intel check cheap; the bridge contract held up to bad input
  except D6.
- **Improve next sprint:** add a CI job (universal Release build + suite under Rosetta), a test that fails
  if `debugAutoApproveHooks` exists in Release, and a VM run on macOS 14.
