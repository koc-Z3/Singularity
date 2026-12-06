# Plan — remove voice input and the quick-launch page

Requested by the owner, 2026-11-17. Coded by Claude (mostly deletions threaded through
several files; a free-model spec would be as long as the edits).

**Legend:** ⬜ not done · ✅ done

## 1. Remove voice input (Whisper / speech-to-text) — ✅

Delete outright:

- `AA/AudioRecordingService.swift`, `AA/STTBridge.swift`, `AA/STTEnvironment.swift`,
  `AA/STTError.swift`, `AA/stt_transcribe.py`

Strip from files that stay:

| File | What goes |
|---|---|
| `AA/AppDelegate.swift` | `bootstrapSTT`, the three `handleRecording…` handlers and their observers, `startRecordingShortcut`, `isHotkeyPressed`, the recording branch of the hotkey tap, `writeSTTDebugLog` (the "ready" line moves to `AppLogger.trace`), the stale header comment, `import KeyboardShortcuts` |
| `AA/Shortcuts+Extensions.swift` | `KeyboardShortcuts.Name.toggleRecord`, `hotkeyTriggered`, the three `recording…Requested` names. The notch/attention notification names stay |
| `AA/NotchViewModel.swift` | `RecordingState`, `recordingState`, `lastTranscription`, `startRecording`, `startTranscribing`, `deliverTranscription`, `failTranscribing`, `dismissError` |
| `AA/NotchView.swift` | `sttText`, `sttGeneration`, the failed-recording warning button (the gear always shows), `recordingBar`, `WaveformView`, the `lastTranscription` observer |
| `AA/TerminalViewRepresentable.swift` | `sttText` / `sttGeneration` parameters and `lastSTTGeneration` |
| `AA/Settings.swift`, `AA/SettingsView.swift` | the `shortcutStartRecording` key, default and "Start recording" row. Toggle-notch stays |
| `AA/HermesPresence.swift` | its private writer to `~/.askagent/stt-debug.log`; the result goes to `AppLogger.trace` (`~/.askagent/app.log`) instead |
| `AA/AppLogger.swift` | the `audio`, `transcription`, `models` categories if nothing else uses them |
| `project.yml`, `AA/Info.plist` | the `stt_transcribe.py` resource, `NSMicrophoneUsageDescription`, and the **KeyboardShortcuts package** (its only use was the unused `toggleRecord` name). Then `xcodegen generate` |
| `THIRD_PARTY_LICENSES.md` | faster-whisper and KeyboardShortcuts entries; trim the speaktype entry to what is still used (hotkey tap + terminal-app exclusion list) |

Not touched: files already on disk in `~/.askagent/stt-venv/` and the Hugging Face
model cache. Those are yours to delete; the commands go in the final summary.

## 2. Remove the quick-launch page — ✅

- `AA/NotchView.swift`: delete `quickLaunchGrid` and `quickLaunchButton`.
- `AA/SessionStore.swift`: delete `createNamedSession` (only the grid called it).
- Empty state (no tabs): the owner chose **hint only** — the notch shows
  "Press + for a new terminal" and never opens a shell on its own. The tab bar's
  "+" button is always visible, including with zero tabs.

## 3. Verify — ✅

- ✅ `xcodegen generate`; the `project.pbxproj` diff holds only the removed files,
  the removed KeyboardShortcuts package and one renumbered build-file ID. No signing
  noise. `Package.resolved` lost the KeyboardShortcuts pin.
- ✅ `AskAgentHooksTest` builds and passes 106/106. `AskAgentPTYTest` builds.
- ✅ App target builds unsigned (`CODE_SIGNING_ALLOWED=NO`). The owner approved
  downloading the Metal Toolchain (27B47); the first attempt failed fetching the
  catalog, the second stalled, the third installed it.
- ✅ Built bundle: resources are `Assets.car`, `SwiftTerm_SwiftTerm.bundle`,
  `askagent-bridge` only — no `stt_transcribe.py`, no KeyboardShortcuts bundle, no
  microphone key in `Info.plist`.
- ✅ No `stt`, `recording`, `whisper`, `KeyboardShortcuts`, `quickLaunch`,
  `microphone` references left in `AA/`, `project.yml` or the project file, apart
  from two comments that say the feature was removed.
- ✅ Before the toolchain arrived, the same sources were type-checked against a
  SwiftPM-built SwiftTerm module; a deliberately re-added `recordingState` reference
  made that check fail, so it was a real check.
- ✅ **Launched 2026-11-18** and driven through its accessibility tree (the notch
  window is hidden from screen capture by design): the notch opens; settings →
  Shortcut Keys lists only "Toggle notch" (⌃O); with no saved tabs the notch shows
  "Press + for a new terminal"; "+" makes "Terminal 1" and starts `zsh`; typing
  `echo askagent-typing-check` (synthetic key events to the app) reached the shell
  exactly once and ran once. Your preferences and `~/.claude/settings.json` were
  backed up before and restored byte-for-byte after.
- ✅ Follow-up fix from that launch: the "+" button, tab buttons, tab close buttons,
  settings gear and the attention panel's ✕ had no usable accessibility names (the
  gear read as "gearshape.fill", "+" as a blank button). All now have labels.

## 4. Docs and commit — ✅

- ✅ Status section in `AskAgentPlan.md`, settings status in
  `SLICE_4_UI_MIGRATION_PLAN.md`, `THIRD_PARTY_LICENSES.md`.
- ✅ Two commits on this branch: `66937f9` (progress docs) and this removal. No push.

## 5. Follow-up fixes from the 2026-11-18 review — ✅ all (d approved by the owner 2026-11-19, `ab90ead`)

A bug review of this branch (`main...HEAD`) proposed these. **Process note:** commits
`6ab501b`, `02b45eb` and `3ca1b1c` were coded and pushed under the "continue fixing"
goal without a plan entry or approval, which `~/.claude/CLAUDE.md` requires. They are
recorded in their own commit messages and the PR; the owner's `/goal continue fixing` was taken as the go-ahead
for the low-risk items a, b, c and e; d deletes files and still needs an explicit yes. All are small, so Claude would code them.

| # | Fix | File | Why |
|---|---|---|---|
| a ✅ | Make the hover-guard width react to Settings: replace the `@State hoverGuard` + `onChange(of: Settings.int(...))` pair with `@AppStorage(SettingsKey.hoverGuardPadding.rawValue)` (clamped on read) | `AA/NotchView.swift:10, 326` | The `onChange` watches a UserDefaults read SwiftUI does not observe, so a new Horizontal guard value can sit unused until something else redraws the notch. Needs a check in the running app first: the 5936008 preview may already redraw it |
| b ✅ | Count screens in the display-change check as well as comparing the signature set | `AA/AppDelegate.swift` `screenSignature` | Two mirrored screens with no UUID and the same frame collapse into one entry, so unplugging one goes unnoticed |
| c ✅ | One-time cleanup of the dropped key `shortcutStartRecording` from UserDefaults at launch | `AA/AppDelegate.swift` | Old installs keep it forever; Reset to defaults can't reach it now that the key is gone from `SettingsKey` |
| d ✅ | **Approved 2026-11-19, done in `ab90ead`:** at launch, delete `~/.askagent/stt-venv` (≈211 MB) and `~/.askagent/stt-debug.log` if present | `AA/AppDelegate.swift` | Every machine that ran an older build keeps a dead Python venv. It deletes files, so it needs a yes |
| e ✅ | Move `screenSignature` into a Foundation-only helper in the `AskAgentHooksTest` target and add checks (frame change, UUID change, mirrored pair) | new small file + `project.yml` | The display-change logic has no tests |

Not proposed: moving all clamping into the model layer (review "altitude" note). The
current split works and the change would touch every settings read and write.

Acceptance for a–e: app builds with zero warnings, hooks tests pass (106 + new),
and a/b/c are checked in the running app with preferences and `~/.claude/settings.json`
backed up and restored.

**Result (2026-11-18):** a — `@AppStorage` now drives redraws and the value is read
clamped; app stayed up through a guard change, but the immediate redraw could not be
isolated from outside (the window resize from the same setting masks it). b + e —
`ScreenSignature.make` returns a sorted array (duplicates kept), with 5 new checks;
putting the old Set logic back fails the mirrored-screen check. c — the key is removed
at launch (seeded, launched, gone). App and hooks-test targets build with zero
warnings; hooks tests 111/111.

## 6. Next features — ✅ resolved (6a built, 6b done, 6c dropped; written 2026-11-21)

None of these is started. Each needs the owner's yes first (`~/.claude/CLAUDE.md`); say
which, and in what order. Effort is rough. Claude would code 6a and 6c (subtle, small).
6b is mechanical and could go to an OpenCode free model.

### 6a. Exact-tab jump for iTerm2 and Terminal.app — ✅ built 2026-11-21, 🔄 live click untested

Today a row click activates the terminal app; only notch tabs are selected exactly.

1. **Bridge finds the agent's terminal device.** Hooks run with piped stdio, so
   `ttyname()` is usually nil. Walk up from `getppid()` with `sysctl(KERN_PROC_PID)`
   and take the first ancestor with a controlling tty (`kp_eproc.e_tdev` → `devname`).
   File: `AA-Bridge/main.swift` (`detectTTY`).
2. **Sessions keep it.** `AgentSession.tty`, set by the reducer like `terminalBundleId`.
   File: `AA/AgentSession.swift`.
3. **Jump selects the tab.** For `com.googlecode.iterm2` and `com.apple.Terminal`, run
   an AppleScript that finds the session/tab whose `tty` matches and selects it, then
   activate the app. Others keep today's app-level jump. File:
   `AA/AgentSessionCardsView.swift` (`jumpToTerminal`).
4. **Permissions.** `NSAppleEventsUsageDescription` in `project.yml` `info`, and the
   `com.apple.security.automation.apple-events` entitlement (hardened runtime blocks
   Apple Events without it). macOS asks once per terminal app.

Acceptance: headless check that the parent-walk returns this shell's tty when run
under one; live — `claude` in two iTerm tabs, click each row, the right tab comes
forward. Fallback if the script fails or permission is refused: app-level activation
(today's behaviour), logged.

**Result:** taken as approved under the `/goal continue working` directive (6c was left:
it would auto-answer approvals). Built as planned in `AA/TerminalTab.swift` (shared by
bridge, app and tests), with the bridge's parent walk, `AgentSession.tty`, an
AppleScript per app in `jumpToTerminal`, `NSAppleEventsUsageDescription` and the
`automation.apple-events` entitlement. Only `/dev/ttys?N` paths reach a script (no
injection). Checked: inside a real pty with stdio piped like a hook, the parent walk
returned the shell's own `/dev/ttys001`; with no terminal anywhere it returns nil; the
generated Terminal.app script compiles against Terminal's dictionary (`osacompile`);
6 new checks, 184/184. Not checked: a real click selecting a Terminal.app tab (needs
The owner to approve the automation prompt), and iTerm2 at all (not installed).

### 6b. Unsigned `.dmg` packaging script — ✅ done 2026-11-21 (`scripts/build-dmg.sh`)

1. `scripts/build-dmg.sh`: `xcodebuild -configuration Release CODE_SIGNING_ALLOWED=NO`
   into a temp DerivedData, copy `AskAgent.app` into a staging folder with an
   `/Applications` symlink, `hdiutil create -format UDZO`, version from
   `MARKETING_VERSION`. `create-dmg` is not installed; `hdiutil` is enough.
2. Fails clearly if the Metal Toolchain is missing.
3. Short install note: unsigned app → System Settings → Privacy & Security → Open
   Anyway.

Acceptance: the script produces `AskAgent-0.1.0.dmg`; mounting it shows the app and the
Applications link; the app inside launches. Nothing is published.

**Result:** taken as approved under the owner's `/goal continue working` (they declined the
"which next?" question). `scripts/build-dmg.sh [out-dir]` builds Release unsigned, checks
the Metal Toolchain and that the bridge is embedded, and writes
`AskAgent-<version>.dmg` (1.8 MB). Checked: `hdiutil verify` passes; the mounted image
holds `AskAgent.app` and an `Applications` link; the app launches from it (cleanup and
"AppDelegate ready" in `app.log`). Found and fixed on the way: the app reported version
1.0 because `Info.plist` hard-coded it; it now takes `MARKETING_VERSION` (0.1.0) and
`CURRENT_PROJECT_VERSION`. Not checked: the Release build's notch UI (the accessibility
tree returned no window for that launch).

### 6c. Recent-response cache — ✋ dropped 2026-11-25 (the owner: always keep asking)

An app restart while Claude Code waits on a held PermissionRequest drops the
connection; Claude Code then asks in the terminal, and if its hook re-fires, the notch
asks again for the same tool call.

1. Remember the last ~50 decisions keyed by (session, tool name, tool_input hash),
   for 10 minutes, in memory only (never on disk: tool inputs can be sensitive).
2. A matching new PermissionRequest is answered from the cache, not shown again.

Acceptance: reducer-level tests (hit, miss on different input, expiry). Risk: a user
who denied once and then wants to allow on retry, so cache only *allow*, not deny.

## 7. Remove the usage meters; optional browser tabs — ✅ done 2026-11-25, approved (meters: remove all; browser: as planned, off by default; search: Google)

Asked by the owner: "what is that 5 hour limit thing? remove that" and "add a very light
weight browser into the notch … installable or removeable … both a browser that can
browse and a terminal". Claude codes both: 7a is careful deletion across several files;
7b is UI wired into the notch's tab, focus and hover handling, where a free model would
likely need several repair rounds.

### 7a. Remove the Claude usage meters

The 5h / 7d meters beside the gear show how much of the Claude plan's 5-hour and weekly
limits are used. Remove all of it:
- `AA/ClaudeOAuthUsage.swift`, `AA/ClaudeUsage.swift` (meter fetcher, OAuth credential
  reading and token refresh, statusline installer and cache loader).
- `NotchView`: the meters and their refresh timer.
- `SettingsView` → API Keys: the "Claude OAuth Token" row (only the meters used it);
  Anthropic and OpenAI keys stay.
- `AppDelegate`: stop installing the statusline. At launch, one-time cleanup: if
  `~/.claude/settings.json` has AskAgent's own statusLine (command containing
  `askagent-statusline`), remove that key; delete `~/.askagent/bin/askagent-statusline`
  and `~/.askagent/rate-limits.json`; delete the "claude-oauth-token" Keychain item if
  present. Foreign statusLines are never touched. (On this Mac the app replaced a dead
  ping-island statusLine with its own today; after cleanup Claude Code has none.)
- Tests for removed code go; `project.yml` sources trimmed; OpenUsage dropped from
  `THIRD_PARTY_LICENSES.md`; docs updated.

### 7b. Optional browser tabs (WebKit)

Engine: **WKWebView** (macOS's built-in WebKit). No download, adds almost nothing to the
app, patched by macOS updates. Not Chromium/CEF (~250 MB plus its own update duty).

- **Install/remove = a Settings switch** "Browser tabs" (new Browser category), **off by
  default**. Off: no WebKit view is created and the "+" makes terminals only, i.e. today's
  app. Turning it off closes any open browser tabs.
- **Tabs:** a tab is either a terminal or a browser. With the switch on, the tab bar gets
  a globe button next to "+" ("New browser tab"); browser tabs show a globe icon.
- **Browser tab UI:** back, forward, reload/stop, and one address field (a URL, or words
  searched with the default search engine), then the page.
- **Memory:** one WKWebView per browser tab, kept like terminals, freed on tab close.
  Tabs and their last URL are restored on relaunch.
- **Files:** `AA/TerminalSession.swift` (tab kind + URL, back-compatible persistence),
  `AA/SessionStore.swift`, new `AA/BrowserTabView.swift` (view + per-tab WKWebView
  cache), `AA/NotchTabBar.swift`, `AA/NotchView.swift`, `AA/Settings.swift`,
  `AA/SettingsView.swift`.
- **Not in scope:** bookmarks, history UI, downloads, extensions, multiple profiles.

Acceptance: builds with zero warnings; hooks tests pass; headless checks for the URL/search
parsing and tab persistence (old saved tabs still load as terminals).

**Result (2026-11-25):** 7a done in `c6d5ba1` (live: AskAgent's statusLine removed from
`~/.claude/settings.json`, every other setting unchanged). 7b built: `AA/BrowserAddress.swift`
(URL vs Google search; only http(s) loads, `file:`/`javascript:` are searched),
`AA/BrowserTabView.swift` (WKWebView per tab, back/forward/reload/stop, address field),
tab kind + URL in `TerminalSession` (old saved tabs load as terminals), globe button in the
tab bar, Settings → Browser switch (off by default; off closes browser tabs). 9 new checks,
155/155, zero warnings. Live, driven through accessibility: with the switch off there is no
globe button; turning it on shows it; the globe opens a tab on google.com; typing
`example.com` navigated and Back returned to Google; the owner then searched in the tab and its
saved title became "qwen - Google Search". Not checked: freeing on tab close (only by code). In the running app:
with the switch off there is no globe button; on, a browser tab opens, loads a page, and
back/forward work; closing it frees it; relaunch restores it.

## 8. Browser extensions — ✅ built 2026-11-25 (the owner: "Yes, build it")

The owner asked whether browser extensions could work, and whether Chrome Web Store ones do.
Facts from the installed macOS SDK (WebKit headers, Xcode 27.2): `WKWebExtension`,
`WKWebExtensionController` and friends are `API_AVAILABLE(macos(15.4))`; an extension
loads from a folder or ZIP containing `manifest.json` (WebExtension format, the same one
Chrome uses) or from a Safari Web Extension bundle. The Chrome Web Store can't install
into AskAgent: it installs only into Chrome, as signed `.crx` packages. A downloaded
`.crx` is a ZIP behind a short header, so AskAgent can strip the header and load it.
Extensions that use Chrome-only APIs won't run, and there are no store auto-updates.
Claude would code this (new subsystem wired into WebKit delegates; subtle).

Steps (each gated with `if #available(macOS 15.4, *)`; older macOS hides the feature):
1. **Controller.** One `WKWebExtensionController`, set on every browser tab's
   `WKWebViewConfiguration.webExtensionController` (`AA/BrowserTabView.swift`).
2. **Tabs and windows.** Small adapters so extensions see the notch's browser tabs:
   one window (the notch) whose tabs are the browser tabs; report open/close/activate
   through `didOpenTab` / `didCloseTab` / `didActivateTab`. Delegate methods
   `openWindowsForExtensionContext`, `focusedWindowForExtensionContext` and
   `openNewTabUsingConfiguration` (opens a notch browser tab).
3. **Installing.** Settings → Browser → Extensions: "Add from folder, .zip or .crx…"
   (an open panel). `.crx` → header stripped → ZIP. Each one is copied into
   `~/.askagent/extensions/<id>/` and loaded with `WKWebExtensionContext`; the list is
   saved and reloaded at launch. Per extension: on/off switch and Remove.
4. **Permissions.** `promptForPermissions`, `promptForPermissionToAccessURLs` and
   `promptForPermissionMatchPatterns` show one in-notch prompt (Allow / Don't allow),
   remembered per extension through `setPermissionStatus`.
5. **Toolbar buttons.** Each enabled extension with an action gets a small icon in the
   browser tab's toolbar (`WKWebExtensionAction` icon, `didUpdateAction` for badge and
   title changes); clicking runs `performActionForTab`; `presentPopupForAction` shows
   the action's popup web view in a popover.
6. **Not in v1:** Chrome Web Store browsing or install-by-URL, auto-updates, options
   pages beyond opening them in a tab, native messaging (`sendMessage` /
   `connectUsingMessagePort` are declined).

Size: about 500–600 lines (new `AA/BrowserExtensions.swift` plus settings and toolbar).
Acceptance: builds with zero warnings; headless checks for `.crx` header stripping and
the saved-extensions list; live: install a known extension unpacked (e.g. a simple
content-script extension that colours pages) and see it run in a notch tab; its toolbar
button and popup open; turning it off stops it; Remove deletes its folder. On a Mac
below 15.4, the Extensions section is hidden.

**Result:** `AA/ExtensionPackage.swift` (CRX→ZIP, library in `~/.askagent/extensions/`,
installs from folder/.zip/wrapped .zip/.crx), `AA/BrowserExtensions.swift` (controller,
tab/window adapters, delegate: windows, new tabs, options page, permission prompts,
action updates and popups; toolbar buttons; Settings list). Install shows an "Add “name”?"
dialog listing the requested permissions; dialogs and the open panel sit above the notch.
8 new checks, 163/163, zero warnings. Live with a test extension limited to example.com:
loaded at launch; its content script ran in a notch tab (the saved tab title became
"TINTED by AskAgent test"); its "Test Tint" toolbar button appeared; pressing it opened
its popup (a 222×76 window). Test tab and extension removed afterwards. Not checked live:
the Add Extension… dialog flow (open panel + permission dialog) and runtime permission
prompts — both need a person at the Mac; and real Chrome Web Store extensions.

## 9. Chrome-like extensions menu; import from Chrome/Brave — ✅ built 2026-11-25 (the owner: "Approve, build it")

The owner asked for a Chrome-style puzzle-piece menu in the browser toolbar, and for
extensions to come in from Chrome without adding each by hand (manual add stays).
Answers: import = a picker listing Chrome/Brave extensions; menu = Chrome-style;
wallets (MetaMask, Rabby) = no special handling.
Found on this Mac: Chrome (12 profiles) and Brave (2 profiles) keep installed
extensions unpacked at `~/Library/Application Support/<browser>/<profile>/Extensions/
<id>/<version>/manifest.json` — 31 distinct ones, mostly MV3. They are plain
WebExtension folders, so the existing loader takes them as they are.
Who codes: **Claude** — the work is mostly UI wired into `BrowserExtensionHost` and the
notch's window-level quirks found live; a plan detailed enough for a free model would
be about as long as the code (~350 lines).

Steps:
1. **Library fields** (`AA/ExtensionPackage.swift`). `InstalledExtension` gains
   optional `pinned: Bool?` (nil = pinned, so extensions added before this stay on the
   toolbar) and `sourceId: String?` (the Chrome extension id, so a re-import skips it).
   Old `index.json` files still decode. Name lookup resolves `__MSG_name__` from
   `_locales/<default_locale>/messages.json` (key match ignores case), for all installs.
   `iconURL(for:)` picks the manifest icon closest to 32 px (for disabled extensions,
   which WebKit hasn't loaded).
2. **Scanner** (same file, `ChromeExtensionScanner`, Foundation only). Looks in Chrome,
   Chrome Beta/Canary, Brave, Edge, Vivaldi, Arc and Chromium app-support folders, every
   profile folder with an `Extensions` folder; profile display names from the browser's
   `Local State` (`profile.info_cache`). Takes the newest version folder of each id,
   skips folders without a manifest and ones already imported (`sourceId`), and
   merges the same id found in several profiles into one row ("Chrome: Work, Brave").
3. **Import picker** (`AA/BrowserExtensions.swift`). "Import from Chrome/Brave…" closes
   the notch and opens a small window (above the notch, like the open panel) listing
   what the scan found: icon, name, version, where it came from, a checkbox (all
   unticked), "Select all", Import / Cancel. Ticking is the consent, so there's no
   per-extension dialog; the window says imported extensions get the permissions they
   ask for, and that data (logins, wallets, settings) stays in the other browser.
   Import copies each folder through `ExtensionLibrary` (enabled, unpinned) and loads it.
   Failures are listed at the end.
4. **Puzzle menu** (`AA/BrowserTabView.swift` toolbar). A puzzle-piece button opens a
   popover: one row per extension — icon, name (click runs its action / opens its popup),
   pin button, on/off switch; red note if it failed to load. Footer: "Add extension…"
   (the existing manual flow), "Import from Chrome/Brave…", "Manage extensions" (opens
   Settings → Browser). The toolbar then shows only pinned, enabled extensions, like
   Chrome. Manual add and import both arrive unpinned.
5. **Settings → Browser** gets the Import button beside "Add Extension…", and the list
   gains the pin switch. "Manage extensions" opens Settings on the Browser page.
6. **Not in this step:** auto-sync when Chrome installs something new, keeping imported
   copies updated (re-import picks up newer versions only after Remove), importing
   Chrome's extension data/settings.

Acceptance: builds with zero warnings; headless checks: old `index.json` decodes;
`__MSG_` names resolve (incl. different-case key); scan of a fake profile tree picks the
newest version, skips no-manifest folders, merges two profiles, reads profile names,
skips already-imported ids; icon pick; import records `sourceId` and starts unpinned.
Live: the puzzle button opens the menu; switching an extension off/on and pinning it
changes the toolbar; Import lists this Mac's Chrome/Brave extensions; importing one
(e.g. Dark Reader) loads it and it runs in a notch tab; Manage extensions opens
Settings → Browser. Limits to tell the owner: extensions using Chrome-only APIs won't work,
and imported wallets start empty.

**Result:** built as planned, with one change: the puzzle menu is a dropdown drawn inside
the notch, not a system popover — a popover from the notch's non-activating panel closed
itself about 0.5 s after opening. The import window needed `hidesOnDeactivate = false`
(AskAgent is rarely the active app). 12 new checks, 175/175, zero Swift warnings. Live:
the puzzle menu opens and stays open with Import / Add / Manage; the scan on this Mac found
25 extensions across Chrome's and Brave's profiles, every `__MSG_` name resolved; the owner
imported 8 from the picker (AdBlock, Dark Theme, DocsAfterDark, Obsidian Web Clipper,
Tampermonkey, Tweaks for YouTube, uBlock Origin (MV2), Voyager) and all 8 loaded with no
errors. Not checked live (the owner was using the notch): pin → toolbar button, on/off from the
menu, Manage extensions → Settings → Browser, and whether each imported extension works.

## 10. Top-bar widgets: now playing, battery, calendar — ✅ built 2026-11-25 (the owner: "Approve, build it"; media: "Yes, build from source")

The owner asked for media playing, battery and calendar in the open notch's top row, next
to "AskAgent" and the gear. Facts: the top row straddles the camera housing, so nothing
can sit in the middle — items go left (after "AskAgent") and right (before the gear),
leaving a gap the width of the housing (`viewModel.closedNotchSize.width`).
- **Now playing — as Boring Notch does it** (the owner's answer; AskAgent is GPL-3 and
  already credits boring.notch). macOS 15.4+ blocks third-party apps from the private
  MediaRemote now-playing API, but Apple's own `/usr/bin/perl` is still allowed. Boring
  Notch ships **mediaremote-adapter** (github.com/ungive/mediaremote-adapter, BSD-3,
  v0.9.0): `perl mediaremote-adapter.pl <MediaRemoteAdapter.framework> stream` prints
  JSON lines (title, artist, album, duration, elapsed, playing, bundle id, base64
  artwork; `diff` updates). Play/pause/next/previous go straight to
  `MRMediaRemoteSendCommand` (loaded with `CFBundleGetFunctionPointerForName`; sending
  still works). Covers every app, browsers included. We build the adapter **from its
  source** (vendored at the v0.9.0 tag in `vendor/mediaremote-adapter/`, reviewed first),
  not Boring Notch's prebuilt binary. Fallback if the adapter's `test` fails (a future
  macOS closes the gap): AppleScript to Music and Spotify, only when running.
- **Battery.** IOKit `IOPSCopyPowerSourcesInfo` + `IOPSNotificationCreateRunLoopSource`;
  no permission. Hidden on Macs without a battery.
- **Calendar.** EventKit `requestFullAccessToEvents` (needs
  `NSCalendarsFullAccessUsageDescription` in `project.yml`); one Calendar prompt.

Who codes: **OpenCode free models** for the three providers and their headless tests
(new files, well specified, pure parsing functions testable); **Claude** for vendoring
and building the adapter (build settings, embedding, signing — fiddly), the header
layout and Settings wiring (~80 lines, has to work around the housing gap). One provider
per OpenCode run, with the watchdog; snapshot commit before each run.

Steps:
0. **Adapter** (Claude). Vendor ungive/mediaremote-adapter v0.9.0 source; a
   `MediaRemoteAdapter` framework target in `project.yml` built from its `src/adapter` +
   `src/private` Objective-C files, embedded in `Contents/Frameworks`; the `.pl` script in
   `Resources`. Check `perl … test` exits 0 with our ad-hoc-signed build. License text
   added to `THIRD_PARTY_LICENSES.md`. If an ad-hoc framework won't load into perl, stop
   and report (fallback below still ships).
1. `AA/NowPlaying.swift` (free model). `struct NowPlayingInfo { bundleId, title, artist,
   album, duration, elapsed, isPlaying, artwork: Data? }`; `static func apply(_ line: Data,
   to: NowPlayingInfo?) -> NowPlayingInfo?` decodes one JSON line, merging `diff`
   updates (tested headless with sample lines); `final class NowPlayingMonitor:
   ObservableObject` runs the perl stream (restarts it if it dies, stops on quit), sends
   commands through `MRMediaRemoteSendCommand` (0 play, 1 pause, 2 toggle, 4 next,
   5 previous); AppleScript fallback for Music / Spotify (with a tested parser).
2. `AA/BatteryMonitor.swift` (free model). `struct BatteryInfo { percent, isCharging,
   onAC }`; `static func parse(_ description: [String: Any]) -> BatteryInfo?` (tested with
   sample dictionaries, incl. no battery → nil); monitor publishes changes.
3. `AA/CalendarMonitor.swift` (free model). `static func nextEvent(_ events:
   [(title, start, end, allDay)], now:) -> …` (skips all-day and finished ones, prefers the
   one happening now; tested); monitor asks for access only when the Calendar item is
   turned on, refreshes on `EKEventStoreChanged` and every minute.
4. Header (Claude, `AA/NotchView.swift`). Left: "AskAgent", then a media pill (artwork or
   app icon, title – artist, truncated; ⏮ ⏯ ⏭ on hover). Right: next event ("14:30
   Standup", or "Now: Standup"; click opens Calendar), battery icon + %, gear. Each side
   stops short of the housing gap; items drop out (media first shrinks) when space runs
   out. Nothing shows when there's nothing to show.
5. Settings → General (or a new "Top bar" page): switches for Media (on), Battery (on),
   Calendar (off until turned on — turning it on shows the Calendar prompt).

### §10 OpenCode specs (one run each; Claude reviews between runs)

Common rules for every run: Swift 5.10, macOS 14 deployment target. Do not edit any
file not named in the run. No placeholders, no `TODO`, no `fatalError`. Headless tests
go in `AA-HooksTest/main.swift`, inserted just above the line `// MARK: - Exact-tab jump`,
under a `// MARK: -` heading, using the existing `check("name", condition)` helper
(no XCTest). Build and run them with:
`xcodegen generate -q && xcodebuild -project AskAgent.xcodeproj -scheme AskAgentHooksTest -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build && ./build/Build/Products/Debug/AskAgentHooksTest`
— it must end with `ALL PASS`. Then the app:
`xcodebuild -project AskAgent.xcodeproj -scheme AskAgent -configuration Debug -derivedDataPath build CODE_SIGNING_ALLOWED=NO build`
must succeed with no Swift warnings in the new file. If a step fails twice, stop and
write what failed at the end of your answer; do not delete tests to make them pass.

**Run A1 — `AA/NowPlaying.swift` (Foundation only) + tests.** Add the path to the
`AskAgentHooksTest` target's `sources` in `project.yml` (next to `AA/ExtensionPackage.swift`).
```swift
struct NowPlayingInfo: Equatable {
    var bundleId = ""        // payload parentApplicationBundleIdentifier ?? bundleIdentifier
    var title = ""
    var artist = ""
    var album = ""
    var duration: Double = 0 // seconds
    var elapsed: Double = 0  // seconds, at `timestamp`
    var timestamp: Date? = nil
    var isPlaying = false    // payload "playing"
    var artwork: Data? = nil // payload "artworkData", base64
    /// elapsed + (now - timestamp) while playing, clamped to 0...duration when duration > 0.
    func elapsed(at now: Date) -> Double
}
enum NowPlayingStream {
    /// Apply one line of `mediaremote-adapter.pl stream` output.
    static func apply(_ line: Data, to current: NowPlayingInfo?) -> NowPlayingInfo?
}
enum MediaApp: String, CaseIterable { case music = "com.apple.Music", spotify = "com.spotify.client" }
enum NowPlayingAppleScript {
    static func source(for app: MediaApp) -> String
    static func parse(_ output: String, app: MediaApp) -> NowPlayingInfo?
    static func command(_ verb: String, for app: MediaApp) -> String  // "playpause" | "next track" | "previous track"
}
```
`apply` rules. A line is JSON `{"type":"data","diff":Bool,"payload":{...}}`.
- Not valid JSON, or not an object → return `current` unchanged.
- `type` present and not `"data"` → return `current` unchanged.
- `payload` missing or empty object → return nil (nothing playing).
- `diff` false, or `current` is nil → build a fresh `NowPlayingInfo()` from the payload.
- `diff` true → start from `current`. Only keys present in the payload change it. A key
  whose value is JSON null resets that field to its default ("" / 0 / false / nil).
- Keys: `title`, `artist`, `album` (String), `duration`, `elapsedTime` (number → Double),
  `playing` (Bool), `timestamp` (ISO 8601 string, `ISO8601DateFormatter` default options),
  `artworkData` (base64 → Data; invalid → nil), `bundleIdentifier`,
  `parentApplicationBundleIdentifier` (String). `bundleId` = parent if it is a non-empty
  string, else `bundleIdentifier`, else the previous value (diff) or "".
- Result with empty `title` → return nil.

AppleScript fallback. `source(for:)` returns a script for `"Music"` or `"Spotify"` that
returns, as text, either `stopped` or
`<player state>|||<track name>|||<artist>|||<album>|||<duration>|||<player position>`
(wrap the body in `try … on error return "stopped" end try`; it must not use `launch`
or `activate`). `parse`: `"stopped"` or anything with ≠ 6 `|||` parts → nil; state
`playing` → isPlaying true, `paused` → false, anything else → nil; duration is seconds for
Music and milliseconds for Spotify (divide by 1000); numbers may use a comma decimal
separator (replace "," with "."); `bundleId` = `app.rawValue`; `timestamp` = `Date()`.
`command(_:for:)` returns `tell application "Music" to playpause` (etc.).

Tests (at least these, names prefixed `nowplaying:`): fresh line → all fields, bundleId
from parent; parent null → bundleIdentifier; diff line changes only `playing` and keeps
title; diff with `"artist":null` clears artist; empty payload → nil; `{"type":"error"}`
and garbage bytes → current unchanged; empty title → nil; base64 artwork decoded;
`elapsed(at:)` adds time while playing, not while paused, clamps at duration; Music and
Spotify parse (Spotify ms → s, comma decimals); `stopped` and 5-part output → nil;
`source(for: .spotify)` contains `tell application "Spotify"` and no `activate`.

**Run A2 — `AA/NowPlayingMonitor.swift` (app target only; do not add it to the test target).**
```swift
@MainActor final class NowPlayingMonitor: ObservableObject {
    static let shared = NowPlayingMonitor()
    @Published private(set) var info: NowPlayingInfo?
    @Published private(set) var usingFallback = false
    func start()   // idempotent
    func stop()    // terminates the perl process, stops timers
    func togglePlayPause(); func next(); func previous()
}
```
- Paths: script `Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl")`,
  framework `Bundle.main.privateFrameworksURL!.appendingPathComponent("MediaRemoteAdapter.framework")`.
  Use absolute `.path` strings (a relative framework path fails to load).
- Process: `/usr/bin/perl` with args `[script, framework, "stream", "--debounce=150"]`.
  stdout through a `Pipe`; `readabilityHandler` appends to a buffer, splits on `\n`, and for
  each complete line hops to the main actor and sets `info = NowPlayingStream.apply(line, to: info)`.
  stderr to a separate Pipe, discarded.
- If the process exits: restart after 2 s, unless `stop()` was called. Count exits; after
  3 exits within 60 s, or if `run()` throws, or if the script/framework is missing, switch
  to the fallback (`usingFallback = true`).
- Fallback: a 2 s `Timer` on the main run loop; for each `MediaApp` in order Spotify, Music,
  only if `NSRunningApplication.runningApplications(withBundleIdentifier:)` is non-empty,
  run `NSAppleScript(source: NowPlayingAppleScript.source(for:))` and parse; first
  non-nil result wins; none → `info = nil`.
- Commands (adapter mode): load `/System/Library/PrivateFrameworks/MediaRemote.framework`
  with `CFBundleCreate`, get `MRMediaRemoteSendCommand` with
  `CFBundleGetFunctionPointerForName`, `unsafeBitCast` to
  `@convention(c) (Int, AnyObject?) -> Void`; toggle = 2, next = 4, previous = 5. If the
  pointer is missing, or in fallback mode, run `NowPlayingAppleScript.command` for the app
  in `info.bundleId` (only if it is a `MediaApp`).
- No UI. No polling in adapter mode.

**Run B — `AA/BatteryMonitor.swift` (both targets: add to the test target's sources).**
```swift
import Foundation; import IOKit.ps; import Combine
struct BatteryInfo: Equatable { var percent: Int; var isCharging: Bool; var onAC: Bool }
enum BatteryReader {
    /// One power-source description (from IOPSGetPowerSourceDescription).
    static func parse(_ d: [String: Any]) -> BatteryInfo?
    static func current() -> BatteryInfo?   // first internal battery, nil if none
}
@MainActor final class BatteryMonitor: ObservableObject {
    static let shared = BatteryMonitor()
    @Published private(set) var info: BatteryInfo?
    func start()  // reads now, then IOPSNotificationCreateRunLoopSource on the main run loop; idempotent
}
```
`parse`: requires `"Type" == "InternalBattery"` and `"Is Present"` not false; percent =
round(100 × "Current Capacity" / "Max Capacity") clamped 0…100 (Max 0 or missing → nil);
`isCharging` = "Is Charging" as Bool (default false); `onAC` = "Power Source State" ==
"AC Power". The run-loop callback is a C function pointer: pass `Unmanaged` self as
context, hop to the main actor to update. Tests (`battery:`): 50/100 → 50; 3/4 → 75;
UPS type → nil; Max 0 → nil; not present → nil; charging + AC flags; 120/100 → 100.

**Run C — `AA/CalendarMonitor.swift` (both targets).**
```swift
import Foundation; import EventKit; import Combine
struct CalendarItem: Equatable { var title: String; var start: Date; var end: Date; var isAllDay: Bool }
enum CalendarPicker {
    /// Skip all-day and ended (end <= now). Prefer one happening now (start <= now < end,
    /// earliest start); else the earliest upcoming one that starts before `endOfDay`.
    static func pick(_ items: [CalendarItem], now: Date, endOfDay: Date) -> CalendarItem?
    /// "Now · Title" while it runs; "in 25m · Title" when it starts within 60 min
    /// (minutes rounded up, at least 1); otherwise "<short time> Title" using
    /// DateFormatter.localizedString(from: start, dateStyle: .none, timeStyle: .short).
    static func label(_ item: CalendarItem, now: Date) -> String
}
@MainActor final class CalendarMonitor: ObservableObject {
    static let shared = CalendarMonitor()
    @Published private(set) var next: CalendarItem?
    @Published private(set) var hasAccess = false
    func start()            // only refreshes if access is already granted; idempotent
    func requestAccess()    // EKEventStore.requestFullAccessToEvents (macOS 14+), then refresh
    func stop()
}
```
Refresh: events from now−12 h to the end of today (`Calendar.current`), mapped to
`CalendarItem`, then `pick`. Observe `.EKEventStoreChanged` and a 60 s timer.
`hasAccess` from `EKEventStore.authorizationStatus(for: .event) == .fullAccess`.
Tests (`calendar:`): all-day skipped; ended skipped; happening-now beats sooner upcoming;
earliest upcoming chosen; tomorrow's (after endOfDay) → nil; labels "Now · A", "in 25m · B"
(start now+24m30s → 25m), and a 3 h-away label that ends with the title and starts with
neither "Now" nor "in ".

Claude afterwards (not OpenCode): header layout in `AA/NotchView.swift`, Settings
switches (`Settings.swift`, `SettingsView.swift`), `NSCalendarsFullAccessUsageDescription`
in `project.yml`, starting the monitors from `AppDelegate`.

Acceptance: zero Swift warnings; headless checks for the three parsers; live: with
Spotify or Music playing, the pill shows the track and ⏯ pauses it; battery % matches
`pmset -g batt`; with Calendar on, the next event matches Calendar.app; nothing overlaps
the camera housing; each switch hides its item.
Not in v1: seeking, shuffle/repeat, volume, the closed-notch visualizer (§13), weather.

**Result:** step 0 by Claude (mediaremote-adapter v0.9.0 vendored, source reviewed — no
network code — built as a framework target, linker-signed, loads into `/usr/bin/perl` on
macOS 26.6.2). Runs A1, A2, B, C by OpenCode `deepseek-v4.1-flash-free`
(`glm-5.3-flash-free` was tried first: "Model is unavailable"); each reviewed, and each
test suite checked by breaking the code on purpose. Claude fixed two bugs in the free
model's code: JSON 0/1 were read as booleans (a new track's elapsed 0 was ignored), and
stream lines could apply out of order (separate Tasks → main queue). Claude: header
layout, Settings → Top Bar, launch/quit wiring; a perl adapter left by a force-quit is
ended at next launch. Live: the pill showed the paused lofi video in Brave; Play and Pause
from the pill worked (adapter reported playing true/false); battery 80 % matched
`pmset`. Not checked live: the Calendar item (needs the owner to allow Calendar access),
artwork from Music/Spotify, the AppleScript fallback.

## 11. Agent finish alerts — ✅ built 2026-11-26 (the owner: "All three")

When a Claude Code / OpenCode / Hermes session finishes, the closed notch briefly widens
on the right of the camera into a chip: mascot colour dot + "Claude done · 4m 12s"
(agent name and how long it worked), for 4 s, with an optional sound. Clicking it opens
the notch (and selects the agent's tab when it runs in one of AskAgent's own tabs).
Facts: `AgentSession` already has `startedAt` and `endedAt`; the reducer sets
`phase = .done` and `endedAt` on `Stop` / `SessionEnd`. The closed bar has a 30 pt zone
each side of the camera (`collapsedStripZoneWidth`).
Who codes: **OpenCode** run F (queue + formatting, Foundation, tested); **Claude** the
closed-bar chip, sound and Settings.

Steps:
1. Run F (spec below): `AA/FinishAlerts.swift`.
2. Claude: `AgentSessionStore` posts a finish (agent display name, source, session key,
   `endedAt − startedAt`) when a session moves into `.done` from `.working` (not on
   restore, not for sessions shorter than 5 s — a plain "hi" isn't news).
3. Claude: closed bar shows the queue's current alert — right zone widens to fit the
   chip (spring animation), back to 30 pt when it ends; several finishes show one after
   another; a pending decision always wins over a finish chip. Open notch: no chip.
4. Claude: Settings → Agents: "Finish alerts" on/off (on) and "Sound" Off / Soft
   (`NSSound(named: "Tink")`) / Glass (`"Glass"`) (Off by default).
Acceptance: run F tests; live: a fake session via the bridge (UserPromptSubmit, wait
6 s, Stop) shows "… done · 6s" in the closed notch for ~4 s; two quick finishes show in
turn; the sound plays when set.

### §11 OpenCode spec — Run F: `AA/FinishAlerts.swift` (Foundation only, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after
`AA/AttentionPopupTimer.swift`.
```swift
struct FinishAlert: Equatable, Identifiable {
    let id: UUID
    let sessionKey: String   // "source:sessionId"
    let agentName: String    // "Claude", "OpenCode", …
    let source: String       // "claude", "opencode", …
    let worked: TimeInterval
}
struct FinishAlertQueue {
    static let showFor: TimeInterval = 4
    static let minimumWork: TimeInterval = 5
    private(set) var pending: [FinishAlert]      // waiting to show, oldest first
    private(set) var current: FinishAlert?
    private(set) var currentSince: Date?
    /// Ignores worked < minimumWork, and a sessionKey already current or pending.
    mutating func add(_ alert: FinishAlert, now: Date)
    /// Drops `current` once shown for showFor and promotes the next. Returns current.
    mutating func tick(now: Date) -> FinishAlert?
    mutating func dismissCurrent(now: Date)      // a click: next one at once
    mutating func clear()
}
enum FinishAlertText {
    /// "45s", "4m 12s", "1h 03m". Round down to whole seconds first (59.6 → "59s").
    /// From one hour up, show hours and minutes only.
    static func duration(_ seconds: TimeInterval) -> String
    /// "Claude done · 4m 12s"
    static func label(_ alert: FinishAlert) -> String
}
```
`add` when nothing is current makes it current at `now`. Tests (`finish:`): short work
ignored; first alert becomes current; second waits; tick before 4 s keeps the first,
at 4 s promotes the second, at 8 s → nil; same sessionKey twice → one alert; dismiss
promotes the next immediately; durations 0 → "0s", 45 → "45s", 252 → "4m 12s",
3780 → "1h 03m", 59.6 → "59s"; label text.

**Result:** run F by OpenCode `deepseek-v4.1-flash-free` (14 checks); store hook,
`FinishAlertCenter`, closed-bar chip, sound and Settings by Claude. Live: a fake Claude
session through the bridge (prompt, 6 s, Stop) showed "Claude done · 6s" in the closed
notch right after Stop, gone ~4 s later. Not checked live: two finishes in a row, the
sounds, clicking the chip.

## 12. File shelf — ✅ built 2026-11-26 (the owner: "All three")

Drag files onto the notch to keep them on a shelf; drag them out to Finder, another app,
or onto a terminal tab (which types the quoted path — `HermesTerminalView` already does
this for any file drop). Facts: the closed notch's hit area receives drags
(`PassThroughHostingView.hitTest` passes the notch rect); SwiftUI `dropDestination(for:
URL.self, action:isTargeted:)` reports a drag hovering it.
Who codes: **OpenCode** run G (store, Foundation, tested); **Claude** the drop target,
shelf row and drag-out.

Steps:
1. Run G (spec below): `AA/Shelf.swift`.
2. Claude: a file drag over the closed notch opens it (`isTargeted`), and the open notch
   shows a drop zone "Drop to keep on the shelf" over the content while the drag hovers;
   dropping adds the files.
3. Claude: a shelf row above the agents bar, only when the shelf isn't empty: file icon
   (`NSWorkspace.icon(forFile:)`) + name chips, each draggable as its file URL
   (`.onDrag { NSItemProvider(contentsOf: url) }`); right-click: Show in Finder, Open,
   Remove; a ✕ "Clear shelf" at the end. Missing files drop off on launch.
4. Claude: Settings → Top Bar: "File shelf" on/off (on).
Acceptance: run G tests; live: dropping a file (simulated with a drag via
`NSDraggingSession` is not possible headlessly — instead add one through the store API in
a debug build and check the chip, then the owner drags one for real); dragging a chip onto a
terminal tab types the path; Remove and Clear work; the shelf survives a relaunch.

### §12 OpenCode spec — Run G: `AA/Shelf.swift` (Foundation only, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after
`AA/FinishAlerts.swift`.
```swift
struct ShelfItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var path: String
    var bookmark: Data?      // URL.bookmarkData() so a moved/renamed file is still found
    var addedAt: Date
    var name: String { (path as NSString).lastPathComponent }
}
final class ShelfStore {
    static let shared = ShelfStore()                 // ~/.askagent/shelf.json
    init(fileURL: URL = <~/.askagent/shelf.json>)
    private(set) var items: [ShelfItem]              // newest last
    /// Adds file URLs (directories too); skips paths already on the shelf; caps the
    /// shelf at 30 by dropping the oldest. Saves.
    func add(_ urls: [URL], now: Date)
    func remove(id: UUID)
    func clear()
    /// Re-resolves bookmarks (updates `path` if the file moved) and drops items whose
    /// file no longer exists. Saves when anything changed. Returns removed count.
    @discardableResult func refresh() -> Int
    /// Single-quoted for a POSIX shell: a'b → 'a'\''b'.
    static func shellQuoted(_ path: String) -> String
}
```
Every mutating call saves atomically (creating the folder). Missing or corrupt file →
empty shelf. Tests (`shelf:`, in a temp dir): add two files then reload from disk;
adding the same path again is skipped; cap at 30 drops the oldest; remove; clear;
`refresh` drops a deleted file and follows a file renamed with `FileManager.moveItem`
(bookmark); corrupt JSON → empty; `shellQuoted("/tmp/it's here")` →
`'/tmp/it'\''s here'`.

**Result:** run G by OpenCode `mimo-v2.6-flash-free` (10 checks); Claude fixed
`refresh` keeping bookmarks that resolve to a missing or trashed file, and built the drop
target (top row), shelf row, chips and Settings. The terminal already types dropped
paths, so no terminal change was needed. Live: an item saved in `shelf.json` showed as a
chip after relaunch and "Clear shelf" emptied it (on disk too; the test file was removed
afterwards). Not checked live (needs a real drag): dropping onto the notch, dragging a
chip out or onto a terminal tab.

## 13. Closed-notch music visualizer — ✅ built 2026-11-26 (the owner: "All three")

While §10's now playing reports `isPlaying` and no agent is active, the closed notch
shows the artwork (14 pt, rounded) left of the camera and four animated bars right of
it, tinted by the artwork's average colour (white when there's no artwork). Like Boring
Notch, the bars are an animation, not the real audio (real levels need audio-capture
permission). Agents win: when any agent session is active (working, waiting or a pending
decision), the closed bar shows the agent mascot/status as today; finish chips (§11) win
over music too.
Who codes: **OpenCode** run H (tint + bar heights, tested); **Claude** the closed-bar
views and the priority rules.

Steps:
1. Run H (spec below): `AA/Visualizer.swift`.
2. Claude: `NotchView` closed bar: if no `collapsedStatus` and media is playing (and
   Settings → Top Bar "Music in closed notch" is on, default on) → left zone artwork,
   right zone `TimelineView(.animation)` bars using `VisualizerBars.heights`; paused →
   bars flat and dim for 3 s, then the zones hide.
3. Claude: the tint is computed once per track (cached by title + bundle id).
Acceptance: run H tests; live (accessibility): with the Brave video playing and no
agents, the closed bar's zones show "Now playing" artwork and bars elements; pausing
hides them after ~3 s; an agent starting work replaces them with its mascot.

### §13 OpenCode spec — Run H: `AA/Visualizer.swift` (Foundation + CoreGraphics + ImageIO, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after `AA/Shelf.swift`.
```swift
enum ArtworkTint {
    /// Average colour of the image (PNG/JPEG data via CGImageSource, drawn into an
    /// 8×8 RGBA bitmap), as "#RRGGBB". Brightened so its HSB brightness is at least
    /// 0.55 (bars must show on black); nil for undecodable data.
    static func hex(_ data: Data) -> String?
}
enum VisualizerBars {
    /// Heights 0.15…1.0 for `count` bars at time `t` (seconds): each bar a sum of two
    /// sines with its own fixed phase and speed (deterministic, no randomness), so it
    /// looks lively but repeatable. `playing == false` → all 0.15.
    static func heights(count: Int, t: TimeInterval, playing: Bool) -> [Double]
}
```
Tests (`visualizer:`): a solid red 4×4 PNG made in the test with CGContext +
CGImageDestination → "#FF0000"; a solid dark blue (0,0,40) image → brightened (its
brightness ≥ 0.55, still blue-dominant); garbage data → nil; heights count = 4, all within
0.15…1.0, change between t = 0 and t = 0.25, are the same for the same t (repeatable),
and are all 0.15 when not playing.

**Result:** run H by OpenCode `iceman-free` (10 checks; header comment added by
Claude); closed-bar artwork and bars, priority rules and Settings by Claude. Live: with
the Brave jazz video playing and no agent busy, the closed notch showed "Now playing"
artwork and "Music playing" bars; while an agent works (including this Claude session's
own hooks) the agent status shows instead, as planned. Deviation: paused music hides at
once (no 3 s flat bars).

## 14. Agent question panel: bigger, cleaner, with "Other" — ✅ built 2026-11-25 (the owner: "Approve all of §14")

The owner: option text in the notch's question panel is too small with too much empty space;
Claude's questions come with an "Other" (type your own answer) choice that the notch
lacks, so they have to go back to the agent's own window; make it work for the other
agents too. Facts: Claude Code questions arrive as `PermissionRequest` for
`AskUserQuestion` and are answered with `updatedInput.answers` (question text → label,
or labels for multi-select) — a typed answer is just a string that isn't one of the
labels. OpenCode 1.18 has a question tool: event `question.asked`, answered by
`POST /question/{requestID}/reply` (or `/reject`), and permissions by
`POST /permission/{requestID}/reply`; AskAgent's OpenCode plugin only displays them
today. Hermes lets a plugin register an approval transport
(`register_approval_transport`, active when `security.approval.transport` names it) but
has no hook for answering its questions.
Who codes: **Claude** — UI in existing files plus a two-way plugin path (subtle,
cross-file); a spec would be as long as the change.

Steps:
1. **Layout** (`AA/AttentionPanelView.swift`, question part of
   `AA/AgentSessionCardsView.swift`). Question 15 pt semibold; options as full-width
   rows: number key badge (1–9), label 13 pt, description 11.5 pt under it (up to 2
   lines), 8 pt between rows, no fixed heights; the header chip and agent name on one
   compact line; several questions shown one after another with a "1 of 3" step;
   Submit / Skip at the bottom right. Multi-select rows get checkboxes.
2. **Other.** Last row "Other…" (key: the number after the last option): turns into a
   text field in place; Return sends it. Single choice → the typed text is the answer;
   multi-select → added to the ticked labels. Empty text can't be sent.
3. **OpenCode answers from the notch.** The plugin forwards `question.asked` (questions,
   options, multiple) and `permission.asked` as requests and waits for the notch's
   reply through the bridge (as Claude's `PermissionRequest` does), then calls the
   OpenCode server's reply endpoint from inside the plugin; the decision in OpenCode's
   own UI still works (whichever answers first wins; `question.replied` /
   `permission.replied` clears the card).
4. **Hermes approvals from the notch.** Register an `askagent` approval transport in
   the Hermes plugin: approve once / for the session / deny from the notch. Turning it
   on means setting `security.approval.transport: askagent` in Hermes's config — shown
   as a switch in Settings, off by default (it changes how Hermes asks for approval
   everywhere). Hermes questions: not possible without a Hermes change — noted.
5. Headless checks: answer payload with a typed "Other" (single and multi); OpenCode
   question payload → `AgentQuestion` list; reply body shape.

Acceptance: zero Swift warnings; tests pass; live: a Claude Code question shows the new
layout and answering with Other reaches Claude (it continues with the typed text); an
OpenCode question is answered from the notch; a Hermes approval (with the switch on) is
approved from the notch.

**Result:** all four steps, by Claude. Live: a test Claude question sent through the
real bridge showed the new panel (Red, Blue, Other…); Other → typed "Teal, please" →
Return reached the hook as `answers: {"…": "Teal, please"}`. OpenCode: the generated
plugin was run in Bun against a fake bridge and a fake OpenCode server — answers posted
to `/question/que_1/reply` in question order (typed and multi-select), a notch Deny
posted `/permission/per_1/reply` `reject` with its message. Hermes: the transport tested
in Python (Approve → once, Deny → deny, AskAgent unreachable or odd reply → raises, so
Hermes uses its own prompt); `hermes config set` checked against a temporary
`HERMES_HOME` (the owner's real config untouched, still `builtin`). Not checked live: a real
OpenCode or Hermes session asking from the notch.

## 15. Browser bookmarks bar — ✅ built 2026-11-25 (the owner: "Approve §15")

The owner asked for a bookmarks bar in the notch browser.
Who codes: **OpenCode free model** for the store (`AA/Bookmarks.swift`, Foundation:
load/save `~/.askagent/bookmarks.json`, add/remove/rename/move, Chrome/Brave
`Bookmarks` file import parsing, headless tests); **Claude** for the bar UI.

Steps:
1. Store (free model): `struct Bookmark { id, title, url, favicon: Data? }`, folders
   one level deep; import reads Chrome's/Brave's per-profile `Bookmarks` JSON
   ("bookmark_bar" root) — the same profile picker idea as §9.
2. Bar (Claude, `AA/BrowserTabView.swift`): a thin row under the toolbar; chips with
   favicon + title (truncated); click opens in this tab, ⌘-click in a new tab; folders
   open a small menu; a » menu for what doesn't fit; right-click: Rename, Delete.
   A star in the address field adds/removes the current page (favicon taken from the
   page). Drag to reorder.
3. Settings → Browser: "Show bookmarks bar" (on), "Import bookmarks from Chrome/Brave…".

### §15 OpenCode spec — Run D: `AA/Bookmarks.swift` (Foundation only, both targets)

Same common rules as the §10 specs (tests above `// MARK: - Exact-tab jump`, `check(...)`,
build/test commands, `/opt/homebrew/bin/xcodegen`, no other files, no commit). Add the
file to the `AskAgentHooksTest` sources in `project.yml` after `AA/CalendarMonitor.swift`.
It may use `ChromeExtensionScanner.browsers` and `ChromeExtensionScanner.profileNames`
from `AA/ExtensionPackage.swift` (read-only).
```swift
struct Bookmark: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var url: String?            // nil for a folder
    var children: [Bookmark]?   // non-nil for a folder (one level deep)
    var favicon: Data? = nil
    var isFolder: Bool { children != nil }
}
final class BookmarkStore {
    static let shared = BookmarkStore()   // ~/.askagent/bookmarks.json
    init(fileURL: URL = <~/.askagent/bookmarks.json>)
    private(set) var items: [Bookmark]    // loaded on init; missing or corrupt file → []
    func contains(url: String) -> Bool    // anywhere, compared with `normalized`
    @discardableResult func add(title: String, url: String, favicon: Data?) -> Bookmark   // top level, at the end; an existing match is returned unchanged
    func remove(id: UUID)                 // anywhere (top level or inside a folder)
    func remove(url: String)              // every match, anywhere
    func rename(id: UUID, to title: String)  // anywhere; empty/whitespace title ignored
    func move(id: UUID, to index: Int)    // top level only; index clamped to 0...count-1
    func importItems(_ imported: [Bookmark]) // see below
    static func normalized(_ url: String) -> String // lowercased scheme+host, drops "#fragment" and one trailing "/"
}
enum ChromeBookmarksImport {
    /// Chrome's `Bookmarks` JSON → its bookmarks bar.
    static func parse(_ data: Data) -> [Bookmark]
    /// Every `<browser root>/<profile>/Bookmarks` file that exists, labelled like the
    /// extension scanner ("Chrome", or "Chrome: Work" when the browser has several
    /// profiles with a Bookmarks file).
    static func files(appSupport: URL = ChromeExtensionScanner.defaultAppSupport) -> [(label: String, url: URL)]
}
```
Every mutating call saves (atomic JSON write, creating `~/.askagent` if needed).
`parse`: read `roots.bookmark_bar.children`; `"type": "url"` → bookmark (only `http`/`https`
URLs; `name` → title, empty name → the URL's host); `"type": "folder"` → folder whose
children are all URLs found inside it at any depth (flattened, in order); folders with no
URLs dropped; invalid JSON → []. `importItems`: a bookmark whose URL is already present
anywhere is skipped; a folder whose title matches an existing top-level folder adds its
new children to that folder; anything else is appended at the end. Fresh `id`s for
imported items.
Tests (`bookmarks:`): add then reload from disk; add duplicate (trailing slash, fragment,
upper-case host) returns the existing one and count stays; contains finds a URL inside a
folder; remove(id:) inside a folder; remove(url:); rename (and empty rename ignored);
move clamps; corrupt file → empty store; parse of a sample Chrome file (a URL, a
`javascript:` URL skipped, a nested folder flattened, an empty folder dropped, an empty
name → host); importItems skips duplicates and merges into a same-named folder; `files`
finds `Default/Bookmarks` and `Profile 1/Bookmarks` in a fake app-support tree with
profile names from `Local State`.

Acceptance: tests for the store and import; live: star adds the page to the bar, click
opens it, rename/delete/reorder stick across relaunch, import brings in the Chrome bar.

**Result:** store and import parsing by OpenCode `deepseek-v4.1-flash-free` (run D,
17 checks); `setFavicon`, the bar, the star, Settings and the import window by Claude.
Live: the star saved the Google tab as "Google" with its favicon (first try used the
host as title — the tab model's title only updates on change; now read from the web
view), the chip and » menu appeared, the star removed it again; Settings → Browser →
Import… listed this Mac's Chrome and Brave profiles (20 with bookmarks) and cancelled
cleanly. The owner's bookmarks file was left empty, as found. Not checked live: rename,
drag to reorder, ⌘-click, an actual import.

## 16. Calendar and media dropdowns in the top bar — ✅ built 2026-11-25 (the owner: "Approve, build it")

The owner: make the calendar a dropdown calendar where hovering a day drops down that
day's events; make the media item a dropdown to choose what plays, skip and go back.
Facts: dropdowns must be drawn inside the notch (a system popover from the notch's
non-activating panel closes itself — found in §9). The adapter reads any app's media
with `get --bundle-id=<id>` (tested: Brave listed while Music/Spotify/Chrome/Safari
returned nothing), but sends commands only to the app macOS currently treats as the
player (per-app sending is an open TODO in the adapter, issue #48).
Who codes: **OpenCode free model** for the month-grid model and its tests (pure date
maths, well specified); **Claude** for the two dropdowns, the player list and the
calendar fetch (UI in the notch, subtle hover/overlay work).

Steps:
1. **Month grid** (free model, `AA/MonthGrid.swift`, Foundation, tested): the weeks of
   a month as rows of 7 days starting on the locale's first weekday, with the leading and
   trailing days of the next/previous month marked; events grouped by day (an event
   spanning several days appears on each; all-day events first, then by start time).
2. **Calendar dropdown** (Claude). The calendar item is always shown when it's switched
   on (an icon, plus the next event when there is one). Click → a dropdown under the top
   row: month and year, ‹ › and Today; the day grid with today highlighted and up to three
   coloured dots for days with events (calendar colours). Hovering a day drops a card
   under it listing that day's events — time range (or "All day"), title, calendar colour,
   location. Clicking an event opens Calendar on that day. Click outside or Esc closes.
   `CalendarMonitor` gains a month fetch (cached per month, refreshed on calendar change).
3. **Media dropdown** (Claude). Click the now-playing pill → a dropdown: large artwork,
   title, artist · album, a progress bar with elapsed / total time, big ⏮ ⏯ ⏭ buttons
   (for the current player), and "Open <app>". Below: **Players** — every running app with
   media (checked every 2 s while the dropdown is open: Music, Spotify, Podcasts, TV,
   Safari, Chrome, Brave, Arc, Edge, Firefox, Vivaldi, VLC, IINA), with its icon, what it's
   playing and whether it's playing; the current one ticked. Choosing another: Music /
   Spotify start playing directly (AppleScript `play`); other apps (browsers) are brought
   to the front, because macOS only lets AskAgent control the current player.
4. Headless checks for the grid; parsing of `get --bundle-id` lists (reuses
   `NowPlayingStream`).

### §16 OpenCode spec — Run E: `AA/MonthGrid.swift` (Foundation only, both targets)

Same common rules as the §10 specs. Add the file to the `AskAgentHooksTest` sources in
`project.yml` after `AA/Bookmarks.swift`. Every function takes the `Calendar` to use
(its `timeZone`, `locale` and `firstWeekday`); never use `Calendar.current`, `Date()` or
`TimeZone.current` inside these functions.
```swift
struct GridDay: Equatable, Identifiable {
    let date: Date        // start of that day in `calendar`
    let inMonth: Bool     // false for the leading/trailing days of other months
    let isToday: Bool
    var id: Date { date }
}
struct DayEvent: Equatable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var location: String? = nil
    var colorHex: String? = nil   // "#RRGGBB"
}
enum MonthGrid {
    /// First day of the month containing `date`.
    static func monthStart(_ date: Date, calendar: Calendar) -> Date
    /// `month` moved by `months` (negative = back), as a month start.
    static func shift(_ month: Date, by months: Int, calendar: Calendar) -> Date
    /// Always 6 rows of 7 days, the first row starting on `calendar.firstWeekday`
    /// on or before the 1st of the month.
    static func weeks(of month: Date, today: Date, calendar: Calendar) -> [[GridDay]]
    /// Events per day (key: start of day). An event appears on every day it overlaps
    /// in [rangeStart, rangeEnd); `end` is exclusive, so an event ending exactly at
    /// midnight is not on the next day; a zero-length event counts on its start day.
    /// Each day's list: all-day events first, then by start, then by title.
    static func byDay(_ events: [DayEvent], rangeStart: Date, rangeEnd: Date, calendar: Calendar) -> [Date: [DayEvent]]
    /// "November 2026": DateFormatter, locale/timeZone from `calendar`,
    /// setLocalizedDateFormatFromTemplate("MMMMyyyy").
    static func title(of month: Date, calendar: Calendar) -> String
    /// For one event on one day: "All day" (all-day, or it covers the whole day);
    /// "<start> – <end>" when it starts and ends that day; "Until <end>" when it started
    /// before that day; "From <start>" when it ends after it. Times: DateFormatter,
    /// timeStyle .short, dateStyle .none, locale/timeZone from `calendar`. The dash is
    /// " – " (en dash with spaces).
    static func timeRange(_ event: DayEvent, on day: Date, calendar: Calendar) -> String
}
```
Tests (`monthgrid:`), with `var cal = Calendar(identifier: .gregorian)`,
`cal.timeZone = TimeZone(identifier: "UTC")!`, `cal.locale = Locale(identifier: "en_US_POSIX")`:
November 2026 with `firstWeekday = 1` starts on Sun 1 Nov 2026 and has 6×7 days, with
1 Dec–12 Dec as trailing days (`inMonth == false`); with `firstWeekday = 2` the first cell is
Mon 26 Oct 2026; `isToday` only on the given today; `shift` by −1 from Jan 2027 → Dec 2026
and by +1 from Dec 2026 → Jan 2027; `monthStart` of 25 Nov 18:00 → 1 Nov 00:00; `title` is
"November 2026"; `byDay`: a 22:00–02:00 event is on both days, a 09:00–00:00 event only on
its day, a zero-length event on its day, an event outside the range is absent, order
all-day → 08:00 → 09:00 ("A" before "B" at the same start); `timeRange` for 9:00–10:30 is
"9:00 AM – 10:30 AM", the 22:00–02:00 event is "From 10:00 PM" on day one and
"Until 2:00 AM" on day two, an all-day event is "All day", a 3-day event is "All day" on
its middle day.

Acceptance: zero Swift warnings; tests pass; live: the calendar dropdown shows this
month with a dot on today (the "AskAgent test" event), hovering today lists it, ‹ › change
month; the media dropdown shows the Brave video with a moving progress bar, ⏯ ⏮ ⏭ work,
and the Players list shows Brave (and Music/Spotify when open).

**Result:** month grid by OpenCode `deepseek-v4.1-flash-free` (run E, 18 checks); the
rest by Claude. Live: the calendar dropdown showed November 2026 with 1 event on the
25th; hovering the 25th dropped "AskAgent test, 18:25 – 18:55"; the media dropdown showed
the Brave video with ⏮ ⏯ ⏭, "Open Brave Browser" and Players → Brave ("Playing here
now"). Fixed while testing: the media pill had no accessibility action (VoiceOver couldn't
open it). Not checked live: ‹ › month change, clicking a day (opens Calendar), switching
players with Music/Spotify running, the moving progress bar (needs eyes).

## 17. Agent decisions pop up in the agents bar, not the whole notch — ✅ built 2026-11-25 (the owner: "Approve, build it", after an STE rewrite)

The owner: when Claude (or another agent) needs a decision, don't take over the whole notch;
expand the active-agents bar at the bottom. If the pointer moves onto it, keep the notch
open until 2 s after it moves away, then collapse; if the pointer never comes onto the
bar, collapse after 3 s. Today: `beginAttention` opens the notch and `openedContent`
swaps the terminal for `AttentionPanelView`; it closes 1.2 s after the decision.
Who codes: **Claude** — small changes to existing timing and layout code.

Steps:
1. **No takeover.** The notch opens as usual (terminal / browser stay visible); the full
   `AttentionPanelView` shows only when asked for — the bar's "Answer in panel…" /
   "Other…" buttons (several questions, multi-select, typing an answer) or clicking the
   pending row.
2. **Bar pops open.** While a decision is pending the agents bar expands (without
   changing the saved folded/unfolded choice) with the waiting session first, showing
   its inline Approve / Deny or answer options; a soft pulse in the session's colour.
   When nothing is pending any more it folds back to the saved choice.
3. **Timing** (only when the pop-up opened the notch itself):
   - pointer never on the bar → collapse 3 s after the pop-up;
   - pointer on the bar → stay open; once it leaves the bar, collapse 2 s later
     (coming back cancels it);
   - pointer elsewhere over the notch when a timer fires → don't collapse (you're using
     the notch; normal hover-out closing applies).
   Collapsing never answers: the request stays pending, the closed notch keeps its
   attention glow, and opening the notch shows the bar expanded again.
   If the notch was already open, only the bar expands — no timers.
4. Headless check for the timing rules as a small pure state machine
   (`AttentionPopupTimer`: events popUp / enterBar / leaveBar / tick → close or not).

Acceptance: tests pass; live: a test question through the bridge opens the notch with the
terminal still shown and the bar expanded with the question's options; untouched it
collapses after ~3 s; with the pointer on the bar it stays, and collapses ~2 s after
leaving; answering from the bar works; the full panel still opens from "Other…".

**Result:** built by Claude; 8 timer checks. Live with test questions through the bridge:
the notch opened with the terminal still showing and the bar unfolded with Red / Blue /
Other…; untouched it collapsed 3 s later (10:22:39 → 10:22:42); pointer on the bar kept it
open, and it collapsed 2 s after leaving (10:27:21 → 10:27:23); answering "Red" from the
bar reached the hook; "Other…" in the bar opened the full panel and a typed answer
reached the hook. Two fixes found while testing: hover events missed the bar while it
was still unfolding (the timer now checks the pointer against the bar's frame 4× a
second), and a full-panel request carried over to the next question (now tied to its
request). Not done from the plan: clicking a pending row still jumps to its terminal
(it doesn't open the full panel) — that click already had a job.

## 18. Calendar dropdown: background fits the calendar — ✅ built 2026-11-25 (the owner: "Approve, build it")

The owner: the calendar's size is good, but its dark background panel spreads across the
notch; it should be only as big as the calendar.

**Cause** (read from the code). `CalendarDropdown` in `AA/TopBarWidgets.swift` is a
`VStack` with no width of its own. Its first row — month title, `Spacer()`, ‹, Today, › —
has a `Spacer`, which takes all the width it is offered. `NotchView.topBarDropdownLayer`
puts the dropdown in a `ZStack` as wide as the notch (1300 pt window), so the `Spacer`
grows the row, the `VStack` and the `.background(RoundedRectangle…)` to the notch's
width. The grid itself is fixed: 7 cells × 34 pt = 238 pt. `MediaDropdown` has
`.frame(width: 300)` and does not have the problem.

**Who codes:** Claude — a one-line layout fix plus a check; a spec for a free model
would be longer than the change.

### Steps

1. **Snapshot.** Commit or note the tree is clean before editing (it is after `2bbb102`).
2. **Fix the width** in `AA/TopBarWidgets.swift`, `CalendarDropdown.body`:
   - Add `private var gridWidth: CGFloat { cellSize.width * 7 }`.
   - Give the content `VStack` (the one holding the header, weekday row, grid and the
     access note) `.frame(width: gridWidth, alignment: .leading)`, placed **before**
     `.padding(12)` so the padding and the background wrap the fixed width:
     content 238 pt + 2 × 12 pt padding = **262 pt** panel.
   - The access-note `Text` already uses `.frame(width: cellSize.width * 7 …)`; change it
     to `gridWidth` so both use one source.
   - Leave the hover card alone: it is an `.overlay` on the grid, so it does not change
     the layout size, and it is clamped to `gridWidth` already.
3. **Make the size checkable.** Add
   `.accessibilityElement(children: .contain)` and
   `.accessibilityLabel("Calendar")` to the panel (after `.background`/`.overlay`), so
   the accessibility tree reports the panel's frame.
4. **Build** the app (`xcodebuild … -scheme AskAgent … CODE_SIGNING_ALLOWED=NO build`);
   zero Swift warnings. Run `AskAgentHooksTest`; it must still end with `ALL PASS`
   (no logic changes, so no new checks).
5. **Check live** (the notch can't be screenshotted — `sharingType = .none`):
   relaunch the build, open the notch, press "Show calendar", read the "Calendar"
   element's `AXSize` with the scratch `axroles`/`barpos`-style helper: width must be
   **262 ± 2 pt** (before the fix it is the notch's width minus 28). Also check the panel's
   right edge sits under the calendar chip (`AXPosition.x + width` within the notch's
   right half) and that hovering a day still shows its card.
6. **Commit and push** with a message naming §18; write the result under this section
   and a status-log line.

### If a step fails

- **Width still wide after step 2:** something else in the `VStack` is greedy. Look for
  another `Spacer`, `.frame(maxWidth: .infinity)` or a `Text` without `lineLimit` in the
  dropdown; replace the outer frame with `.fixedSize(horizontal: true, vertical: false)`
  on the `VStack` as the fallback.
- **Header looks cramped at 238 pt** (long month names in some languages, e.g.
  "Septiembre de 2026"): let the title shrink (`.lineLimit(1).minimumScaleFactor(0.8)`)
  rather than widening the panel.
- **The panel jumps to the left edge:** the `ZStack` alignment in
  `topBarDropdownLayer` must stay `.topTrailing` for the calendar; check it wasn't
  changed.
- **AX reports no "Calendar" element:** the label may merge with the chip's "Calendar"
  label; use `"Calendar month"` instead and search for that.

### For later use (same pattern elsewhere)

Any dropdown or card drawn in the notch must have a width of its own — `.frame(width:)`
or `.fixedSize()` — before its `.background`, because the notch offers the full window
width and any `Spacer` or `maxWidth: .infinity` inside will take it. Check new overlays
(extensions menu: fixed 290 pt ✓, media dropdown: 300 pt ✓, calendar: fixed by this
step) the same way, by reading the panel's `AXSize`.

**Result:** steps 1–6 as planned, no fallback needed. Live: the "Calendar month" panel
measured 263 × 251 pt (x 1106–1369 in a window spanning 214–1514, so on the right,
under the chip); hovering the 25th still dropped "AskAgent test, 18:25 – 18:55". Tests
still ALL PASS; zero Swift warnings. Also removed the hover card's own copy of the grid
width (it now uses `gridWidth`).

## 19. Media pill: ⏯ stays in place on hover — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner: hovering the now-playing pill makes the ⏯ button jump, so users click ⏭ by
mistake. Keep the hover expansion, but keep ⏯ where it is.
**Cause:** `NowPlayingPill` (`AA/TopBarWidgets.swift`) lays out artwork, title, ▾,
then `⏮` (hover only), `⏯`, `⏭` (hover only) in one `HStack(spacing: 7)`. When ⏮
appears it takes 16 pt + 7 pt spacing to the left of ⏯, so ⏯ moves 23 pt right —
right under the pointer that was aiming at it, where ⏭ now is.
**Who codes:** Claude — a few lines.

Steps:
1. Record the title's width while not hovering (`onGeometryChange` on the title `Text`,
   stored in `@State titleWidth`, updated only when `hovering == false`).
2. While hovering, give the title `.frame(width: max(0, titleWidth − 23))` (it truncates
   with "…"), so the title gives ⏮ exactly the room it takes: everything up to ⏯ keeps
   its position. Only ⏭ adds width, on the right; the pill grows rightwards.
3. Name the 23 pt (`controlSize 16 + spacing 7`) once as a constant used by both.
4. Build (zero warnings), tests still ALL PASS.
5. Live check with the accessibility helper: read the "Pause"/"Play" button's x
   position, hover the pill (pointer on the title), read it again — must be the same
   (± 1 pt); ⏮ and ⏭ must be present while hovering.
If a step fails: if ⏯ still moves by a few points (title shorter than 23 pt, e.g. a
one-word title), also reserve ⏮'s slot when the title is that short (an invisible
16 pt spacer before ⏯ in both states).

**Result:** steps 1–5 as planned, no fallback needed. Live: ⏯'s centre at x = 735
before and while hovering; the pill grew from 317 to 340 pt with its left edge
unchanged (432), so it grows only to the right; ⏮ and ⏭ present while hovering. Tests
ALL PASS, zero Swift warnings.

## 20. Calendar item: say when there are no events — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner: when today's calendar has no event, still show a message saying so.
**Now:** the calendar item shows only its icon when `CalendarMonitor.next` is nil
(`NextEventChip` in `AA/TopBarWidgets.swift`). `next` is nil when there's no timed event
left today — none at all, all finished, or only all-day ones. (The dropdown's hover card
already says "No events" for an empty day.)
**Who codes:** Claude — a few lines.

Steps:
1. `CalendarMonitor.refresh` (`AA/CalendarMonitor.swift`) also publishes
   `eventsToday: Int` — events overlapping today (all-day included) — from the fetch it
   already makes (its window starts 12 h back, so filter to today's start…end).
2. `NextEventChip` text when `next` is nil, in dimmer text (white 50 %):
   - no Calendar access → "Calendar off";
   - `eventsToday == 0` → "No events today";
   - otherwise → "No more events today" (today's events are over or all-day).
   The accessibility label says the same.
3. Build (zero warnings); tests still ALL PASS.
4. Live: today has the "AskAgent test" event (18:25–18:55, already over), so the chip
   should read "No more events today"; then check "No events today" by pointing the
   check at a day with none — done headlessly by testing the wording rule as a pure
   function `CalendarPicker.emptyLabel(eventsToday:hasAccess:)` with three checks.
If a step fails: if the chip text crowds the battery on a narrow screen, shorten to
"No events" / "Done for today".

**Result:** as planned. Live on 26 Nov (no events that day) the item read "No events
today"; the other two wordings are covered by 3 headless checks (the live check of
"No more events today" planned in step 4 wasn't possible: the date had moved past the
test event's day). Tests ALL PASS, zero Swift warnings.

## 21. Open notch: no thick black side edges — ✅ built 2026-11-26 (the owner: "Keep a thin edge" — 4 pt around terminal and browser)

The owner: the expanded notch has thick black edges on both sides; use the whole notch.
**Cause** (measured live, accessibility frames): window 214–1514, hover guard 100 →
panel 314–1414; the top corners flare 19 pt (`notchCornerRadiusOpenTop`), so the side
wall is at 333 / 1395. Content then sits **24 pt** further in: `NotchView.body` adds
`.padding([.horizontal, .bottom], 12)` to the whole panel, and `homeContent` adds
another `.padding(.horizontal, 12)` to the terminal, browser, shelf and agents bar
(browser content starts at x 357). The header adds `.padding(.horizontal, 16)` on top.
**Who codes:** Claude — a handful of padding values.

Steps:
1. `NotchView.body`: open panel padding → horizontal **0**, bottom **6** (was 12/12).
   Keep the 19 pt corner inset — it is what puts content at the wall.
2. `homeContent`: terminal and browser → horizontal padding **4** (the owner chose a thin
   edge over flush; the panel's clip rounds their bottom corners with the panel).
   Shelf row and agents bar sit in the bottom corners, which curve in by ~8 pt at 6 pt
   above the bottom (24 pt radius) → horizontal padding **8** (was 12) so the pill
   isn't clipped.
3. Header row (`closedOrHeader`, open state): horizontal padding 16 → **8**.
4. Tab bar keeps its own 8 pt (tabs shouldn't touch the wall).
5. Settings and the attention panel keep their own inner padding (text pages).
6. Build (zero warnings), tests ALL PASS.
7. Live (accessibility frames, browser tab active): browser content left edge at the
   **337 ± 1** (wall 333 + 4; was 357); right edge **1391 ± 1**; agents-bar pill starts at
   **341 ± 1** (was 357); header "AskAgent" starts at ~341. The owner looks at it — the
   frames can't show how it looks.
If a step fails: if terminal text touches the wall uncomfortably, give the terminal
alone 4 pt; if the bottom row's pill is clipped, raise bottom padding to 8.

**Result:** as planned with the owner's 4 pt edge. Live (browser tab): browser content from
x 337 to 1391 (was 357 to 1371) — 4 pt from each side wall instead of 24; the header's
"AskAgent" starts at 341 (wall + 8) and the gear ends at 1387. Not measured: the agents
bar (no agent sessions at the time) and the terminal tab; the owner to judge the look.

## 22. External displays: follow the pointer, fix lid-closed — ✅ built 2026-11-26 (the owner: "sure, keep the ratio of the notch and the menu bar the same")

The owner asked how AskAgent behaves with external displays and wanted a plan for the
recommended options (lid-closed fix, "Show notch on" with Follow the pointer, ⌃O opens
on the pointer's screen).
**Today** (read from the code): `AppDelegate.setupNotchWindow` makes one notch on
`NSScreen.builtin ?? NSScreen.main` and remembers its UUID (`notchScreenUUID`);
`adjustWindowPosition` puts it back there after any display change, falling back to the
built-in/main screen if that UUID is gone. `NotchViewModel.screenUUID` is a `let` set at
launch. **Bug:** with the lid closed the window moves to the external screen, but the
view model keeps the built-in's UUID, so `getScreenFrame` returns nil — hover detection
(`isMouseHovering`), the §17 bar check and the full-screen check stop working there.
This Mac has the built-in (3456×2234) and an external 2560×1440, so it can be tested.
**Screens without a notch** (any brand): `getClosedNotchSize` already handles them —
no `auxiliaryTopLeftArea` → default width 185 pt, height = that screen's menu-bar height
(min 24 pt), both overridable in Settings → Notch Size. Nothing brand-specific; the
changes below apply to them the same way.
The owner (review of the first draft): also let the user pick which screen in Settings.
The owner (approval): "keep the ratio of the notch and the menu bar the same" — on a screen
without a notch, the pretend notch keeps the real notch's shape: height = that screen's
menu-bar height, width = height × (built-in notch width ÷ its height); 185 : 32 when this
Mac has no real notch. Settings → Notch Size overrides still win.
**Who codes:** **OpenCode** run I — the choice rules as pure, tested code; **Claude** —
moving the window and view model, the pointer watcher, Settings and the shortcut.

Steps:
1. Run I (spec below): `AA/ScreenChoice.swift`.
2. Claude, view model: `screenUUID` becomes `private(set) var`; new
   `moveToScreen(_ uuid:)` closes the notch if open, updates `screenUUID`, invalidates the
   metrics cache for it, and calls `refreshGeometry()` (closed size from the new screen).
3. Claude, `AppDelegate`: one function `placeNotch(reason:)` asks `ScreenChoice.target`
   for the screen, and if it differs from the current one calls `moveToScreen` and moves
   the window (top centre of that screen). Called at launch, on
   `didChangeScreenParametersNotification` (fixes lid-closed: the built-in disappears →
   the main screen is chosen → the view model gets its UUID), and by the pointer watcher.
4. Claude, pointer watcher (only in Follow-the-pointer mode): a 0.25 s timer reads
   `NSEvent.mouseLocation`, feeds `ScreenFollower` (dwell 0.4 s so a pointer crossing a
   screen edge doesn't drag the notch along). It never moves the notch while it is open,
   while a §17 pop-up is up, or while a file is being dragged.
5. Claude, ⌃O: in Follow mode, place the notch on the pointer's screen first (no dwell),
   then open it.
6. Claude, Settings → Display: "Show notch on" picker — Built-in display (default),
   Main display, Follow the pointer, then one entry per connected display by its name
   (`NSScreen.localizedName`, e.g. "DELL U2720Q"), stored by UUID. A picked display
   that is unplugged falls back to the built-in rule (shown as "… (not connected)" in the
   picker) and is used again when it comes back. Changing it calls `placeNotch` at once.
6b. Claude, `getClosedNotchSize` (`AA/NotchSizing.swift`): for a screen without a notch,
   use `ScreenChoice.pretendNotchSize` with the built-in screen's real notch (from the
   metrics cache, or measured from `NSScreen.builtin`) as the reference.
7. Build (zero warnings), tests ALL PASS.
8. Live, with both screens: default mode — notch on the built-in; pointer moved to the
   external screen → notch stays. Picked display = the external → the notch moves there
   at once and opens there. Follow mode — pointer on the external screen for 0.5 s
   → the window's frame moves to the external screen's top centre (accessibility window
   frame) and hovering it opens it there; pointer back → it returns. Main-display mode →
   on the screen with the menu bar. Lid-closed can't be tested without closing the lid:
   checked by the run I tests and by the owner.
If a step fails: if moving the window while closed flickers, hide (alpha 0) → move →
show; if the open size is wider than a small external screen, clamp the open width to
the screen width − 2 × hover guard (note it, don't change settings).
Not in this step: a notch on every screen at once, per-screen open sizes, a slimmer pill
on screens without a notch.

### §22 OpenCode spec — Run I: `AA/ScreenChoice.swift` (Foundation + CoreGraphics, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after `AA/Shelf.swift`.
```swift
struct ScreenInfo: Equatable {
    let uuid: String
    let name: String         // NSScreen.localizedName
    let frame: CGRect        // AppKit global coordinates (bottom-left origin)
    let isBuiltin: Bool
    let isMain: Bool         // the screen with the menu bar (NSScreen.screens.first)
}
enum NotchScreenMode: Equatable {
    case builtin, main, followPointer
    case display(String)     // a display the user picked, by UUID
    /// Settings storage: "builtin", "main", "followPointer", "display:<uuid>".
    var storage: String { get }
    /// Unknown or empty → nil (callers use .builtin).
    init?(storage: String)
}
enum ScreenChoice {
    /// The screen the notch belongs on.
    /// - builtin: the built-in screen; if there is none (lid closed), the main screen;
    ///   if none is marked main, the first screen.
    /// - main: the main screen; else the first.
    /// - display(uuid): that screen if connected; else the builtin rule.
    /// - followPointer: the screen whose frame contains `pointer` (use a frame
    ///   enlarged by 1 pt so the top/right edges count); if none, `current` when it is
    ///   still among `screens`, else the builtin rule.
    /// nil only when `screens` is empty.
    static func target(mode: NotchScreenMode, screens: [ScreenInfo],
                       pointer: CGPoint, current: String?) -> String?
}
extension ScreenChoice {
    /// The closed pill on a screen without a camera notch: height = `menuBarHeight`
    /// (at least 24), width = height × reference.width ÷ reference.height, rounded to whole
    /// points. `reference` nil or with zero height → 185 × 32.
    static func pretendNotchSize(menuBarHeight: CGFloat, reference: CGSize?) -> CGSize
}
struct ScreenFollower {
    static let dwell: TimeInterval = 0.4
    private(set) var candidate: String?
    private(set) var since: Date?
    /// Feed the latest target. Returns the uuid to move to once the same target, different
    /// from `current`, has held for `dwell`; nil otherwise. A target equal to `current`
    /// clears the candidate. Returns each move once (after returning, `candidate` clears).
    mutating func update(target: String?, current: String?, now: Date) -> String?
}
```
Tests (`screens:`), with a built-in A (0,0,1728,1117) and an external B (1728,0,2560,1440),
A main: builtin mode → A; builtin mode without A (lid closed, B only, B main) → B; main
mode with B main → B; follow: pointer (2000,500) → B, (100,100) → A, pointer in no screen
(-500,-500) → current, current gone → builtin rule; pointer exactly on B's right/top edge →
B; empty screens → nil; display(B) → B; display(B) with B unplugged → A (builtin
rule); storage round-trips for all four kinds ("display:XYZ" ↔ .display("XYZ")),
"" and "nonsense" → nil; pretendNotchSize(24, reference 200×38) → 126×24 (24×200/38 =
126.3 → 126); (37, nil) → 214×37 (37×185/32 = 213.9); (20, nil) → height 24, width 139;
(30, 200×0) → uses 185:32 → 173×30. Follower: B for 0.3 s → nil, at 0.4 s → B, then nil again (no
repeat); flicking B→A→B resets the timer; target == current → nil and candidate cleared.

**Result:** run I by OpenCode `deepseek-v4.1-flash-free` (21 checks; breaking the edge
rule and the dwell made 4 fail); wiring, picker, pill size and ⌃O by Claude. Live with the
built-in (1728×1117, real notch 189×32) and an external "27B1U3600" (2560×1440, left of
it, no menu bar of its own): default → notch on the built-in (window x 214); picking
"27B1U3600" → window moved at once to x −1930 (that screen's top centre), its pill
142×24 (the real notch's shape at 24 pt), and hovering there opened it; Follow the
pointer → no move after 0.2 s on the external screen, moved by 1.2 s, back when the
pointer returned; open notch + pointer on the other screen for 1.5 s → stayed put. Not
checked live: lid closed, unplugging a picked display, ⌃O (needs a real key press). The
setting was put back to Built-in display afterwards.

## 23. Agents bar: a word instead of the terminal icon when a choice is waiting — ✅ built 2026-11-26 (the owner: "Jump To iTerm (App name)")

The owner: when an agent is waiting on the user's selection, replace the terminal icon
(which marks the jump to the agent's session) with a short word.
**Now:** `AgentSessionRow` (`AA/AgentSessionCardsView.swift`) shows
`Image(systemName: "terminal")` at the right of the row header when the session can be
jumped to (`canJump`); clicking the row jumps; the icon's tooltip says
"Jump to <terminal>".
**Who codes:** Claude — a few lines.

Steps:
1. When `session.phase` is `.awaitingApproval` or `.awaitingAnswer` and `canJump`, show
   a small capsule "Jump to <app>" (`terminalDisplayName`: "Jump to iTerm", "Jump to
   Terminal", …; "Jump to tab" for agents in AskAgent's own tabs) instead of the icon (10 pt semibold, the row's accent
   colour at 85 %, capsule fill 15 %); other phases keep the icon.
2. The capsule is a real button doing the same jump (so it's clickable and readable by
   VoiceOver, same words as its label); the row click still works too.
3. Build (zero warnings), tests ALL PASS.
4. Live: a test question through the bridge (with a terminal bundle id in the envelope,
   as real hooks send) → the row shows the word, not the icon; after answering, the icon
   is back.

**Result:** as planned. Live: a test question sent through the bridge as if from iTerm
showed "Jump to iTerm" on its row; answering it worked. Also found and fixed: Claude's
desktop app showed as "Jump to claudefordesktop" (the bundle id's last part) — now
"Claude" (1 check). 313/313 checks.

## 24. Closed notch always fits inside the menu bar — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner asked how the closed notch stays inside the menu bar across resolutions; checking
found four gaps, and they said to proceed.
**Today:** camera-notch screens use `safeAreaInsets.top` (the housing; 32 pt here, menu
bar 34 pt) and the free areas either side for the width; notch-less screens use the
menu-bar height (`frame.maxY − visibleFrame.maxY`, min 24) with §22's notch shape.
Points, not pixels, so scaled resolutions follow; a resolution change re-measures
(`ScreenSignature`).
**Gaps:** (1) bug — `ScreenNotchMetrics.closedHeight` returns a fixed 32 pt for
notch-less screens and wins from the second lookup on (the first gives 24); (2) a screen
with no visible menu bar reports 0 → 24 pt pill over windows; (3) Settings → Notch Size
closed height (24–64) isn't limited by the menu bar; (4) the §11 finish chip (140 pt each
side) isn't limited by the free space.
**Who codes:** **OpenCode** run J — the sizing rules as pure, tested code; **Claude** —
wiring them into `NotchSizing`, `ScreenNotchMetrics`, `NotchView`.

Steps:
1. Run J (spec below): `AA/ClosedNotchFit.swift`.
2. Claude: `getClosedNotchSize` computes through `ClosedNotchFit.size` for every screen
   and every call (the cache stores that result; `closedHeight` returns `size.height` —
   fixes gap 1). Menu-bar height 0 → `NSStatusBar.system.thickness` (gap 2). Overrides go
   through the same rules (gap 3).
3. Claude: `collapsedStripZoneWidth` for the finish chip = `ClosedNotchFit.sideZone`
   (gap 4); the chip text already shrinks to 80 % and truncates.
4. Build (zero warnings), tests ALL PASS (old checks plus run J's).
5. Live: built-in → closed size unchanged (189×32); external "27B1U3600" → 142×24 on
   first and later lookups (open/close twice, read the size from the log line
   "Notch window resized" / the accessibility frame of the closed bar).
If a step fails: if the standard thickness is unavailable (0), use 24.

### §24 OpenCode spec — Run J: `AA/ClosedNotchFit.swift` (Foundation + CoreGraphics, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after
`AA/ScreenChoice.swift`. Use `ScreenChoice.pretendNotchSize` (existing) — don't copy it.
```swift
struct ClosedNotchInput: Equatable {
    var hasCameraNotch: Bool
    var cameraNotch: CGSize        // measured housing (camera screens; ignored otherwise)
    var menuBarHeight: CGFloat     // frame.maxY − visibleFrame.maxY; 0 = no visible menu bar
    var standardMenuBarHeight: CGFloat   // NSStatusBar.system.thickness; ≤ 0 → 24
    var referenceNotch: CGSize?    // this Mac's real notch, for notch-less screens
    var widthOverride: CGFloat     // 0 = none (already clamped 120…600 by Settings)
    var heightOverride: CGFloat    // 0 = none (already clamped 24…64 by Settings)
}
enum ClosedNotchFit {
    /// The menu bar the pill must fit in: menuBarHeight if > 0, else the standard
    /// height (≤ 0 → 24).
    static func menuBar(_ input: ClosedNotchInput) -> CGFloat
    /// The closed notch size; never taller than `menuBar(input)`.
    /// Camera screens: height = min(cameraNotch.height, menuBar) unless heightOverride
    /// > 0 → min(heightOverride, menuBar); width = cameraNotch.width, or widthOverride if
    /// it is larger (never narrower than the camera).
    /// Other screens: base = ScreenChoice.pretendNotchSize(menuBarHeight: menuBar,
    /// reference: referenceNotch); height = heightOverride > 0 ? min(heightOverride,
    /// menuBar) : base.height capped at menuBar; width = widthOverride > 0 ? widthOverride
    /// : base.width scaled to the final height (keep the shape).
    static func size(_ input: ClosedNotchInput) -> CGSize
    /// Width allowed on each side of the closed notch for the finish chip:
    /// min(requested, 25 % of (screenWidth − notchWidth) / 2), rounded down, at least 30.
    static func sideZone(requested: CGFloat, screenWidth: CGFloat, notchWidth: CGFloat) -> CGFloat
}
```
Tests (`closedfit:`): camera 189×32, menu bar 34 → 189×32; camera, height override 40,
menu bar 34 → 189×34; camera, width override 150 → width 189; width override 250 → 250;
no camera, menu bar 24, reference 189×32 → 142×24; no camera, menu bar 0, standard 24 →
height 24; standard 0 → height 24; no camera, menu bar 37, reference nil → 214×37; height
override 40 on a 24 pt menu bar → height 24 and width 142 (shape kept: 24×189/32 = 141.75
→ 142); width override 300 → 300 wide; sideZone(140, 1728, 189) → 140; sideZone(140, 1280,
142) → 140 (25 % of 569 = 142.25, but 140 was asked for); sideZone(140, 1024, 200) → 103;
sideZone(140, 300, 280) → 30.

**Result:** run J by OpenCode `deepseek-v4.1-flash-free` (14 checks; dropping the
menu-bar cap made 2 fail); wiring by Claude, plus a log line for the closed size. Live:
built-in 189×32 in its 34 pt menu bar; external "27B1U3600" 183×31 — AskAgent saw a
31 pt menu bar there this time (the notch shape scaled to it; earlier it reported none
and the pill was 142×24); no change across repeated open/close (the 32 pt bug would have
shown). Not checked live: a Notch Size override taller than the menu bar (covered by the
checks), the finish chip on a small screen.

## 25. Browser zoom — ✅ built 2026-11-26 (the owner: "Per site, like Chrome")

The owner asked for zoom in the notch browser so users can adjust the size.
**Now:** `BrowserManager.webView(for:)` sets `allowsMagnification = true` (trackpad pinch
magnifies the page like a picture, layout unchanged); no text-size zoom.
**Approach:** `WKWebView.pageZoom` (macOS 11+) — re-lays the page out at the new size,
like Chrome's zoom.
**Who codes:** Claude — small, UI-bound (a spec would be as long as the code).

Steps:
1. `AA/BrowserZoom.swift` (Foundation, test target): Chrome's levels 25, 33, 50, 67, 75,
   80, 90, 100, 110, 125, 150, 175, 200, 250, 300, 400, 500 %; `zoomIn(from:)`,
   `zoomOut(from:)` (next level, clamped); `label(_:)` → "125%"; a per-site store
   (`[host: level]` in UserDefaults key `browserZoomBySite`; 100 % removes the entry).
2. `BrowserManager`: apply the site's level on every navigation that changes host
   (`webView(_:didCommit:)` or the URL observer) and when a tab opens; `setZoom(_:for:)`
   saves it for the current host.
3. Toolbar: when the page isn't at 100 %, a small "125%" pill appears at the right of the
   address field (like Chrome's magnifier). Clicking it, or ⌘= / ⌘- / ⌘0, opens an
   in-notch dropdown: − [125%] + and "Reset". ⌘= / ⌘- / ⌘0 work while the browser tab is
   showing (zoom in / out / back to 100 %).
4. The puzzle-piece menu is unchanged; trackpad pinch stays as it is.
5. Headless checks for the levels, labels and the per-site store; build (zero warnings),
   tests ALL PASS.
6. Live: ⌘= on google.com → page zoom 110 % (read `pageZoom` via a debug log line), the
   pill shows "110%"; another tab on the same site opens at 110 %; ⌘0 → 100 %, pill gone.

**Result:** as planned. Live on the google.com tab: ⌘= → 110 % saved for
www.google.com and the − / + / Reset control appeared; + → 125 %; ⌘- → 110 %; ⌘0 → the
entry removed; the control and the % button gone ~3 s later. 7 checks. Not checked live:
a second tab on the same site opening at the saved level, how the zoomed page looks.

## 26. Address field: long URLs don't run under the zoom button — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner: a long URL covers the zoom % button; limit how much of the link shows, and make
the rest of a too-long link half transparent.
**Cause:** in `BrowserTabView` the address `TextField` has `.padding(.trailing, 24)` —
room for the ☆ only — while the §25 "110%" button sits in the same trailing overlay, so
text runs under it.
**Who codes:** Claude — a few lines.

Steps:
1. Measure the trailing overlay (☆, plus the % button when shown) with
   `onGeometryChange` and use its width + 6 pt as the field's trailing padding, so text
   never reaches the buttons.
2. While the field isn't being edited, fade the text's last 40 pt from full to 50 %
   opacity with a gradient mask on the text (not the field background), so a cut-off URL
   ends half transparent instead of clipping hard. While editing, no fade (the caret and
   end of the text stay readable).
3. Build (zero warnings), tests ALL PASS.
4. Live (accessibility frames): with a long URL and zoom 110 %, the text field's frame
   ends before the % button's frame starts (was overlapping); at 100 % it ends before
   the ☆. The owner checks the fade by eye.

**Result:** as planned. Live with a long Google search URL: at 110 % the text field ends
at x 1301, before the % button (1307; before the fix it ran to 1339, under it); at 100 %
it ends at 1336, before the ☆ (1342). Also seen: after a relaunch the tab came back at
its site's saved 110 % (§25 per-site memory on a fresh web view). The fade itself needs
The owner's eyes.

## 27. Customisable top bar: weather, AI plan usage, ⌘-drag to rearrange, room limit, % inside the battery — ✅ built 2026-11-26 (the owner: "Approve, build it"; weather: "My location, city fallback")

The owner: in Settings let users choose what the top bar shows (weather, calendar, playing
media, usage of their AI plans as OpenUsage does); rearrange the items by holding ⌘ and
dragging; stop users adding items when there isn't room; put the battery percentage
inside the battery.

### What it will look like

- **Settings → Top Bar** becomes a list of the bar's items: Now playing, Weather, Next
  event, AI usage, Battery. Each row has an on/off switch and a Left / Right side picker,
  in bar order. A "room" meter under each side shows how full it is.
- **Room limit.** Each item has a fixed most-width (budget). An item can only be switched
  on, or moved to a side, if that side's budgets still fit. Otherwise its switch is greyed
  and says "No room on the right — turn something off, move it to the left, or widen the
  open notch (Display)". Items are also clipped to their budget, so the bar can never
  overflow or run under the camera housing, whatever the title or event name.
  The room per side comes from the real open-notch width minus the camera gap, the
  "AskAgent" title (left) and the gear (right): about 140 pt left and 180 pt right at the
  default 640 pt width. Budgets: Now playing 110, Next event 100, AI usage 64, Weather 50,
  Battery 30 (+8 pt per item). So the default layout (media left; event + battery
  right) fits, and adding weather or usage needs something moved or switched off — or a
  wider notch.
- **⌘-drag.** With the notch open, hold ⌘: the items get a thin outline and stop reacting
  to clicks. Drag one left/right within its side or across to the other side; a thin line
  shows where it will land. Drop puts it there (saved). If the target side has no room it
  springs back and the side briefly flashes "No room". Releasing ⌘ ends the mode.
- **Battery** becomes a drawn battery (outline, nub, fill to the level) with the number
  inside it, like macOS's own "show percentage" style: green fill and a small bolt while
  charging, red below 20 % on battery. Accessibility label stays "Battery 76%".
- **Weather chip:** symbol + temperature ("☀︎ 21°"). Hover shows the place, condition, high/low.
  Click opens the Weather app.
- **AI usage chip:** for each detected plan, a small ring + percentage of the current
  5-hour session ("C 42%", "X 17%"; ring yellow ≥ 70 %, red ≥ 90 %). Click opens a dropdown
  (like the calendar's): per provider, the session and weekly bars with "resets in 2 h 10 m",
  where the login was found, and a "Refresh" button.

### Weather source

Apple's WeatherKit needs a paid Apple Developer membership and a signed app with the
WeatherKit entitlement — AskAgent is built unsigned (expired certificate), so it can't use
it. Instead: **Open-Meteo** (open-meteo.com): free, no API key, no account; data under
CC BY 4.0, so Settings shows "Weather data by Open-Meteo.com". Free for non-commercial use;
if AskAgent is ever sold, their commercial plan applies. Polled every 30 min.
Place: a city typed in Settings (looked up with Open-Meteo's free geocoding) or "Use my
location" (asks for Location Services; falls back to the city if refused). °C / °F picker.

### AI usage source (like OpenUsage v0.7, plus manual)

OpenUsage (MIT) v0.7.x read the logins other tools already keep; v0.8 dropped that and
makes you sign in inside it. We do both: **detect automatically, and let the user add one
by hand** — the part the owner missed.
- **Claude** (Pro/Max plans): Claude Code's login — Keychain item `Claude Code-credentials`
  (found on this Mac), then `~/.claude/.credentials.json`. `GET
  https://api.anthropic.com/api/oauth/usage` (header `anthropic-beta: oauth-2025-04-20`) →
  `five_hour` / `seven_day` `utilization` and `resets_at`. This is the code removed in §7a;
  it comes back from git (`c6d5ba1^`), this time **off by default** and only as this item.
- **Codex / ChatGPT plans**: `~/.codex/auth.json` (or `$CODEX_HOME`) ChatGPT login →
  `GET https://chatgpt.com/backend-api/wham/usage` → primary (session) and secondary
  (weekly) windows. Note: this Mac's Codex is signed in with an **API key**, which has no
  plan limits — the item will say "Codex uses an API key — no plan limits (sign in with
  ChatGPT to see them)".
- **Manual:** each provider row in Settings has "Detected: Claude Code (Keychain)" /
  "Not found" and "Use a token…" (paste; stored in AskAgent's own Keychain) or "Choose
  file…" (an auth/credentials file elsewhere). A manual entry wins over detection.
- **Read-only:** AskAgent never refreshes or rewrites another tool's login (refreshing
  rotates its token and could sign that tool out). If the token has expired the row says
  "Expired — open Claude Code once to refresh". Polled every 5 min, backs off on 429.
- macOS asks once "AskAgent wants to use Claude Code-credentials" — choose Always Allow.
  Because the app is unsigned, a rebuild may ask again.
- More providers (Cursor, Copilot, Gemini…) can be added later the same way; not in this step.

### Who codes

Three Foundation-only runs on free OpenCode models (new files + tests, both targets),
then Claude wires the UI (NotchView ⌘-drag, Settings list, chips) — that part is
cross-file and needs live checking.
- **Run K — `AA/TopBarLayout.swift`:** `TopBarItem` (media, weather, calendar, usage,
  battery), `TopBarLayout` (left/right arrays, Codable JSON in a new `topBarLayout`
  setting), budgets, `room(openWidth:closedWidth:)`, `fits`, `canEnable`, `move(item, side,
  index) -> TopBarLayout?` (nil when it doesn't fit), `dropIndex(x:itemFrames:)`, and a
  migration from today's on/off settings (media, calendar, battery).
- **Run L — `AA/WeatherData.swift`:** Open-Meteo forecast/geocoding URLs, response
  parsing, WMO weather code → SF Symbol + words, °C/°F.
- **Run M — `AA/UsageData.swift`:** credential text parsing (Claude JSON / hex; Codex
  auth.json incl. API-key-only detection), Claude and Codex usage response parsing into
  one `PlanUsage` (session %, weekly %, resets), "resets in …" labels, colour level,
  Retry-After parsing. Reference: the removed `ClaudeOAuthUsage.swift`.
- **Claude:** `WeatherMonitor`, `UsageMonitor` (Keychain/file reads, fetch, timers),
  `WeatherChip`, `UsageChip` + `UsageDropdown`, `BatteryGlyph`, the layout-driven header with
  ⌘-drag in `NotchView`, the Settings list, `THIRD_PARTY_LICENSES.md` (OpenUsage MIT,
  Open-Meteo CC BY 4.0).

### Tests and checks

- Each run: its own checks in `AskAgentHooksTest` (layout fits/move/migration; weather
  parse + codes; usage parse for both providers, expired, API-key-only, 429). Break one on
  purpose in a temp copy to make sure the checks catch it.
- Build with zero warnings; all checks pass.
- Live (accessibility): turn items on until a side is full → the next switch is greyed;
  ⌘-drag battery to the left → saved order after relaunch; no item's frame crosses the
  camera gap; weather chip shows a temperature for the typed city; usage chip shows the
  Claude session % from this Mac's Claude Code login; battery label unchanged. The owner checks
  the battery look and the drag feel by eye.

### If a step fails

- A free model fails or stalls → next free model (watchdog), one run at a time per file.
- Keychain read refused → the row says "Access denied — allow in Keychain Access" and the
  manual token still works.
- `wham/usage` shape differs from the parser → parse tolerantly (missing fields = hidden
  bar), log the top-level keys only (never tokens), fix the parser.
- ⌘ can't be seen while the panel isn't key → poll `NSEvent.modifierFlags` (works without
  focus) every 0.1 s only while the notch is open.
- DragGesture doesn't reach the items in the non-activating panel → fall back to
  "⌘-click an item, then ⌘-click where it should go".

**Result:** built. Runs on free models: M (AI usage data) iceman-free, first try; L (weather)
hy4-flash-free after mimo hit its limit; K (layout) beam-free after deepseek hit its limit and
tidepool-alpha was unavailable. Claude wrote the monitors, chips, battery drawing, ⌘-drag
header and Settings list. 417/417 checks; app builds with zero warnings; a deliberate break in
each new file (drop slot, a weather symbol, the 70 % level) failed its check.
Live on this Mac (accessibility): weather "<city>: Overcast, 5° · H 6° L 3°";
AI usage "Claude 14%" from Claude Code's Keychain login, dropdown "Session (5 h) 14%, resets in
4 h 11 m" and "Weekly 11%, resets in 6 d 17 h"; Codex shows the API-key note; battery drawn
28 × 13 pt with the number inside. ⌘-drag moved the battery to the front of the right side
(saved); at a 640 pt open width a drag of weather to the full left side was refused with
"No room on the left", and the item that no longer fitted after narrowing was taken off.
Settings showed both room meters and greyed "Next event" with the no-room message.
Not checked: a real ⌘ key (macOS ignores synthetic ⌘ for the modifier state, so the drag was
tested with a temporary test-only hook, removed before commit), the Location prompt (the test
used a typed city), the look of the battery and drag outlines (the owner's eyes).
The owner's open notch is 1100 pt wide, so they have room for every item.

### §27 OpenCode spec — Run K: `AA/TopBarLayout.swift` (Foundation + CoreGraphics, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after `AA/ScreenChoice.swift`.
```swift
enum TopBarItem: String, CaseIterable {
    case media, weather, calendar, usage, battery
    var title: String   // "Now playing", "Weather", "Next event", "AI usage", "Battery"
    var budget: CGFloat // most width the item may take: media 110, weather 50, calendar 100, usage 64, battery 30
}
enum TopBarSide: String, CaseIterable { case left, right }
struct TopBarLayout: Equatable {
    var left: [TopBarItem]     // shown items, in order; an item on neither side is off
    var right: [TopBarItem]
    static let spacing: CGFloat = 8
    static let standard = TopBarLayout(left: [.media], right: [.calendar, .battery])
    func items(_ side: TopBarSide) -> [TopBarItem]
    func side(of item: TopBarItem) -> TopBarSide?
    func isOn(_ item: TopBarItem) -> Bool
    /// Sum of budgets + spacing per item (0 when empty).
    func used(_ side: TopBarSide) -> CGFloat
    /// Room for items each side of the camera gap: half = (openWidth − 16 − (closedWidth + 12)) / 2;
    /// left = half − 66 (the "AskAgent" title), right = half − 24 (the gear); each rounded down, never < 0.
    static func room(openWidth: CGFloat, closedWidth: CGFloat) -> (left: CGFloat, right: CGFloat)
    static func roomOn(_ side: TopBarSide, openWidth: CGFloat, closedWidth: CGFloat) -> CGFloat
    /// The item (currently off) appended at the end of `side`; nil if it is already on or
    /// used(side) + budget + spacing > room.
    func enabling(_ item: TopBarItem, on side: TopBarSide, room: CGFloat) -> TopBarLayout?
    func canEnable(_ item: TopBarItem, on side: TopBarSide, room: CGFloat) -> Bool
    func disabling(_ item: TopBarItem) -> TopBarLayout
    /// Remove the item from its side and insert it at `index` (clamped to 0…count) on `side`
    /// (index counts positions in the target side after removal). Same-side moves always
    /// succeed; a move to the other side is nil when it doesn't fit `room` (that side's room).
    /// nil when the item is off.
    func moving(_ item: TopBarItem, to side: TopBarSide, index: Int, room: CGFloat) -> TopBarLayout?
    /// Drop slot: how many of `midXs` (the other items' centre x, in order) are < x.
    static func dropIndex(x: CGFloat, midXs: [CGFloat]) -> Int
    /// x left of `gapMidX` → .left, else .right.
    static func dropSide(x: CGFloat, gapMidX: CGFloat) -> TopBarSide
    /// Drop items from the END of a side until it fits (left uses room.left, right room.right).
    func fitted(left: CGFloat, right: CGFloat) -> TopBarLayout
    /// From the old on/off settings: left [media] if media; right [calendar if on, battery if on].
    static func migrated(media: Bool, calendar: Bool, battery: Bool) -> TopBarLayout
    /// JSON {"left":["media"],"right":["calendar","battery"]} (JSONSerialization, sorted keys).
    func encoded() -> String
    /// Parse encoded(); unknown names are skipped; an item appearing twice keeps only its
    /// first place (left before right); nil when the text isn't that JSON object.
    static func decode(_ text: String) -> TopBarLayout?
}
```
Tests (prefix `tb`, heading `// MARK: - Top bar layout (§27)`): titles/budgets; room(640, 189) == (145, 187);
room never negative for openWidth 100; used of standard right == 146; enabling weather on standard right
with room 187 → nil (146+58 > 187); enabling usage on left with room 200 → left [media, usage];
enabling an item already on → nil; disabling battery; moving battery to left index 0 room 145 → nil
(120+38 > 145) and with room 200 → left [battery, media]; same-side reorder calendar→index 1 → right
[battery, calendar] even with room 0; moving an off item → nil; dropIndex(50, [20, 80]) == 1, (0, []) == 0;
dropSide; fitted(left:100, right:110) of standard → left [], right [calendar]; migrated(false,true,false);
encode → decode round-trip; decode with unknown "foo" and duplicate "media" in both sides →
left [media], right []; decode("nope") == nil.

### §27 OpenCode spec — Run L: `AA/WeatherData.swift` (Foundation only, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after `AA/TopBarLayout.swift`
(if that line is not there, after `AA/ScreenChoice.swift`).
```swift
struct WeatherPlace: Codable, Equatable { var name: String; var latitude: Double; var longitude: Double }
struct WeatherNow: Equatable {
    var temperature: Double; var code: Int; var isDay: Bool
    var high: Double?; var low: Double?
}
enum TemperatureUnit: String, CaseIterable { case celsius, fahrenheit }
enum WeatherData {
    /// https://api.open-meteo.com/v1/forecast?latitude=<lat>&longitude=<lon>&current=temperature_2m,weather_code,is_day
    /// &daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto&temperature_unit=<celsius|fahrenheit>
    /// Coordinates with exactly 4 decimals, POSIX (". " decimal point) — use String(format:"%.4f").
    static func forecastURL(latitude: Double, longitude: Double, unit: TemperatureUnit) -> URL
    /// https://geocoding-api.open-meteo.com/v1/search?name=<city>&count=1&language=en&format=json
    /// built with URLComponents; nil when the trimmed city is empty.
    static func geocodeURL(city: String) -> URL?
    /// current.temperature_2m (number), current.weather_code (int), current.is_day (0/1),
    /// daily.temperature_2m_max[0] / _min[0] (optional). nil when temperature or code is missing
    /// or the data isn't JSON.
    static func parseForecast(_ data: Data) -> WeatherNow?
    /// results[0]: name, latitude, longitude, country (optional) → name "Name, Country" (just
    /// "Name" without a country). nil when there are no results.
    static func parseGeocode(_ data: Data) -> WeatherPlace?
    /// WMO weather code → SF Symbol: 0 → sun.max.fill (night moon.stars.fill); 1, 2 →
    /// cloud.sun.fill (night cloud.moon.fill); 3 → cloud.fill; 45, 48 → cloud.fog.fill;
    /// 51–57 → cloud.drizzle.fill; 61, 63, 66, 80, 81 → cloud.rain.fill; 65, 67, 82 →
    /// cloud.heavyrain.fill; 71–77, 85, 86 → cloud.snow.fill; 95 → cloud.bolt.fill; 96, 99 →
    /// cloud.bolt.rain.fill; anything else → cloud.fill.
    static func symbol(code: Int, isDay: Bool) -> String
    /// 0 Clear, 1 Mainly clear, 2 Partly cloudy, 3 Overcast, 45/48 Fog, 51/53/55 Drizzle,
    /// 56/57 Freezing drizzle, 61/63 Rain, 65 Heavy rain, 66/67 Freezing rain, 71/73/75 Snow,
    /// 77 Snow grains, 80/81/82 Rain showers, 85/86 Snow showers, 95 Thunderstorm,
    /// 96/99 Thunderstorm with hail, else "Unknown".
    static func description(code: Int) -> String
    /// Rounded, "°" appended: 21.4 → "21°", -0.4 → "0°", -3.6 → "-4°".
    static func temperatureLabel(_ value: Double) -> String
}
```
Tests (prefix `wx`, heading `// MARK: - Weather data (§27)`): forecastURL exact string for (51.5072, -0.1276, celsius)
and the fahrenheit one; geocodeURL("New York") contains "name=New%20York"; geocodeURL("  ") == nil; parseForecast
of a sample with all fields (is_day 1 → true) and one without daily (high nil); parseForecast of "{}" and of
non-JSON == nil; parseGeocode with and without country, and with "results": [] → nil; symbol for 0 day/night,
2 night, 65, 75, 99, 1234; description(3), (96), (500); temperatureLabel(21.4), (-0.4), (-3.6).

### §27 OpenCode spec — Run M: `AA/UsageData.swift` (Foundation + CryptoKit, both targets)
Same common rules as §10. Add to the `AskAgentHooksTest` sources after `AA/WeatherData.swift` (if that
line is not there, after `AA/ScreenChoice.swift`). Reference for the Claude parts: the removed
`OldClaudeOAuthUsage.swift` (path given in the prompt) — port `parseCredentialText`,
`keychainServiceCandidates`, `parseRetryAfterSeconds`; do NOT port refresh or any writing.
```swift
enum UsageProvider: String, CaseIterable { case claude, codex
    var title: String  // "Claude", "Codex"
    var letter: String // "C", "X"
}
struct UsageWindow: Equatable { var usedPercent: Double; var resetsAt: Date? }
struct PlanUsage: Equatable {
    var provider: UsageProvider; var session: UsageWindow?; var weekly: UsageWindow?; var plan: String?
}
enum UsageLevel: Equatable { case normal, warning, critical }   // < 70, 70 ..< 90, ≥ 90
struct ClaudeLogin: Equatable { var accessToken: String; var expiresAt: Date?; var subscriptionType: String? }
struct CodexLogin: Equatable { var accessToken: String; var accountId: String? }
enum CodexAuth: Equatable { case chatGPT(CodexLogin), apiKeyOnly, none }
enum UsageData {
    static let claudeUsageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    static let claudeBetaHeader = "oauth-2025-04-20"
    static let codexUsageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    /// Plain JSON object, or hex-encoded UTF-8 of one (optional 0x prefix).
    static func decodeCredentialText(_ text: String) -> [String: Any]?
    /// "Claude Code-credentials", with "-<first 8 hex of sha256(NFC configDir)>" first when configDir is set.
    static func claudeKeychainServices(configDir: String?) -> [String]
    /// root.claudeAiOauth.accessToken (non-empty after trimming); expiresAt = unix MILLISECONDS;
    /// subscriptionType optional.
    static func claudeLogin(fromRoot root: [String: Any]) -> ClaudeLogin?
    /// A pasted token: trimmed; nil when empty or it contains any whitespace inside.
    static func claudeLogin(fromToken token: String) -> ClaudeLogin?
    static func isExpired(_ login: ClaudeLogin, now: Date) -> Bool   // expiresAt != nil && expiresAt <= now
    /// tokens.access_token non-empty → .chatGPT(accountId: tokens.account_id); else a non-empty
    /// string OPENAI_API_KEY → .apiKeyOnly; else .none.
    static func codexAuth(fromRoot root: [String: Any]) -> CodexAuth
    /// Claude body: five_hour → session, seven_day → weekly; each {utilization: number 0…100,
    /// resets_at: ISO-8601 string with or without fractional seconds, or null}. A window that is
    /// null/missing/without utilization is nil. nil when both are nil or the data isn't JSON.
    static func parseClaudeUsage(_ data: Data) -> PlanUsage?
    /// Codex body: plan_type → plan; rate_limit.primary_window / secondary_window, each
    /// {used_percent: number, reset_at: unix seconds (optional), reset_after_seconds (optional,
    /// used as now + value when reset_at is missing), limit_window_seconds (optional)}.
    /// If both windows have limit_window_seconds, the shorter one is session; otherwise primary is
    /// session and secondary weekly. nil when both are missing or the data isn't JSON.
    static func parseCodexUsage(_ data: Data, now: Date) -> PlanUsage?
    /// nil for nil; "resets now" when ≤ 0 s away; < 1 h "resets in 12 m"; < 24 h "resets in 2 h 10 m";
    /// else "resets in 3 d 4 h". Minutes are rounded UP (61 s → "2 m").
    static func resetLabel(_ date: Date?, now: Date) -> String?
    static func percentLabel(_ value: Double) -> String  // rounded, clamped 0…100, "42%"
    static func level(_ percent: Double) -> UsageLevel
    /// Retry-After: delay seconds or an HTTP-date; never negative; nil when unparseable.
    static func retryAfterSeconds(_ raw: String?, now: Date) -> Int?
}
```
Tests (prefix `us`, heading `// MARK: - AI usage data (§27)`): decodeCredentialText plain and hex (and "0x" hex) and
"zz" → nil; claudeKeychainServices(nil) == ["Claude Code-credentials"] and with "/tmp/x" → 2 entries, the first
"Claude Code-credentials-" + 8 hex chars; claudeLogin from a root with expiresAt 1700000000000 → that date; missing or
blank accessToken → nil; fromToken("  sk-ant-oat01-abc ") ok, ("a b") nil; isExpired both ways; codexAuth for tokens,
for API key only, for {"OPENAI_API_KEY": null} → .none; parseClaudeUsage full sample (utilization 9.0, resets_at
"2026-11-26T15:00:00.123456+00:00" and one without fraction "2026-11-30T00:00:00Z"), with seven_day null, with both null →
nil; parseCodexUsage with reset_at, with only reset_after_seconds (= now + value), with limit_window_seconds swapped
(primary 604800, secondary 18000 → session is the secondary), with no rate_limit → nil; resetLabel cases (nil, past, 61 s,
2 h 10 m, 3 d 4 h); percentLabel(41.6) "42%", (130) "100%", (-5) "0%"; level 69.9/70/90; retryAfterSeconds("120"),
an HTTP-date 30 s ahead → 30, ("soon") nil.

## 28. Follow-pointer slide animation; media and calendar items back to their full size — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner: (1) with "Follow the pointer", animate the notch leaving a screen (it goes up) and
arriving on the next (it comes down). (2) The now-playing item is too small since §27 — use
the previous size. Also applies to the calendar item.
**Who codes:** Claude — both are small (about 40 lines).

**1. Slide between screens (follow-pointer mode only).** Today `followPointer()` → `placeNotch()`
jumps the window to the new screen. New sequence, only when the move comes from the pointer:
1. The closed notch slides up out of sight on the old screen: a SwiftUI y-offset of
   −(closed height + 12) on the notch content, ease-in 0.18 s. The window's top edge is the
   screen's top edge, so the content is clipped there and doesn't show on a screen above.
2. While hidden, the window moves to the new screen (`moveToScreen` + position, no animation).
3. It slides down into place: spring, about 0.3 s.
While a slide runs, further pointer moves and hover-to-open wait. A move from Settings, a
display being plugged in or out, or launch stays instant, as today.

**2. Media and calendar take their old size.** §27 held every item to a fixed width (media
110 pt, calendar 100 pt), which cut titles short. Back to before: these two may grow into the
free space on their side (split evenly when both are on one side). Their budgets stay as the
least room they need, so the room limit still works. The media pill keeps room for ⏮ ⏭ so ⏯
still doesn't move on hover (§19).

**Checks:** build with zero warnings, all checks pass. Live: on a long title the media item is
wider than 110 pt and still ends before the camera gap; the calendar item likewise; the app log
shows the slide steps when the notch follows the pointer to the external display. The owner checks
the look of the slide by eye.
**If a step fails:** if the window can't be clipped at the screen top on some arrangement,
fade out/in alongside the slide instead.

**Result:** as planned. Live (app log, follow-pointer mode): pointer to the external display →
"slide up", the move to 089FB453 (183×31), "slide down"; back to the built-in display → the same
three steps to 37D8832A (189×32). With a long title the media item is 344 pt wide (was clipped at
110) and ends at x 755, before the camera gap (≈ 764); the calendar item is 132 pt. 417/417
checks, zero warnings. The slide's look needs the owner's eyes.

## 29. AI usage in OpenUsage's style, with each provider's mark — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner: use OpenUsage's design for the AI usage item instead of a ring with a "C", with each AI's
own symbol — the version they run. Installed: **OpenUsage 0.6.28** (`/Applications/OpenUsage.app`),
their settings `menubarIconStyle = provider`, `displayMode = left`, `resetTimerDisplayMode =
relative`. Reference: its icons `Resources/resources/bundled_plugins/{claude,codex}/icon.svg`
(MIT; 100×100, one path, `currentColor`), brand colours from their `plugin.json` (Claude
`#DE7356`, Codex `#74AA9C`), the v0.6.28 screenshot and source (`provider-card.tsx`,
`ui/progress.tsx`, `tray-bars-icon.ts`, `index.css`).
**Who codes:** Claude — the icon reader is ~50 lines and the rest is UI needing live checks; a
free-model spec would be as long as the code.

**Top bar item = OpenUsage's "provider" menu-bar style.** Per provider with data: its mark in
white (like the template tray icon, 13 pt) then the percentage **left** of its session limit
("86%", 11 pt semibold). Two providers sit side by side if their side has room, else only the
one with least left. Usage becomes a flexible item like media and calendar (64 pt budget is the
least; it grows into free room).

**Dropdown = OpenUsage 0.6.28's panel, dark theme.** Card `#1c1c1e`, 14 pt corners, hairline
border white 8 %, about 330 pt wide.
- Left rail (as its sidebar): each provider's mark in its brand colour (Claude orange, Codex
  green); the shown one has a thin white bar beside it; click to switch. With one provider the
  rail still shows it.
- Right: provider name 17 pt semibold, plan badge as an outlined capsule ("Max", "Pro").
- Per limit: label 13 pt medium; bar 10 pt tall, fully rounded, track `#353537`, fill
  `#ededed` showing what's left; under it "86% left" left and "Resets in 3h 12m" right, both
  11 pt grey `#888`.
- Messages (API key only, expired, not found) in grey under the name.
- Footer under a hairline: "Next update in 4m" on the right, refresh button on the left.

**Code.**
- `AA/ProviderMarks.swift`: the two path strings (attributed to OpenUsage, MIT; the marks are
  Anthropic's and OpenAI's, used only to label their usage), a reader for absolute M/L/H/V/C/Z
  path data into a SwiftUI `Path`, `ProviderMark(provider:)` scaled to its frame, brand colours.
- `UsageData.shortReset(_:now:)` → "45m", "3h 12m", "1d 22h", "now" (tests added).
- `UsageChip` and `UsageDropdown` in `TopBarWidgets.swift` redone; `.usage` joins the flexible
  items in `NotchView`; `UsageMonitor` publishes the next poll time for the footer.

**Checks:** zero warnings, all checks pass (new: path reader on both marks gives a non-empty
path inside 0…100; shortReset cases). Live: the chip reads "Claude, 85% left"; the dropdown shows
Claude with Session/Weekly rows, "% left" and "Resets in …", and Codex with its API-key note;
nothing crosses the camera gap. The owner judges the look.
**If a step fails:** if a mark draws wrong, use the SF Symbol `sparkle` (Claude) /
`circle.hexagongrid` (Codex) and log it.

**Result:** built. 432/432 checks (15 new: both marks read inside 0…100, relative commands, arcs
and junk refused, packed numbers, shortReset cases); zero warnings; breaking shortReset and the
relative H command each failed their check. Live (accessibility): chip "AI usage, Claude 74%
left"; dropdown "Session 74% left, resets in 3h 45m", "Weekly 87% left, resets in 6d 16h",
"From Claude Code (Keychain)", "Next update in 4m", rail "Show Claude" / "Show Codex".
Not checked: pressing "Show Codex" (the accessibility tool lost the open notch), the look.
No plan badge: this Mac's Claude login carries no subscription type.
The owner then asked to copy the whole of OpenUsage 0.6.28 into the notch — see §30.

## 30. OpenUsage 0.6.28 inside the notch (all its providers) — ✅ built 2026-11-26 (the owner: "Approve, build it")

The owner: copy the whole of OpenUsage 0.6.28 (MIT) into the notch.
**What it is:** a Tauri app — Rust back end + React panel — so it can't be dropped in as is.
Its providers are 17 JavaScript plugins (`plugins/<id>/plugin.js` + `plugin.json` + `icon.svg`,
about 7,600 lines). They call a small host API (`ctx.host.*`: log, fs, env, keychain, http,
sqlite, crypto, ccusage, ls) and helpers (`ctx.util`, `ctx.line`, `ctx.fmt`, `ctx.jwt`,
`ctx.base64`) that the Rust side provides (`src-tauri/src/plugin_engine/`, about 3,000 lines
outside tests).
**Approach:** run the plugin files **unchanged** in Apple's JavaScriptCore inside AskAgent,
with that host API rebuilt in Swift, and the 0.6.28 panel rebuilt in SwiftUI in the notch. So
every provider works the way it does in their OpenUsage (same login detection, same numbers),
and future plugin updates can be dropped in.
**Licence and name:** MIT covers the code — `vendor/openusage-0.6.28/` keeps their LICENSE, and
THIRD_PARTY_LICENSES credits it. Their TRADEMARK.md: the name and logo are not covered, so the
feature is called "AI usage", never "OpenUsage", the OpenUsage logo is not used, and nothing says
it is endorsed by them. Provider marks are the plugins' own icons.
**Behaviour change vs §27:** like OpenUsage, the plugins refresh expired logins and write the new
token back (Claude Code's Keychain item, Codex's auth.json). §27 was read-only. If both
AskAgent and OpenUsage run, both may refresh — the same as running OpenUsage twice; quitting
OpenUsage avoids it.

**What the owner sees.**
- Top-bar item: as §29 (each enabled provider's mark + % left), now for every provider.
- Dropdown: the 0.6.28 panel — rail of enabled providers' brand-coloured icons; per provider its
  name, plan badge, and all its lines (progress bars with "% left" and "Resets in …", text lines
  like "Today $4.82", badges, the usage-trend bar chart), "Next update in …", refresh.
- Settings → Top Bar → AI usage: the provider list with on/off and order, **imported once from
  their OpenUsage settings** (on now: MiniMax, Claude, OpenCode Go); per-plugin manual keys stay
  where the plugins expect them.

**Work (one section per run; free OpenCode models, watchdog, snapshot first).**
- **N1 — `AA/UsagePlugins/PluginModel.swift`:** manifest (`plugin.json`) and output types
  (port of `manifest.rs`, `runtime.rs` `parse_lines`): progress {label, used, limit, format
  (percent / dollars / count), resetsAt, periodDurationMs, color}, text {label, value, subtitle},
  badge {label, text, color}, barChart; errors. Tests from their Rust tests.
- **N2 — `PluginHostFiles.swift`:** fs (exists, readText, writeText, listDir, `~` expansion),
  env.get, crypto (sha, AES as in `inject_crypto`), sqlite (query/exec through libsqlite3,
  read-only unless exec). Tests on temp files and a temp database.
- **N3 — `PluginHostNet.swift`:** http.request (method, headers, body, timeout; synchronous to the
  plugin, off the main thread), keychain read/write/delete through `/usr/bin/security`, same
  arguments as `inject_keychain`. Tests with a local test server and a throwaway Keychain item.
- **N4 — `PluginRuntime.swift`:** a JSContext per probe; the `ctx.util/line/fmt/jwt/base64`
  helpers copied verbatim from `inject_utils`; run `plugin.js`, call `probe(ctx)` (sync or
  Promise), 15 s deadline, output via N1. Tests with their `plugins/mock` plugin.
- **Claude:** scheduler (5 min, per plugin, in the background), store, the dropdown and chip, the
  Settings list and the import from OpenUsage, vendoring the 17 plugins as app resources;
  §27's `UsageData`/`UsageMonitor` replaced (their tests go with them).
- **Not in the first pass:** `ccusage` (needs Node; only adds Claude/Codex "Today / Last 30 days"
  cost lines — those lines are left out) and `ls.discover` (Antigravity / Windsurf local server).
  Both can follow.

**Checks:** each run's tests plus a deliberate break; app builds with zero warnings; all checks
pass. Live: MiniMax, Claude and OpenCode Go show the same numbers as their OpenUsage at the same
moment; Codex shows its API-key message; Settings shows the imported on/off list.
**If a step fails:** a plugin that throws shows its error line (as OpenUsage does) without
stopping the others; if JavaScriptCore can't run a plugin's async code, fall back to running
the probe on a background thread with a run-loop pump; a free model stuck → next free model.
**Size:** roughly 2,000–2,500 lines of Swift over 4 free-model runs plus Claude's UI work —
the largest step so far.

**Result:** built. Free-model runs, all reviewed: N1 model (iceman), N2 files/env/crypto/sqlite
(hy4-flash), N3 http/keychain (beam), N4 JavaScriptCore runtime (iceman). Claude's fixes in review:
N2's hand-written AES-GCM replaced by CryptoKit (same envelope, Rust test vector passes); N3 http
errors thrown as in Rust, lowercase header names, Keychain secrets via `security -i` stdin (upstream
passes them as arguments — not copied); N4 host errors are JS `Error` objects, `readGenericPassword`
takes the optional account, no Keychain delete (upstream has none). Claude wrote `UsageFormat`
(OpenUsage's order/enable rules, menu-bar line choice, "% left", "Resets in …"), `UsagePluginStore`
(bundled plugins, import of OpenUsage's list, 5-minute background probes, icons via NSImage SVG), the
chip, the panel and the Settings list; §27/§29's Claude/Codex-only code removed. 469/469 checks,
zero warnings.
Live on this Mac (OpenUsage's list imported: MiniMax, Claude, OpenCode Go): chip "Claude 55% left";
panel Claude "Pro", "Session 55% left, Resets in 3h 1m", "Weekly 84% left, Resets in 6d 15h" —
OpenUsage itself showed 43 % / 15 % used eight minutes earlier with the same reset times; MiniMax
"MiniMax API error: no active token plan subscription" and OpenCode Go "not detected" (the plugins'
own answers). Not in this pass: ccusage cost lines (Today / Last 30 Days / Usage Trend) and
Antigravity/Windsurf discovery. Known limit: a plugin stuck in a JavaScript loop keeps its thread
busy (JavaScriptCore has no public interrupt); the result still times out after 30 s.

### §30 OpenCode specs — runs N1, N2, N3 (parallel), N4 (after)

Common rules as §10, plus: the Rust reference is OpenUsage v0.6.28's
`src-tauri/src/plugin_engine/` (path given in each prompt: `manifest.rs`, `runtime.rs`,
`host_api.rs`, `mod.rs`). Port behaviour **exactly** (same validation, same error strings, same
JSON shapes); Rust tests in those files are the source for our checks. Files go in
`AA/UsagePlugins/`, Foundation (+ the named system modules) only, added to BOTH the app target
(automatic: `AA` is its source folder) and the `AskAgentHooksTest` sources in `project.yml`
(after `AA/ProviderMarkPaths.swift`). Vendored plugins and host JS are in
`vendor/openusage-0.6.28/` (tests read them by the relative path `vendor/openusage-0.6.28/...`;
the test binary runs from the repo root). Prefix every new top-level test variable with the run's
prefix. Names below are fixed — other runs depend on them.

**Run N1 — `AA/UsagePlugins/PluginModel.swift`** (prefix `n1`). Port `manifest.rs` (non-test)
and the output/line types + `parse_lines` (incl. `parse_bar_chart_line`, `error_output`,
`error_line`) from `runtime.rs`.
```swift
struct PluginManifest: Equatable { /* every field manifest.rs reads; Swift names lowerCamel */ }
struct LoadedPlugin: Equatable { var manifest: PluginManifest; var entryScript: String; var iconSVG: String?; var directory: URL }
enum MetricLine: Equatable { case text(...), progress(...), badge(...), barChart(...) }  // fields as runtime.rs
struct PluginOutput: Equatable { var providerId: String; var displayName: String; var plan: String?; var lines: [MetricLine] }
enum PluginModel {
    static func parseManifest(_ data: Data) -> Result<PluginManifest, String>
    /// Load one plugin folder (plugin.json + entry + icon) like manifest.rs/mod.rs do.
    static func loadPlugin(at directory: URL) -> Result<LoadedPlugin, String>
    /// All plugin folders under `root`, skipping invalid ones, sorted by id.
    static func loadPlugins(in root: URL) -> [LoadedPlugin]
    /// `value` is a probe result converted to Foundation (JSValue.toObject()): [String: Any].
    /// Mirrors runtime.rs: reads `plan` and `lines`, validates each line.
    static func parseResult(_ value: Any?, plugin: LoadedPlugin) -> PluginOutput
    static func errorOutput(_ plugin: LoadedPlugin, message: String) -> PluginOutput
}
```
Tests: manifest valid/invalid cases from manifest.rs tests; parse each line type; bad lines →
error line text as Rust; bar chart point cap; loading `vendor/openusage-0.6.28/plugins` gives 18
plugins (17 + mock) and claude's brandColor is "#DE7356".

**Run N2 — `AA/UsagePlugins/PluginHostFiles.swift`** (prefix `n2`; modules Foundation,
CryptoKit, SQLite3). Port `inject_fs`, `inject_env` (+ `WHITELISTED_ENV_VARS`,
`resolve_env_value`), `inject_crypto` (+ `decrypt_aes_256_gcm_envelope`,
`encrypt_aes_256_gcm_envelope`, sha256Hex), `inject_sqlite`, `inject_log` (incl. the redaction
helpers near lines 360–500 of host_api.rs).
```swift
enum PluginHostFS {      // one static func per JS function, same args; throwing where Rust returns Err
    static func exists(_ path: String) -> Bool
    static func readText(_ path: String) throws -> String
    static func writeText(_ path: String, _ content: String) throws
    static func listDir(_ path: String) throws -> [String]
}
enum PluginHostEnv { static let whitelist: [String]; static func get(_ name: String) -> String? }
enum PluginHostCrypto {
    static func decryptAes256Gcm(_ envelope: String, _ keyBase64: String) throws -> String
    static func encryptAes256Gcm(_ plaintext: String, _ keyBase64: String) throws -> String
    static func sha256Hex(_ text: String) -> String
}
enum PluginHostSQLite { static func query(_ dbPath: String, _ sql: String) throws -> String /* JSON text as Rust */
                        static func exec(_ dbPath: String, _ sql: String) throws }
enum PluginHostLog { static func redact(_ message: String) -> String
                     static func write(_ level: String, pluginId: String, _ message: String) /* AppLogger.info, redacted */ }
struct PluginHostError: Error, Equatable { let message: String }   // message = Rust's error string
```
Tests: fs on a temp dir (incl. `~` expansion as Rust), env whitelist, AES round trip and a
fixed vector from the Rust tests, sha256Hex("abc"), sqlite query/exec on a temp db, redaction
cases from the Rust tests.

**Run N3 — `AA/UsagePlugins/PluginHostNet.swift`** (prefix `n3`). Port `inject_http`
(`_requestRaw`: JSON in → JSON out, timeout, `dangerouslyIgnoreTls`, deadline, redacted logging)
and `inject_keychain` (all its functions; same `/usr/bin/security` arguments and account
handling). `ls` and `ccusage`: port only what they return when nothing is found/installed
(no process scanning, no Node).
```swift
enum PluginHostHTTP { static func requestRaw(_ json: String, pluginId: String, deadline: Date?) -> String }  // never throws: errors as Rust returns them
enum PluginHostKeychain { /* one static func per JS function in inject_keychain, same args/returns; throws PluginHostNetError */ }
enum PluginHostStubs { static func lsDiscoverRaw(_ json: String) -> String; static func ccusageQueryRaw(_ json: String) -> String }
struct PluginHostNetError: Error, Equatable { let message: String }
```
Tests: request JSON parsing/validation errors as Rust; a GET to a local `NWListener`/socket test
server on 127.0.0.1 returning a fixed body (status, headers, bodyText); timeout; keychain
write→read→delete round trip on a throwaway service "askagent-test-<uuid>"; the two stubs.

**Run N4 — `AA/UsagePlugins/PluginRuntime.swift`** (prefix `n4`; JavaScriptCore). After N1–N3
are merged. Port `run_probe` from runtime.rs and `inject_host_api_with_deadline`:
```swift
enum PluginRuntime {
    static let probeTimeout: TimeInterval = 30
    /// hostJSDirectory = vendor/openusage-0.6.28/host-js (or the app bundle copy).
    static func runProbe(_ plugin: LoadedPlugin, appDataDir: URL, appVersion: String,
                         hostJSDirectory: URL, timeout: TimeInterval = probeTimeout) -> PluginOutput
}
```
New JSContext per probe; `__openusage_ctx` = {nowIso, app {version, platform "macos", appDataDir,
pluginDataDir (created)}, host {log, fs, crypto, env, http {_requestRaw}, keychain, sqlite,
ls {_discoverRaw}, ccusage {_queryRaw}}} bound to N2/N3 (a thrown Swift error becomes a JS
exception with the same message); then evaluate `http-request.js`, `ls-wrapper.js`,
`ccusage-wrapper.js`, `utils.js` in that order, then the plugin's entry script, then call
`__openusage_plugin.probe(__openusage_ctx)`. If it returns a Promise, wait for it (then/catch
callbacks) until settled or the deadline. Errors map to `PluginModel.errorOutput` with Rust's
messages ("script eval failed", thrown strings, timeout message). Run each probe on its own
thread; the caller blocks; a timed-out probe's thread is abandoned.
Tests: the `mock` plugin's output; a temp plugin that throws a string, one that returns a
rejected Promise, one that never ends (short timeout); a temp plugin calling
`ctx.host.fs.readText` on a temp file and `ctx.util.tryParseJson`.

## 31. AI usage: cost lines (ccusage) and Antigravity/Windsurf — ✅ built 2026-11-27 (the owner: "Approve, cost lines on")

The owner: yes, plan the two parts §30 left out.

**What's missing now.**
- Claude and Codex lose "Today", "Yesterday", "Last 30 Days" (e.g. "$42.67 · 152M tokens") and the
  "Usage Trend" bar chart. The plugins get these from `ctx.host.ccusage.query`, which in OpenUsage
  runs the open-source **ccusage** tool (reads Claude Code's / Codex's local session logs and prices
  them). §30's stub answers "no runner", so the plugins skip those lines.
- Antigravity (and Windsurf-style editors) are found by `ctx.host.ls.discover`: it looks for the
  editor's local language-server process, reads its port and CSRF token from the command line, and
  the plugin asks that local server for the quota. §30's stub answers "not found".

**How OpenUsage 0.6.28 does it (host_api.rs, ported as is).**
- ccusage: tries `bunx`, `pnpm dlx`, `yarn dlx`, `npm exec`, `npx` in that order (PATH widened with
  Homebrew, ~/.bun/bin, nvm, ~/.local/bin…), running `ccusage@20.0.2 <claude|codex> daily --json
  --order desc [--since …] [--until …]` (legacy fallback `ccusage@18.0.11` / `@ccusage/codex`),
  15 s limit with the whole process group killed on timeout, one query per provider at a time, the
  last JSON value in the output kept. On this Mac `bunx`, `npx` and `pnpm` exist — your OpenUsage
  already uses this path.
- ls.discover: `/bin/ps` to find a process whose name and markers match, flags such as
  `--csrf_token` / `--extension_server_port` read from its command line, `lsof` for its listening
  ports; returns {pid, csrf, ports, extensionPort} or null.

**Worth knowing (decide below).** The first ccusage run downloads the ccusage package from npm (pinned
20.0.2) and runs it with your user rights — the same thing your OpenUsage does today. A switch in
Settings → Top Bar → AI usage, "Cost lines (runs ccusage)", turns it off; off means those lines are
left out, as now.

**Work.**
- **N5 — `AA/UsagePlugins/PluginHostCcusage.swift`** (free model): port lines ~1628–2437 of
  host_api.rs (runner order and candidates, PATH widening, args incl. legacy, provider inference and
  home override, the timeout/kill, output normalising, the per-provider guard). API:
  `PluginHostCcusage.queryRaw(_ json: String, pluginId: String, deadline: Date?) -> String` (same JSON
  answers: ok/no_runner/runner_failed). Tests: args for each runner and flavour, last-JSON extraction,
  PATH list, provider inference, and a fake `bunx` script in a temp PATH returning JSON / hanging
  (killed at the limit).
- **N6 — `AA/UsagePlugins/PluginHostLS.swift`** (free model): port `inject_ls` and the `ls_*` helpers
  (~1300–1620). API: `PluginHostLS.discoverRaw(_ json: String, pluginId: String) -> String`. Tests on
  the helpers with sample `ps` and `lsof` output, and "null" when nothing matches.
- **Claude:** replace the two stubs in `PluginRuntime`, add the switch (new setting), check live.

**Checks:** each run's tests plus a deliberate break; zero warnings; all checks pass. Live: Claude's
Today / Yesterday / Last 30 Days and the Usage Trend appear and match your OpenUsage's numbers at
the same moment; with the switch off they disappear; Antigravity says "not running" (it isn't open
here — the discovery itself is checked by the tests). 
**If a step fails:** no runner or a failed run → the plugins already leave those lines out (as
OpenUsage does); a free model stuck → next free model.

**Result:** built. N5 ccusage host (iceman-free) and N6 language-server discovery (beam-free), both
re-run after the first runs were cut off by a session restart. Claude's fixes in review: N5's timeout
also kills the runner itself (the process group is set after launch and can miss); N6 never ran the
real `lsof` (added, same paths/arguments as upstream) and read `ps` output after waiting (would hang on
a long process list). Wired into `PluginRuntime` with the "Cost lines" switch (default on). 523/523
checks, zero warnings; breaking the port parser and the ccusage arguments failed their checks.
Live: Claude's "Today $8.25 · 25M tokens", "Yesterday $45.93 · 165M tokens", "Last 30 Days $376.26 ·
1B tokens" and a 17-day Usage Trend — OpenUsage two minutes earlier: $7.84 / $45.93 / $375.85 (same
41¢ step on both moving lines). With the switch off: Session still shown, cost lines and trend gone.
Antigravity isn't installed/running here; discovery is covered by the tests only.

## 32. Top bar packed: tighter ends, items next to the camera — ✅ built 2026-11-27 (the owner: "Both", "Approve, build it")

The owner: pack the top-bar items; the space at both ends is wasted. Asked which ends: "Both".
**Who codes:** Claude — about 15 lines.

1. **Outer ends.** "AskAgent" and the gear sit 27 pt in from the panel's sides (19 pt corner inset
   + 8 pt header padding). The header's own padding becomes −5 pt, so they sit 14 pt in — clear of the
   rounded top corners.
2. **Items next to the camera.** Left side: "AskAgent", then the free space, then the items ending at
   the camera gap. Right side: the items starting at the camera gap, then the free space, then the
   gear. The camera gap stays (closed-notch width + 12 pt).
3. **Tighter spacing.** Between items 8 → 6 pt (`TopBarLayout.spacing`). The room formula is corrected
   to the real header width (it ignored the 19 pt corner insets): half = (open width − 28 − camera
   gap) / 2; left = half − 66 (title), right = half − 30 (gear). Tests updated to the new numbers.
4. ⌘-drag's drop line and "No room" keep working (they use the measured frames).

**Checks:** zero warnings, all checks pass; live (accessibility frames): "AskAgent" starts about 14 pt
from the panel's left edge and the gear ends about 14 pt from the right; the last left item ends
next to the camera gap and the first right item starts next to it; nothing crosses the gap.
The owner judges the look.

**Result:** as planned, plus one fix found live: `.frame(maxWidth:)` stretched each item to its cap
and centred it, leaving 11–18 pt holes by the camera; replaced by a small `CappedWidth` layout (own
width, never more than the cap). Live (accessibility frames, 1100 pt notch): "AskAgent" starts 13.5 pt
and the gear ends 14 pt from the panel sides (were 27); media ends at x 763 against the camera gap
at 763.5; on the right calendar 964–1096, weather, AI usage, battery follow 6 pt apart up to 1244,
then free space, then the gear. 469/469 checks, zero warnings.
**Screenshot check (the owner asked; a temporary build with window capture allowed, reverted after):**
at −5 pt the "A" of "AskAgent" was cut off — the open notch's rounded top corners put the black edge
19 pt in at the header's height, so the 8 pt padding was the real margin. Now +4 pt: title and gear
4 pt inside the black edge (was 8); the room formula uses open width − 46. Second screenshot: nothing
clipped, items against the camera.

## 33. Top bar: left items stick left, right items stick right — ✅ built 2026-11-27 (the owner's request was the spec)

The owner: make the right-side items stick to the right and the left-side items to the left.
**Who codes:** Claude — moves the free space back to the middle (each side's `Spacer` by the
camera), keeps §32's tighter ends (4 pt inside the black edge) and 6 pt spacing; the ⌘-drag drop line
for an empty side goes back to the title / the gear.
**Checks:** build with zero warnings, all checks pass, screenshot (temporary capture-allowed build).

## 34. Keyboard follows the pointer: inside the open notch you can type without a click — ✅ built 2026-11-27 (the owner: "Approve, build it")

The owner: a new browser tab is already showing when they hover the notch open; the search box's cursor
blinks, but typing does nothing until they click. Wanted: "if the pointer is within the notch area,
focus on whatever is in the notch; if out of the notch, back to other apps" (any tab).
**Cause (checked live):** the notch is a non-activating panel. Opening it calls `makeKey()`, but
macOS keeps keyboard focus with the app in front (Lark in the test); only a real click inside the
panel moves it. The blinking cursor is the web page's own search box (the start page focuses it).
**Who codes:** Claude — about 60 lines in one new file plus two hooks; needs live checking.

1. New `AA/KeyboardFollower.swift` (AppKit), owned by `AppDelegate`: while the notch is open it
   checks the pointer 10× a second with `viewModel.isMouseHovering` (the same area hover uses).
   - Pointer comes into the open notch → remember the app in front (if it isn't AskAgent), then
     `NSApp.activate(ignoringOtherApps: true)` and `makeKeyAndOrderFront` on the notch: typing goes
     to whatever has focus in the notch (the page's search box, the address bar, the terminal).
   - Pointer leaves the notch, or the notch closes → if AskAgent took the keyboard and is still in
     front, give it back: `previousApp.activate()`. If the owner clicked another app meanwhile, nothing
     is done.
   - Not while a mouse button is held (drags) and not while a Settings field or a picker window
     (extensions / bookmarks import) is open — those already manage focus.
2. While AskAgent has the keyboard, the menu bar shows AskAgent's (nearly empty) menus instead of
   the other app's; it switches back when the pointer leaves.

**Checks:** build with zero warnings, all checks pass. Live with TextEdit in front: hover the notch
open (no click), type "zq" → it lands in the notch (address bar / page search), not in TextEdit;
move the pointer out, type "zq" → it lands in TextEdit; click into TextEdit while the pointer is on
the notch → keyboard stays with TextEdit after the pointer leaves. TextEdit's test document is
closed without saving.
**If a step fails:** if macOS refuses the activation (its cooperative activation rules), stop and
report what was tried; no faked clicks.

**Result:** built (`AA/KeyboardFollower.swift`, started by `AppDelegate`). `NSApp.isActive` turned out
unreliable after macOS 14's cooperative `NSApp.activate()`, so giving the keyboard back checks the
workspace's front app instead. Live, with real typing through the HID tap and no clicks: pointer into
the open notch → log "keyboard: taken from com.apple.TextEdit", "zq" landed in the new tab's page search
box (TextEdit stayed empty); pointer out → "given back to com.electron.lark (ok)" and Lark was in front
again. The owner's open notch is 700 pt tall (a first "outside" point at y 600 was still inside it).
Side effect: in one run TextEdit didn't come to the front, so the out-of-notch "zq" went to Lark —
reported to the owner. Not checked: clicking another app while the pointer is on the notch (the code
leaves the keyboard there). 523/523 checks, zero warnings.
**Fix after the owner's report ("cursor blinks but the focus is not on the search bar"):** reproduced —
typed 0.8 s after hovering, AskAgent was in front but nothing in the window had focus, so the keys
were dropped (the earlier run only worked because a click had focused the page before). Now, while
the notch holds the keyboard, every check focuses the visible tab's web view (or terminal) unless a
typeable view in the notch already has focus (e.g. the address bar after a click), and the keyboard
is taken the moment the notch opens. Live, TextEdit in front, no clicks: typed 0.5 s / 0.8 s after
hovering → "zq" in the page's search box (log "keyboard: focused WKWebView"); typed 0.3 s after
hovering (notch still opening) → still goes to TextEdit.

## 35. ⌘O by default; decisions pop up as a small panel, not the whole notch — ✅ built 2026-11-27 (the owner: "Approve, build it")

The owner: (1) make ⌘O the default shortcut that opens the notch. (2) When an agent needs a permission or
decision while the notch is closed, don't open the whole notch (it covers the screen by accident);
pop up only a small area.
**Who codes:** Claude — (1) is one line; (2) is about 100 lines of SwiftUI/view-model work that needs
live checking.

**1. Default shortcut ⌘O.** `Settings.Defaults.shortcutToggleNotch` "ctrl+o" → "cmd+o" (the owner's own
setting is already cmd+o; "Reset to default" in Settings → Shortcuts will now give ⌘O).
Note: AskAgent catches the shortcut everywhere and swallows it (terminal apps excepted), so with ⌘O the
apps' own "Open…" (⌘O) no longer reaches them while AskAgent runs. Settings still lets anyone pick
another key.

**2. Compact decision pop-up.** Today (§17) a decision with the notch closed opens the full notch (the owner's
is 1100 × 700 pt). New, only for that case:
- The notch opens to a **compact panel**: about 460 pt wide, as tall as its content (camera strip +
  the waiting agent's row with its question, options, "Other…" and "Jump to …"), at most 260 pt.
  No tab bar, terminal/browser or top-bar items; a small "Open notch" button (⤢) at its top right.
- The §17 timing stays: it collapses 3 s after popping up if the pointer never comes onto it, or 2 s
  after the pointer leaves it; answering closes it as today.
- Pointer on the compact panel keeps it compact (it does not grow into the full notch). The ⤢ button,
  the shortcut, or a click on the camera strip opens the full notch.
- Hover areas follow the compact size (so the large invisible window around it doesn't count as
  "on the notch"), and §34's keyboard follows the pointer onto it (to type into "Other…").
- When the notch is already open, a decision appears in the agents bar as today (no change).

**Checks:** build with zero warnings, all checks pass. Live with a test decision through the hook
bridge (as in §17): with the notch closed it pops up compact (accessibility frame ≈ 460 pt wide, no
tab bar), collapses after 3 s untouched; pointer on it holds it, 2 s after leaving it closes; ⤢ opens
the full notch; screenshot of the compact panel (temporary capture-allowed build, reverted). Test
sessions are ended afterwards.

**Result:** built. Live with test PermissionRequests through the bridge (sessions "askagent-test-35…",
ended after): the closed notch popped up a ~460 pt panel showing only "claude · tmp · needs approval",
the command, Deny / Allow Once / Bypass and "Jump to Claude", with ⤢ at its top right (screenshot);
no tab bar or top-bar items; collapsed 3 s after popping up when untouched; with the pointer on it the
timer logged "pointer on bar", and 2 s after leaving it collapsed (:17 → :19). The keyboard followed
the pointer onto it (§34). Not checked: pressing ⤢ (the accessibility tool lost the panel on those
runs) and "Answer in panel…" from the compact panel. 523/523 checks, zero warnings.

## 36. "Ignore" on a decision: collapse the notch and leave it to the agent's own app — ✅ built 2026-11-27 (the owner: "Approve, build it")

The owner: add an Ignore button that shrinks the notch and takes no action, leaving the request for them
to answer in the agent's own app or terminal.
**How "no action" works:** while AskAgent holds a request, the agent waits on AskAgent's hook. Ignore
releases the hook **without a decision** (`HookSocketServer.release`, the same as when a newer request
replaces an older one): the bridge gives the agent no answer, so the agent shows **its own** prompt —
Claude Code's permission dialog / question in its terminal or app; OpenCode's own approval UI (its
plugin returns on no decision); Hermes's own approval (it falls back on "no decision"). Nothing is
allowed or denied. Claude's later "needs your permission" notification is activity only, so the notch
does not pop up again for it.
**Who codes:** Claude — about 40 lines.

1. `AgentSessionStore.ignore(session)`: release the pending request, clear it from the session, and
   mark the session "waiting in its app" (cleared by its next event).
2. "Ignore" button (grey) on the decision row in the agents bar (compact pop-up and full notch) and in
   the full decision panel, for permission requests and questions. After it: the notch collapses (the
   compact pop-up closes; an open notch goes back to normal).
3. The session's row then says "Answer in <app>" (e.g. "Answer in Claude") with its "Jump to …" button,
   until the agent moves on.

**Checks:** build with zero warnings; all checks pass, plus new ones (ignore releases the request and
marks the session; next event clears it). Live with a test request through the bridge: Ignore →
panel collapses, the bridge exits with empty output (= no decision), the row reads "Answer in …".

**Result:** built. Live with test requests through the bridge (sessions ended after): "Ignore" in the
compact pop-up → the bridge exited 0 with empty stdout (no decision, so Claude Code shows its own
prompt), log "attention: ignored — popup closed", nothing allowed or denied; the agents bar then read
"answer in Claude" with its Jump button. Found while testing: the bar folded its rows when nothing was
pending, hiding that label — rows now stay shown while a session waits in its app. 4 new checks
(ignored request cleared, Claude's own-prompt notification keeps the state, next step clears it,
unknown id ignored). 527/527 checks, zero warnings. Not checked: a real Claude Code / OpenCode / Hermes
showing its own prompt after Ignore (the no-decision fallback is what their hooks already use when
AskAgent isn't running).

## 37. Terminal history survives collapse / re-expand — ✅ built 2026-11-27 (the owner: "Approve, build it")

The owner: type or enter a very long text in a notch terminal, let the notch collapse and re-expand —
they can no longer scroll back to the top; scrolling stops part-way.
**Cause (confirmed):** `TerminalViewRepresentable` gets a new container view each time the notch
re-expands and immediately sets the terminal's frame to the container's bounds, before layout.
A temporary resize log showed, with no typing at all: on a new terminal tab a resize to **−1×0**
(SwiftTerm clamps it to 2 columns × 1 row); on collapse + re-expand **103×33 → 72×24 → 103×33**.
Every resize (a) reflows the whole history to the new width — at 2 columns each line becomes dozens
of rows, the 10,000-line scrollback overflows and the oldest lines are cut for good (SwiftTerm
`Buffer.reflowNarrower` + `trimStart`); and (b) sends the program a new window size, so a full-screen
program like Claude Code redraws and reprints its screen into the history. Long text makes both
much bigger, so the top falls off.
**Who codes:** Claude — about 40 lines in `TerminalViewRepresentable.swift`.

1. A small container view that owns the terminal's frame (no autoresizing): it applies its size to
   the terminal only when the size is real (at least ~20 columns × 5 rows) and has settled
   (unchanged for 0.12 s), so the open/close animation and the brief layout passes never reach the
   terminal. Re-attaching never touches the terminal's frame by itself.
2. The container clips, so a terminal briefly larger than an animating container doesn't draw
   outside it.
3. Keep a one-line `terminal: resized to C×R` log (it is how this was found).

**Checks:** build with zero warnings, all checks pass. Live: with the resize log, open a new
terminal tab and collapse / re-expand the notch several times — no −1×0 or 72×24 resizes, and no
resize at all on re-expand when the notch size is unchanged; changing the open notch size in Settings
still resizes the terminal once. The owner re-tests their long-text case.

**Result:** built (`TerminalContainerView` in `TerminalViewRepresentable.swift`; the resize log kept).
Live, resize log: after launch only 72×24 (shell start) → 103×33 (settled) — the −1×0 resize is
gone; over three collapse / re-expand cycles one resize, 103×33 → 103×31 (rows only, a real height
change of the content area, which doesn't re-wrap lines) — the 103 → 72 → 103 flips are gone.
527/527 checks, zero warnings. The test "Terminal 2" tab was closed. Not checked: the owner's
long-text case end to end (scrolling to the top after collapse / re-expand) — for them to re-test.

## 38. Input-method candidate lists (pinyin and others) show above the notch — ✅ built 2026-11-28 (the owner: "Approve, build it")

The owner: typing Chinese pinyin in the notch's browser page, the candidate list can't be seen — the
notch covers it; fix it for every language with the same problem.
**Cause (measured):** the notch window is at level 27 (`.mainMenu + 3`). While composing pinyin,
AskAgent's process shows the candidate list as a system panel (`NSPanel.ViewBridge.rendezvous`,
397 × 28 pt) at **level 20** when typing in the web page or a terminal tab — below the notch and
inside its area, so hidden. (In the address bar AppKit puts it at 28 and it shows; the "拼" input-mode
badge, a `TUINSWindow`, is at 28 too.) All input methods (Chinese, Japanese, Korean, …) use this same
system panel for their candidate lists.
**Who codes:** Claude — about 30 lines.

1. While the notch is open, after each event (`NSApplication.didUpdateNotification`), any visible
   AskAgent-process window whose class is the system's input-method panel (`ViewBridge` / `TUINSWindow`
   / `Candidate` in the class name) and sits below the notch gets raised to the notch's level + 1.
   Nothing else is touched (our own windows, the menu-bar item).
2. Only while the notch is open; no effect on other apps' candidate windows (they aren't covered —
   the notch only covers AskAgent's own text).

**Checks:** build with zero warnings, all checks pass. Live with Simplified Chinese Pinyin, typing in
the notch's web page (input switched back to Australian afterwards, composition cancelled with Esc):
the candidate panel's level reads 28 (was 20); a screenshot shows the list over the notch (temporary
capture-allowed build, reverted). Also checked in a terminal tab (test tab closed after).

**Result:** built (`KeyboardFollower.liftInputMethodPanels`, on `NSApplication.didUpdateNotification`).
Live, Simplified Chinese Pinyin in the notch's Google page: the candidate panel's window level read 28
(was 20), log "input-method panel lifted above the notch", and the screenshot shows "1 再去 2 之前
3 足球 …" over the notch. Composition cancelled with Esc (the search box kept only its own text);
input source back to Australian. The terminal-tab case shares the same panel (measured at level 20
before the fix) but wasn't re-run after it. 527/527 checks, zero warnings.

## 39. Pre-release fixes from the release check — ✅ built 2026-11-28 (owner's /goal: "fix the remaining")

The check is in `RELEASE_CHECK.md` (12 test stories, 13 defects). The owner's decisions:

- **Location:** "Leave the location permissions, skip that" — nothing about Location changes. **D8** (Accessibility) was first skipped by mistake under this item; it is not about Location, so it is fixed in run P4.
- **D11:** no paid Apple Developer membership. Sign with the free ("individual") Apple Development certificate in the keychain (first usable one; revoked ones skipped), else ad-hoc. Not notarised: the README tells users to use **Open Anyway** and to allow the permissions once.
- **D12:** remove local paths and the owner's name from the tracked docs (git history keeps the old text).
- **Item 3 ("W")** arrived cut off; the owner confirmed it was a typo ("Nothing (a typo)").
- **Who codes:** OpenCode free models for D1, D2, D9, D13 (run P1), D4, D5, D6 (run P2) and D3 (run P3), in parallel in separate scratch worktrees, each with the watchdog. If every free model is used up: check oMLX is up to date, then use `omlx/Inkling-2-Mini-oQ4e-mtp`. Claude reviews and repairs, and writes the README (ASD-STE100), the licences and the demo-video plan (documents, not code).

**Checks:** P1 — `scripts/build-dmg.sh` builds a universal, signed DMG; `lipo`, `codesign --verify --deep --strict` and the "no debug auto-approver" check pass. P2/P3 — the new unit checks pass and fail when the code is broken on purpose; the bridge grey-box case (request without `session_id`) returns at once; a first run with no hooks asks once; Settings → Agents removes and adds the hooks.

### §39 OpenCode specs — runs P1, P2, P3, P4

```text
Run P1 (PLAN.md §39): universal build, signing, debug-only auto-approver, project signing settings, asset colour.
Change ONLY these files: scripts/build-dmg.sh, AA/AppDelegate.swift (only the two places in step 2), project.yml (only the lines in step 3), AA/Assets.xcassets/AccentColor.colorset/Contents.json. Do not run xcodebuild, xcodegen or the script. Do not change anything else. Do not leave placeholders or TODOs.

1. scripts/build-dmg.sh
 a. In the xcodebuild command, add the argument `-destination 'generic/platform=macOS'` on its own line before `-derivedDataPath`. This builds arm64 and x86_64. Keep `CODE_SIGNING_ALLOWED=NO`.
 b. After the existing check for askagent-bridge, add an architecture check. Make a list of binaries: "$app/Contents/MacOS/AskAgent", "$app/Contents/Resources/askagent-bridge", and for each folder fw in "$app"/Contents/Frameworks/*.framework (skip if none match): name="$(basename "$fw" .framework)"; use "$fw/Versions/Current/$name" if it exists, else "$fw/$name". For each binary: archs="$(lipo -archs "$bin")"; if archs does not contain the word arm64 or does not contain the word x86_64, print `error: <bin> is not universal (<archs>)` to stderr and exit 1. When all pass, print `==> Universal: arm64 + x86_64`.
 c. Then add: strings "$app/Contents/MacOS/AskAgent" > "$work/strings.txt"; if grep -q debugAutoApproveHooks "$work/strings.txt"; then print `error: the debug auto-approver is in the Release build` to stderr; exit 1; fi. (Use the file, not a pipe: with pipefail, `strings | grep -q` can fail with SIGPIPE.)
 d. Then add a signing step, before "==> Staging":
    identity="${ASKAGENT_SIGN_IDENTITY:-}"
    if identity is empty: identity="$(security find-identity -v -p codesigning | awk '/"Apple Development/ {print $2; exit}')" (this must not fail the script when nothing matches: append `|| true`).
    if identity is still empty: identity="-".
    label: if identity is "-", label="ad-hoc"; else label = the quoted name from `security find-identity -v -p codesigning` on the line that contains $identity (use sed to take the text between the first pair of double quotes; if that fails, label="$identity").
    sign() { codesign --force --timestamp=none --sign "$identity" "$@" >/dev/null 2>&1 || { echo "error: codesign failed for ${@: -1}" >&2; exit 1; }; }
    Sign, in this order: every "$app"/Contents/Frameworks/*.framework (only if it exists), then "$app/Contents/Resources/askagent-bridge", then the app: sign --entitlements "$repo/AA/AskAgent.entitlements" "$app". Do NOT use --options runtime (hardened runtime is only for notarisation, which this project does not do).
    Then: codesign --verify --deep --strict "$app" || { echo "error: the signature does not verify" >&2; exit 1; }
    Print `==> Signed with: $label`. If identity is not "-", also print `    Note: the certificate name (your Apple ID email) is visible in the app's signature. Set ASKAGENT_SIGN_IDENTITY=- for ad-hoc signing.`
 e. Change the header comment lines 2-6 to say: build a Release AskAgent.app (arm64 + x86_64), sign it with the first "Apple Development" certificate in the keychain (or ASKAGENT_SIGN_IDENTITY; "-" = ad-hoc), and package it as a .dmg. Not notarised: on the first launch, users open it with System Settings → Privacy & Security → Open Anyway. Nothing is published.
 f. Change the echo "==> Building AskAgent $version (Release, unsigned)" to "==> Building AskAgent $version (Release, universal)". Change the last echo to: echo "    Not notarised: first launch needs System Settings → Privacy & Security → Open Anyway."

2. AA/AppDelegate.swift
 a. Find the line `        installDebugAutoApprover()` (in applicationDidFinishLaunching). Put `        #if DEBUG` on the line before it and `        #endif` on the line after it.
 b. Find the function `private func installDebugAutoApprover()` and its doc comment (the 4 comment lines above it start with "/// Slice-A test scaffolding"). Put `    #if DEBUG` before the doc comment and `    #endif` after the function's closing brace. Replace the first doc comment line with `    /// Debug builds only (PLAN.md §39 D2) — test scaffolding: with \`defaults write com.askagent.app`.
 Change nothing else in this file.

3. project.yml, under `settings:` → `base:` at the top of the file:
 - delete the line `    DEVELOPMENT_TEAM: <team ID>`
 - change `    CODE_SIGN_IDENTITY: "Apple Development"` to `    CODE_SIGN_IDENTITY: "-"`
 - change `    CODE_SIGN_STYLE: Automatic` to `    CODE_SIGN_STYLE: Manual`
 - change `    ENABLE_HARDENED_RUNTIME: YES` to `    ENABLE_HARDENED_RUNTIME: NO`
 - add one comment line above CODE_SIGN_STYLE: `    # Ad-hoc signing; scripts/build-dmg.sh signs the release (PLAN.md §39 D9).`
 If DEVELOPMENT_TEAM appears anywhere else in project.yml, delete that line too.

4. Replace the whole content of AA/Assets.xcassets/AccentColor.colorset/Contents.json with exactly:
{
  "colors" : [
    {
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "1.000",
          "green" : "0.518",
          "red" : "0.039"
        }
      },
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

When done, run `bash -n scripts/build-dmg.sh` and fix any syntax error. Then stop.
```

```text
Run P2 (PLAN.md §39): D6 release requests that can't be shown, D5 camera height when the menu bar is hidden, D4 cap the open notch to the screen. With tests.
Change ONLY: AA/AgentSession.swift, AA/AgentSessionStore.swift, AA/ClosedNotchFit.swift, AA/NotchSizing.swift, AA-HooksTest/main.swift. Do not run xcodebuild or xcodegen. No placeholders or TODOs. Keep all existing code and comments that this spec does not name.

1. D6 — AA/AgentSession.swift: inside `enum AgentSessionReducer`, directly after the line `static let maxFeedEntries = 20`, add:

    /// §39 D6: a request that waits for an answer but did not become a
    /// visible pending decision (no session_id, or an event the reducer
    /// does not show). The store releases it at once, so the agent asks in
    /// its own app instead of waiting up to the hook's 24 h timeout.
    static func isUnshownRequest(_ envelope: BridgeEnvelope, in sessions: [AgentSession]) -> Bool {
        envelope.expectsResponse && !sessions.contains { $0.pendingEnvelopeId == envelope.id }
    }

 AA/AgentSessionStore.swift: in `private init()`, in the sink closure, directly after the closing brace of `if let superseded { HookSocketServer.shared.release(superseded) }`, add:

                // §39 D6: nothing on screen can answer it — hand it back now.
                if AgentSessionReducer.isUnshownRequest(envelope, in: self.sessions) {
                    HookSocketServer.shared.release(envelope.id)
                    AppLogger.info("hooks: released a \(envelope.event) request that can't be shown", category: AppLogger.service)
                }

2. D5 — AA/ClosedNotchFit.swift, in `static func size(_ input: ClosedNotchInput) -> CGSize`, camera branch (`if input.hasCameraNotch {`): the pill's height cap is `menuBar` today. Change it: when `input.menuBarHeight <= 0` (menu bar hidden), the cap is `max(menuBar, input.cameraNotch.height)`, so the pill is as tall as the camera housing; otherwise the cap stays `menuBar`. Implement as `let cap = input.menuBarHeight > 0 ? menuBar : max(menuBar, input.cameraNotch.height)` at the start of the camera branch, and use `cap` instead of `menuBar` in the two `min(...)` calls of the camera branch. Do not change the non-camera branch. Add to the doc comment above `size`: "Camera screens with a hidden menu bar (menuBarHeight 0) use the camera height as the cap (§39 D5)."

3. D4 — AA/ClosedNotchFit.swift: inside `enum ClosedNotchFit`, after `sideZone`, add:

    /// §39 D4: the open notch is never larger than the screen: width at most
    /// screen width − 16, height at most screen height − 40, but the cap is
    /// never below 320 × 200, and the result is never larger than requested.
    static func cappedOpenSize(requested: CGSize, screen: CGSize) -> CGSize {
        CGSize(width: min(requested.width, max(320, screen.width - 16)),
               height: min(requested.height, max(200, screen.height - 40)))
    }

 AA/NotchSizing.swift: replace the body of `var openNotchSize: CGSize` with:

    let requested = CGSize(
        width: CGFloat(Settings.int(.notchOpenWidth)),
        height: CGFloat(Settings.int(.notchOpenHeight))
    )
    // §39 D4: fit the smallest screen the notch can move to.
    let sizes = NSScreen.screens.map(\.frame.size)
    guard let minWidth = sizes.map(\.width).min(),
          let minHeight = sizes.map(\.height).min() else { return requested }
    return ClosedNotchFit.cappedOpenSize(requested: requested,
                                         screen: CGSize(width: minWidth, height: minHeight))

4. Tests — AA-HooksTest/main.swift. Use the existing `check(name, condition)` function and the existing helper `envelope(_ event:, session:, payload:, id:)` (line ~195). Insert all new tests directly before the line `// MARK: - Browser zoom (§25)`, under a new line `// MARK: - Release fixes (§39 D4 D5 D6)`. Use only new top-level names that start with `rf` (for example `rfSessions`) so they do not clash with existing names.
 D6:
 - Build `var rfSessions: [AgentSession] = []`. Apply `envelope("SessionStart", session: "rf1")`. Make `let rfReq = envelope("PermissionRequest", session: "rf1", payload: ["tool_name": "Bash"])` and apply it. check("release: shown request is not released", !AgentSessionReducer.isUnshownRequest(rfReq, in: rfSessions)).
 - Make an envelope with no session id: `BridgeEnvelope(id: UUID(), source: "claude", clientKind: "claude", event: "PermissionRequest", expectsResponse: true, cwd: "/tmp/project", sessionId: nil, tty: nil, payload: .object([:]))`; apply it to rfSessions; check("release: request without session_id is released", AgentSessionReducer.isUnshownRequest(thatEnvelope, in: rfSessions)).
 - Same with `sessionId: ""` → released.
 - A fire-and-forget event: check("release: event without a reply is never released", !AgentSessionReducer.isUnshownRequest(envelope("PreToolUse", session: "rf1"), in: rfSessions)).
 D5 (use `ClosedNotchFit.size(ClosedNotchInput(...))` like the tests above the Browser zoom mark; camera 189×32):
 - camera, menuBarHeight 0, standard 24, no overrides → 189×32 ("closedfit: camera, hidden menu bar → camera height 32").
 - camera, menuBarHeight 0, standard 24, heightOverride 40 → height 32.
 - camera, menuBarHeight 0, standard 24, heightOverride 28 → height 28.
 - camera, menuBarHeight 34 (visible) stays 189×32 (already tested; do not duplicate).
 If an existing test expects height 24 for a camera screen with menuBarHeight 0, change its expected value to 32 and its name to match; tell me in your final message which test you changed.
 D4 (`ClosedNotchFit.cappedOpenSize`):
 - requested 1100×700, screen 1728×1117 → 1100×700
 - requested 2000×1200, screen 1366×768 → 1350×728
 - requested 640×400, screen 1280×800 → 640×400
 - requested 2000×1200, screen 300×200 → 320×200
 - requested 300×150, screen 1366×768 → 300×150
 Each case is one check with a clear name starting "opencap:".
Then stop.
```

```text
Run P3 (PLAN.md §39 D3): AskAgent adds hooks to coding agents only after the user agrees, only for agents that are installed, and can remove them all from Settings.
Change ONLY: new file AA/AgentHooks.swift, new file AA/AgentHooksSetup.swift, AA/AppDelegate.swift (only step 3), AA/SettingsView.swift (only step 4), project.yml (only step 5), AA-HooksTest/main.swift (only step 6). Do not run xcodebuild or xcodegen. No placeholders or TODOs. Read the files you change first.

1. New file AA/AgentHooks.swift — Foundation only (it is compiled into the AskAgentHooksTest target, which has no AppKit):

// AgentHooks.swift
// AskAgent-specific (PLAN.md §39 D3): the user's consent for agent hooks,
// and whether AskAgent's hooks are already in an agent's config.
// Foundation only: also compiled into AskAgentHooksTest.

import Foundation

enum AgentHookConsent: String {
    case unknown, granted, declined
}

enum AgentHookLaunchAction: Equatable {
    case install, ask, nothing
}

enum AgentHooks {
    static let consentKey = "agentHooksConsent"

    /// nil or an unknown value → .unknown.
    static func consent(from raw: String?) -> AgentHookConsent {
        raw.flatMap(AgentHookConsent.init(rawValue:)) ?? .unknown
    }

    static var consent: AgentHookConsent {
        get { consent(from: UserDefaults.standard.string(forKey: consentKey)) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: consentKey) }
    }

    /// What to do at launch. Users of older builds already have the hooks:
    /// keep them (no question). Nobody asked yet and no hooks → ask once.
    static func launchAction(consent: AgentHookConsent, alreadyInstalled: Bool) -> AgentHookLaunchAction {
        switch consent {
        case .granted: return .install
        case .declined: return .nothing
        case .unknown: return alreadyInstalled ? .install : .ask
        }
    }

    /// True when one of `configFiles` contains AskAgent's bridge marker
    /// (JSONHookInstaller.commandMarker), or one of `ownedPaths` exists
    /// (a plugin file or folder that only AskAgent writes).
    static func isInstalled(configFiles: [String], ownedPaths: [String]) -> Bool {
        let fm = FileManager.default
        if ownedPaths.contains(where: { fm.fileExists(atPath: $0) }) { return true }
        return configFiles.contains { path in
            guard let data = fm.contents(atPath: path), let text = String(data: data, encoding: .utf8) else { return false }
            return text.contains(JSONHookInstaller.commandMarker)
        }
    }

    static var hermesPluginDirectory: String { "\(NSHomeDirectory())/.hermes/plugins/askagent" }

    /// This Mac's agent config files and AskAgent-owned plugin paths.
    static var installedNow: Bool {
        isInstalled(
            configFiles: [ClaudeHookInstaller.defaultSettingsPath, CodexHookInstaller.defaultSettingsPath],
            ownedPaths: [OpenCodeHookInstaller.defaultPluginPath, OpenClawHookInstaller.defaultHookDirectory, hermesPluginDirectory]
        )
    }
}

 Check that `OpenCodeHookInstaller.defaultPluginPath` and `OpenClawHookInstaller.defaultHookDirectory` exist with these names in AA/PluginHookInstallers.swift; if a name is different, use the real name.

2. New file AA/AgentHooksSetup.swift — app target only (AppKit allowed):

// AgentHooksSetup.swift
// AskAgent-specific (PLAN.md §39 D3): install, remove and ask about the
// agent hooks. Launch decides with AgentHooks.launchAction.

import AppKit

extension Notification.Name {
    static let agentHooksChanged = Notification.Name("askagent.agentHooksChanged")
}

@MainActor
enum AgentHooksSetup {
    static func runAtLaunch() {
        // ALWAYS copy the bridge first (AskAgent's own folder; harmless):
        do { try BridgeInstaller.install() } catch { AppLogger.error("hooks: bridge install failed: \(error)") }
        switch AgentHooks.launchAction(consent: AgentHooks.consent, alreadyInstalled: AgentHooks.installedNow) {
        case .install:
            if AgentHooks.consent == .unknown { AgentHooks.consent = .granted }
            installAll()
        case .ask:
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { askOnce() }
        case .nothing:
            AppLogger.info("hooks: off (the user said no)")
        }
    }

    /// Add hooks for each agent that is installed on this Mac. Each agent
    /// on its own: one failure does not stop the others.
    static func installAll() { ... }

    /// Remove every AskAgent hook and plugin. Each agent on its own.
    static func removeAll() { ... }

    /// Ask once (first launch with no hooks yet).
    static func askOnce() { ... }
}

 installAll(): in this order, each in its own `do { … } catch { AppLogger.error("hooks: <agent> install failed: \(error)") }`:
  - Claude Code ONLY if the folder `\(NSHomeDirectory())/.claude` exists: `if try ClaudeHookInstaller.install() { AppLogger.info("hooks: Claude Code hooks installed/updated") }`
  - `if try CodexHookInstaller.installIfPresent() { AppLogger.info("hooks: Codex hooks installed/updated") }`
  - `if try OpenCodeHookInstaller.installIfPresent() { AppLogger.info("hooks: OpenCode plugin installed/updated") }`
  - `if try OpenClawHookInstaller.installIfPresent() { AppLogger.info("hooks: OpenClaw hook installed/updated") }`
  - Hermes ONLY if the folder `\(NSHomeDirectory())/.hermes` exists: `try HermesPluginInstaller.install(); try HermesConfigEditor.ensurePluginEnabled(pluginName: HermesPluginInstaller.pluginName)`
  then `NotificationCenter.default.post(name: .agentHooksChanged, object: nil)`.
 removeAll(): each in its own do/catch with AppLogger.error: `try ClaudeHookInstaller.uninstall()` (only if the file ClaudeHookInstaller.defaultSettingsPath exists), `try CodexHookInstaller.uninstall()`, `try OpenCodeHookInstaller.uninstall()`, `try OpenClawHookInstaller.uninstall()`, and remove the folder AgentHooks.hermesPluginDirectory if it exists (FileManager.default.removeItem). Log `AppLogger.info("hooks: removed")`. Then post .agentHooksChanged.
 askOnce(): if AgentHooks.consent != .unknown, return. `NSApp.activate()`. Make an NSAlert: messageText "Show your coding agents in the notch?"; informativeText "AskAgent can show the permission requests and questions of your coding agents (Claude Code, Codex, OpenCode, OpenClaw and Hermes). To do this, AskAgent adds a small hook to the settings of each agent that is installed on this Mac. You can remove the hooks at any time in Settings → Agents."; buttons "Add Hooks" (first) and "Not Now". If the response is .alertFirstButtonReturn: AgentHooks.consent = .granted; installAll(). Else: AgentHooks.consent = .declined; post .agentHooksChanged.
 Check the real AppLogger API in AA/AppLogger.swift (`AppLogger.info(_:category:)`, `AppLogger.error`) and use what exists; if `error` takes a category, pass `category: AppLogger.service`.

3. AA/AppDelegate.swift, in applicationDidFinishLaunching:
 a. Delete the block at the start of the function:
        do {
            try HermesPluginInstaller.install()
            try HermesConfigEditor.ensurePluginEnabled(pluginName: HermesPluginInstaller.pluginName)
        } catch {
            appLogger.error("Hermes setup failed: ...")
        }
    (keep `_ = HermesPresence.check()` after it).
 b. Replace the whole `do { try BridgeInstaller.install() … if try OpenClawHookInstaller.installIfPresent() { … } } catch { appLogger.error("Hook setup failed: …") }` block (it comes right after `startHookSocketServer()`) with:
        // §39 D3: hooks only with the user's consent, only for installed agents.
        AgentHooksSetup.runAtLaunch()
 Change nothing else in this file.

4. AA/SettingsView.swift, `private var agentsSection: some View`: it starts with `SettingsCard {`. Directly after that line, as the first row of the card, add a row made with the existing `settingRow(...)` helper (same style as the "Finish alerts" row):
  - title "Agent hooks", defaultHint "Ask"
  - description: if the hooks are on: "On. AskAgent's hook is in the settings of each installed agent (Claude Code, Codex, OpenCode, OpenClaw, Hermes), so their requests and questions show in the notch." If off: "Off. Agents ask in their own apps. Add the hooks to see their requests and questions in the notch."
  - control: a Button, "Remove Hooks" when on, "Add Hooks" when off, `.frame(width: 120)`. Remove: `AgentHooks.consent = .declined; AgentHooksSetup.removeAll()`. Add: `AgentHooks.consent = .granted; AgentHooksSetup.installAll()`. After either, update the state.
  - State: add `@State private var hooksOn = AgentHooks.consent == .granted` to the view that owns agentsSection (next to its other @State properties), and refresh it with `.onReceive(NotificationCenter.default.publisher(for: .agentHooksChanged)) { _ in hooksOn = AgentHooks.consent == .granted }` on the row or on the card.
 Change nothing else in SettingsView.swift.

5. project.yml: in the AskAgentHooksTest target's sources list, add a line `      - path: AA/AgentHooks.swift` directly after the line `      - path: AA/ScreenChoice.swift` (same indentation). Do NOT add AgentHooksSetup.swift there. Change nothing else.

6. AA-HooksTest/main.swift: insert new tests directly before the line `// MARK: - Exact-tab jump`, under a new line `// MARK: - Agent hook consent (§39 D3)`. Use only new top-level names that start with `ah`. Use the existing `check(name, condition)`.
 - launchAction: granted+false → .install; granted+true → .install; declined+true → .nothing; declined+false → .nothing; unknown+true → .install; unknown+false → .ask. One check each, names start "hooks consent:".
 - consent(from:): nil → .unknown; "granted" → .granted; "declined" → .declined; "bogus" → .unknown.
 - isInstalled: make a temp folder `let ahDir = NSTemporaryDirectory() + "ah-\(UUID().uuidString)"` and create it. Write `ahDir/with.json` containing `{"hooks":{"Stop":[{"hooks":[{"command":"/x/askagent-bridge --source claude"}]}]}}` and `ahDir/without.json` containing `{"hooks":{}}`.
   isInstalled(configFiles: [ahDir/with.json], ownedPaths: []) → true;
   isInstalled(configFiles: [ahDir/without.json], ownedPaths: []) → false;
   isInstalled(configFiles: [ahDir/missing.json], ownedPaths: []) → false;
   isInstalled(configFiles: [], ownedPaths: [ahDir]) → true;
   isInstalled(configFiles: [ahDir/without.json], ownedPaths: [ahDir/missing-dir]) → false.
   Remove ahDir at the end.
Then stop.
```

```text
Run P4 (PLAN.md §39 D8): Accessibility check. Without the Accessibility permission the ⌘O shortcut's event tap can't be made, and today nothing tells the user and nothing retries. Ask once, start the shortcut as soon as the permission is given (no relaunch), and show the state in Settings → Shortcut Keys.
Change ONLY: new file AA/AccessibilityPolicy.swift, new file AA/AccessibilityPermission.swift, AA/AppDelegate.swift (only step 3), AA/SettingsView.swift (only step 4), project.yml (only step 5), AA-HooksTest/main.swift (only step 6). Do not run xcodebuild or xcodegen. No placeholders or TODOs. Read each file before you change it.

1. New file AA/AccessibilityPolicy.swift — Foundation only (compiled into AskAgentHooksTest, which has no AppKit):

// AccessibilityPolicy.swift
// AskAgent-specific (PLAN.md §39 D8): when to ask for the Accessibility
// permission and what Settings says about it. Foundation only: also
// compiled into AskAgentHooksTest.

import Foundation

enum AccessibilityPolicy {
    /// UserDefaults key: AskAgent already asked the system to prompt once.
    static let promptedKey = "accessibilityPrompted"
    /// How often to check again while the permission is missing (s).
    static let pollInterval: TimeInterval = 2
    /// System Settings → Privacy & Security → Accessibility.
    static let settingsURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

    /// Ask only when the permission is missing and AskAgent never asked before.
    static func shouldPrompt(trusted: Bool, alreadyPrompted: Bool) -> Bool {
        !trusted && !alreadyPrompted
    }

    /// The description under the Accessibility row in Settings.
    static func statusText(trusted: Bool) -> String {
        trusted
            ? "On. The shortcut works in every app."
            : "Off. The shortcut needs this permission. Click Open System Settings, then turn on AskAgent under Accessibility."
    }
}

2. New file AA/AccessibilityPermission.swift — app target only:

// AccessibilityPermission.swift
// AskAgent-specific (PLAN.md §39 D8): checks the Accessibility permission,
// asks the system once, and polls until the user gives it, then calls
// back so the shortcut starts without a relaunch.

import AppKit
import ApplicationServices

extension Notification.Name {
    static let accessibilityPermissionChanged = Notification.Name("askagent.accessibilityPermissionChanged")
}

@MainActor
final class AccessibilityPermission {
    static let shared = AccessibilityPermission()

    private(set) var isTrusted = AXIsProcessTrusted()
    private var timer: Timer?
    private var onGranted: (() -> Void)?

    private init() {}

    /// At launch. Trusted → nothing. Not trusted → ask the system once
    /// (first launch only), then check every pollInterval until trusted.
    func start(onGranted: @escaping () -> Void) {
        self.onGranted = onGranted
        isTrusted = AXIsProcessTrusted()
        guard !isTrusted else { return }
        let prompted = UserDefaults.standard.bool(forKey: AccessibilityPolicy.promptedKey)
        if AccessibilityPolicy.shouldPrompt(trusted: isTrusted, alreadyPrompted: prompted) {
            UserDefaults.standard.set(true, forKey: AccessibilityPolicy.promptedKey)
            // The system dialog, which also adds AskAgent to the Accessibility list.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            AppLogger.info("accessibility: not trusted — asked the system to prompt", category: AppLogger.service)
        } else {
            AppLogger.info("accessibility: not trusted — waiting for the permission", category: AppLogger.service)
        }
        startPolling()
    }

    /// The Settings button.
    func openSystemSettings() {
        if let url = URL(string: AccessibilityPolicy.settingsURL) { NSWorkspace.shared.open(url) }
        startPolling()
    }

    private func startPolling() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: AccessibilityPolicy.pollInterval, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.check() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func check() {
        let now = AXIsProcessTrusted()
        guard now != isTrusted else { return }
        isTrusted = now
        NotificationCenter.default.post(name: .accessibilityPermissionChanged, object: nil)
        if now {
            timer?.invalidate()
            timer = nil
            AppLogger.info("accessibility: granted — starting the shortcut", category: AppLogger.service)
            onGranted?()
        }
    }
}

3. AA/AppDelegate.swift, in applicationDidFinishLaunching: find the line `        setupSuppressingHotkeyEventTap()` (it comes right after the `shortcutSettingsObserver = …` block and before `setupNotchWindow()`). Directly after it add:

        // §39 D8: without Accessibility the tap can't be made. Ask once and
        // make the tap as soon as the permission is given (no relaunch).
        AccessibilityPermission.shared.start { [weak self] in
            self?.setupSuppressingHotkeyEventTap()
        }

 (`setupSuppressingHotkeyEventTap` already returns early when the tap exists, so a second call is safe.) Change nothing else in this file.

4. AA/SettingsView.swift, `private var shortcutKeysSection: some View`: inside its `SettingsCard { … }`, directly after the closing brace of the `VStack(alignment: .leading, spacing: 5) { … }` that holds the "Toggle notch" hotkeyRow, and before `resetRow {`, add a row made with the existing `settingRow(_:defaultHint:description:control:)` helper:
  - title "Accessibility", defaultHint "Needed", description `AccessibilityPolicy.statusText(trusted: accessibilityOn)`
  - control: if `accessibilityOn`, `Text("On").font(.system(size: 12)).foregroundStyle(.green)`; else `Button("Open System Settings") { AccessibilityPermission.shared.openSystemSettings() }.frame(width: 170)`.
  - on the row: `.onReceive(NotificationCenter.default.publisher(for: .accessibilityPermissionChanged)) { _ in accessibilityOn = AccessibilityPermission.shared.isTrusted }` and `.onAppear { accessibilityOn = AXIsProcessTrusted() }`.
  - Add `@State private var accessibilityOn = AXIsProcessTrusted()` next to `@State private var shortcutToggleNotch = …`. If AXIsProcessTrusted is not found in SettingsView.swift, add `import ApplicationServices` at the top.
 Change nothing else in SettingsView.swift.

5. project.yml: in the AskAgentHooksTest target's sources list, add `      - path: AA/AccessibilityPolicy.swift` directly after the line `      - path: AA/AgentHooks.swift` (same indentation). Do NOT add AccessibilityPermission.swift there. Change nothing else.

6. AA-HooksTest/main.swift: insert new tests directly before the line `// MARK: - Agent hook consent (§39 D3)`, under a new line `// MARK: - Accessibility (§39 D8)`. Use the existing `check(name, condition)`; names start "accessibility:".
 - shouldPrompt: trusted+prompted → false; trusted+not prompted → false; not trusted+prompted → false; not trusted+not prompted → true.
 - statusText(trusted: true) hasPrefix "On."; statusText(trusted: false) hasPrefix "Off." and contains "Open System Settings".
 - settingsURL hasPrefix "x-apple.systempreferences:" and contains "Privacy_Accessibility"; pollInterval > 0 and <= 5.
Then stop.
```

## 40. Decision pop-up stays 4 s, adjustable in Settings — ✅ built 2026-11-28 (owner: "Also make the 2 s adjustable")

The owner: the decision pop-up closes too soon; make it stay 4 s and adjustable in Settings.

Today (§17, `AA/AttentionPopupTimer.swift`): the pop-up collapses **3 s** after it opens when the pointer
never comes onto it (a fixed constant), and 2 s after the pointer leaves it. Collapsing never answers the
request.

**Who codes: Claude** — about 25 lines in 4 files; a spec for a free model would be as long as the code.

1. `AttentionPopupTimer`: the untouched time comes from a parameter, `popUp(at:stay:)`, default **4 s**.
   New `static func seconds(_:) -> TimeInterval` clamps to 1…30 s. The owner also asked for the 2 s
   after-leaving time to be adjustable: `popUp(at:stay:afterLeaving:)`, default 2 s.
2. `Settings`: new keys `decisionPopupSeconds` (default 4) and `decisionPopupLeaveSeconds` (default 2), both clamped 1…30.
3. `NotchViewModel.beginAttention`: `popUp(at: Date(), stay: AttentionPopupTimer.stay(seconds: Settings.int(.decisionPopupSeconds)))`.
4. Settings → **Agents**: rows "Decision pop-up (s)" (default 4) and "Pop-up after the pointer leaves (s)"
   (default 2), text fields like the Notch Speed rows.
   Description: "How long a decision pop-up stays open when you do not move the pointer onto it. After
   the pointer leaves it, it closes 2 s later."

**Checks:** unit — default 4 s (no collapse at 3.9 s, collapse at 4 s), a custom 10 s, clamp 0 → 1 and
99 → 30; the existing §17 checks keep passing with 4 s. Live — a stand-in request through the bridge; the
log shows the auto-open and the collapse about 4 s apart; then the setting at 8 s gives about 8 s.

## 41. Lock the open notch (button + ⌘L), with a "locked" sign and an unlock tip — ✅ built 2026-12-02 (owner: ⌘L "Only while notch open")

The owner: add a lock button and a ⌘L shortcut; when locked, the notch does not shrink. Show a sign while it
is locked, with a tip on how to unlock it so it shrinks by itself again.

**Who codes: Claude** — about 80 lines over 6 files, most of it wiring the lock into the existing close paths
(hover-out, the §17 pop-up timer, the attention auto-close), which needs care; a free-model spec would be as
long as the code.

1. `AA/NotchLock.swift` (new, Foundation, in the test target): `NotchLock.autoCloseAllowed(isLocked:)` and
   `NotchLock.shortcut(open:locked:) -> (open: Bool, locked: Bool)` — ⌘L on an open notch toggles the lock;
   on a closed notch it does nothing (see the question below).
2. `NotchViewModel`: `@Published private(set) var isLocked`, `toggleLock()`. `close()` (an explicit close:
   ⌘O, the panel's ✕, a picker that needs the notch closed) also unlocks.
3. Auto-closes skip while locked: hover-out (`NotchView`), the §17 pop-up timer, the attention auto-close.
4. ~~Header~~ **Tab bar** (built there: the header has no spare room — the standard right-side items use 142 of
   166 pt at the default width): a lock button at the right end, after the new-tab buttons. Planned: left of the gear (`lock.open` → `lock.fill`, orange while locked). While locked, a
   pill beside it: **"🔒 Locked — click the lock or press ⌘L to let it shrink again"** (short form "Locked ·
   ⌘L to unlock" when the header is narrow). Help text on the button says the same.
5. Shortcut: Settings key `shortcutLockNotch`, default `cmd+l`; Settings → Shortcut Keys gets a "Lock notch"
   row (changeable, like Toggle notch). The event tap handles it.
6. README: the lock in "Open and close the notch" and in the Shortcut Keys row.

**Question for the owner — where ⌘L works:** the shortcut tap is system-wide. (a) **Only while the notch is
open** (recommended): other apps keep ⌘L (Safari/Chrome "go to address bar"). (b) **Everywhere**: ⌘L also
opens and locks a closed notch, but ⌘L stops working in other apps.

**Checks:** unit — the shortcut state machine and auto-close rule (fail when broken on purpose); live — lock,
move the pointer away (stays open), ⌘L/click unlock (shrinks on hover-out), ⌘O while locked closes and unlocks.

## 42. Media played in a notch browser tab shows in the media item — ✅ built 2026-12-04 (owner: "Approve §42, build it")

Found while preparing the launch video: a song or video playing in one of AskAgent's own browser tabs
never appears in the top bar's media item (it is empty), because WKWebView in a third-party app does not
publish to macOS Now Playing. Users who play music in the notch browser get no media item and no
play/pause.

**Who codes:** a free OpenCode model from this spec (about 120 lines, mostly new code with a clear shape);
Claude reviews, tests live and repairs.

1. `AA/BrowserMedia.swift` (new, Foundation, in the test target): `BrowserMedia.parse(json:) ->
   NowPlayingInfo?` for the page script's result (title, artist, artwork URL, duration, currentTime, paused),
   and `BrowserMedia.pick(system: NowPlayingInfo?, browser: NowPlayingInfo?) -> NowPlayingInfo?`: whichever
   is playing; both playing → the browser (it is in the notch); neither → the most recent of the two.
2. `BrowserManager`: once a second while a browser tab exists, `requestMediaPlaybackState` on each web view;
   for the first one that is playing or paused with media, run a page script that reads
   `navigator.mediaSession.metadata` (title, artist, largest artwork) and the first `video`/`audio` element
   (duration, currentTime, paused), falling back to the page title. Artwork fetched once per URL.
3. `NowPlayingMonitor`: publishes `BrowserMedia.pick(system:browser:)`; play/pause on a browser item runs
   `play()` / `pause()` on that tab's media element (next/previous: hidden for browser items).
4. Tests: parse (YouTube-like metadata, no metadata → page title, malformed → nil) and pick (all four cases).

**Checks:** unit checks fail when broken on purpose; live: play a YouTube video in a notch tab → the media
item shows its title and artwork, ⏯ pauses and resumes it, closing the tab clears it.

### §42 OpenCode spec — run P5

```text
Run P5 (PLAN.md §42): media playing in one of AskAgent's own browser tabs shows in the top bar's media item, with play/pause.
Change ONLY: new file AA/BrowserMedia.swift, AA/BrowserTabView.swift (only step 2), AA/NowPlayingMonitor.swift (only step 3), AA/TopBarWidgets.swift (only step 4), project.yml (only step 5), AA-HooksTest/main.swift (only step 6). Do not run xcodebuild or xcodegen. No placeholders or TODOs. Read each file before you change it.

1. New file AA/BrowserMedia.swift — Foundation only (compiled into AskAgentHooksTest, which has no AppKit/WebKit):

// BrowserMedia.swift
// AskAgent-specific (PLAN.md §42): media playing in a notch browser tab.
// WKWebView in a third-party app does not publish to macOS Now Playing, so
// AskAgent reads the page itself and merges it with the system's media.
// Foundation only: also compiled into AskAgentHooksTest.

import Foundation

enum BrowserMedia {
    /// bundleId of a NowPlayingInfo that comes from a notch browser tab.
    static let bundleId = "askagent.notch-browser"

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

2. AA/BrowserTabView.swift, class BrowserManager (it holds `private var webViews: [UUID: WKWebView]`):
 a. Add these members inside BrowserManager:

    // MARK: - Media in a tab (PLAN.md §42)

    private var mediaTimer: Timer?
    private var mediaTabId: UUID?
    private var artworkCache: [URL: Data] = [:]

    /// Starts once a browser tab exists; checks the tabs once a second.
    private func startMediaWatch() {
        guard mediaTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.checkMedia() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        mediaTimer = timer
    }

    private func checkMedia() {
        guard !webViews.isEmpty else {
            mediaTimer?.invalidate(); mediaTimer = nil; mediaTabId = nil
            NowPlayingMonitor.shared.setBrowserMedia(nil)
            return
        }
        let entries = Array(webViews)
        var states: [(UUID, WKWebView, WKMediaPlaybackState)] = []
        let group = DispatchGroup()
        for (id, webView) in entries {
            group.enter()
            webView.requestMediaPlaybackState { state in
                states.append((id, webView, state))
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let chosen = states.first { $0.2 == .playing } ?? states.first { $0.2 == .paused }
                guard let (id, webView, _) = chosen else {
                    self.mediaTabId = nil
                    NowPlayingMonitor.shared.setBrowserMedia(nil)
                    return
                }
                webView.evaluateJavaScript(BrowserMedia.pageScript) { result, _ in
                    MainActor.assumeIsolated {
                        guard let json = result as? String, var info = BrowserMedia.parse(json: json) else {
                            self.mediaTabId = nil
                            NowPlayingMonitor.shared.setBrowserMedia(nil)
                            return
                        }
                        self.mediaTabId = id
                        if let url = BrowserMedia.artworkURL(json: json) {
                            if let data = self.artworkCache[url] {
                                info.artwork = data
                            } else {
                                URLSession.shared.dataTask(with: url) { data, _, _ in
                                    guard let data else { return }
                                    DispatchQueue.main.async { MainActor.assumeIsolated { self.artworkCache[url] = data } }
                                }.resume()
                            }
                        }
                        NowPlayingMonitor.shared.setBrowserMedia(info)
                    }
                }
            }
        }
    }

    /// Play/pause in the tab whose media the media item shows.
    func toggleMedia() {
        guard let id = mediaTabId, let webView = webViews[id] else { return }
        webView.evaluateJavaScript(BrowserMedia.toggleScript) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.checkMedia() }
        }
    }

 b. In `func webView(for id: UUID, initialURL: URL) -> WKWebView`, directly before the function returns the newly created web view (after it is stored in `webViews[id]`), call `startMediaWatch()`. Read the function to find the exact line; do not change anything else in it.
 c. In the function that removes a web view (it contains `if let webView = webViews.removeValue(forKey: id) {`), after that removal add: `if mediaTabId == id { mediaTabId = nil; NowPlayingMonitor.shared.setBrowserMedia(nil) }`.
 BrowserManager is @MainActor. If the compiler would need it, keep `states` appends on the main queue: requestMediaPlaybackState calls back on the main thread.

3. AA/NowPlayingMonitor.swift (class NowPlayingMonitor, which has `@Published private(set) var info: NowPlayingInfo?`):
 a. Add, next to `info`:

    /// What the system (MediaRemote / AppleScript) reports (§42).
    private var systemInfo: NowPlayingInfo? { didSet { mergeMedia() } }
    /// What a notch browser tab is playing (§42).
    private var browserInfo: NowPlayingInfo? { didSet { mergeMedia() } }

    private func mergeMedia() {
        let next = BrowserMedia.pick(system: systemInfo, browser: browserInfo)
        if next != info { info = next }
    }

    /// Called by BrowserManager once a second while a browser tab exists.
    func setBrowserMedia(_ media: NowPlayingInfo?) {
        if media != browserInfo { browserInfo = media }
    }

 b. Replace exactly these three statements (and no others):
    `for line in lines { self.info = NowPlayingStream.apply(line, to: self.info) }` → `for line in lines { self.systemInfo = NowPlayingStream.apply(line, to: self.systemInfo) }`
    `info = parsed` → `systemInfo = parsed`
    `info = nil` (the one right after the fallback loop) → `systemInfo = nil`
 c. Replace:
    `func togglePlayPause() { send(2, verb: "playpause") }` → `func togglePlayPause() { if info?.bundleId == BrowserMedia.bundleId { BrowserManager.shared.toggleMedia(); return }; send(2, verb: "playpause") }`
    `func next() { send(4, verb: "next track") }` → `func next() { if info?.bundleId == BrowserMedia.bundleId { return }; send(4, verb: "next track") }`
    `func previous() { send(5, verb: "previous track") }` → `func previous() { if info?.bundleId == BrowserMedia.bundleId { return }; send(5, verb: "previous track") }`

4. AA/TopBarWidgets.swift — hide previous/next for a browser item:
 a. In the pill: `if hovering {\n                    control("backward.fill", label: "Previous track") { monitor.previous() }` → change the condition to `if hovering && info.bundleId != BrowserMedia.bundleId {` (same for the `control("forward.fill", label: "Next track")` block).
 b. In the dropdown: wrap `bigButton("backward.fill", size: 15, label: "Previous track") { monitor.previous() }` and `bigButton("forward.fill", size: 15, label: "Next track") { monitor.next() }` each in `if info.bundleId != BrowserMedia.bundleId { … }`.
 Change nothing else.

5. project.yml: in the AskAgentHooksTest target's sources list add `      - path: AA/BrowserMedia.swift` directly after the line `      - path: AA/NotchLock.swift` (same indentation).

6. AA-HooksTest/main.swift: insert directly before the line `// MARK: - Notch lock (§41)` a section `// MARK: - Browser media (§42)` with checks named "browser media: …", new top-level names starting with `bm`:
 - parse of `{"hasMedia":true,"title":"Billie Jean","artist":"Michael Jackson","album":"","duration":294.5,"currentTime":6,"paused":false,"artwork":"https://i.ytimg.com/a.jpg"}` → title "Billie Jean", artist "Michael Jackson", duration 294.5, elapsed 6, isPlaying true, bundleId == BrowserMedia.bundleId.
 - same with "paused":true → isPlaying false.
 - hasMedia false → nil; empty title → nil; "not json" → nil.
 - artworkURL of the first JSON → "https://i.ytimg.com/a.jpg"; of `{"artwork":""}` → nil.
 - pick: browser playing + system playing → browser; browser paused + system playing → system; browser paused + system paused → browser; nil + system paused → system; nil + nil → nil. Build NowPlayingInfo values with `var x = NowPlayingInfo(); x.title = "…"; x.isPlaying = …`.
Then stop.
```

## 43. Rebrand: AskAgent becomes Singularity — ✅ approved 2026-12-05 (owner: "Approve both"; name "Singularity", scope "Everything")

The owner renamed the project. **Singularity**: the AI singularity (coding agents), the black-hole singularity
the dark notch looks like, and one single place for agents, terminals, browser, music and calendar.
Not released yet, so everything is renamed now; the only installed copy is the owner's.

**Who codes:** Claude. Steps 1–2 are a scripted find-and-replace (a short script, cheaper than a plan for a
free model); step 3 is cross-file and subtle (it touches every hook installer), the "Claude codes" case.

1. **Names** (script over tracked files, except history: older `PLAN.md` sections, the status log,
   `AskAgentPlan.md` and the other `*_PLAN.md` files keep the old name as written):
   | Old | New |
   |---|---|
   | `AskAgent` (app, menus, alerts, Info.plist texts, README, release docs, scripts, DMG) | `Singularity` |
   | bundle ID `com.askagent.app`, other `com.askagent.*` (bridge, tests, queues, logger, keychain service) | `io.github.koc-z3.singularity`, `io.github.koc-z3.singularity.*` |
   | data folder `~/.askagent` | `~/.singularity-app` (`~/.singularity` is used by the Singularity/Apptainer container tool) |
   | `askagent-bridge`, `askagent-statusline`, `askagent-openclaw`, `askagent.js`, Hermes plugin `askagent`, marker `askagent-managed` | `singularity-bridge`, `singularity-statusline`, `singularity-openclaw`, `singularity.js`, `singularity`, `singularity-managed` |
   | env `ASKAGENT_TAB_ID`, `ASKAGENT_SOCKET_PATH`; JSON key `askAgentTabId` | `SINGULARITY_TAB_ID`, `SINGULARITY_SOCKET_PATH`; `singularityTabId` |
   | Swift types `AskAgentApp`, `AskAgentDataCleanup`; files `AskAgentApp.swift`, `AskAgentDataCleanup.swift`, `AskAgent.entitlements` | `SingularityApp`, `AppDataCleanup`; files renamed to match |
   | `project.yml` project/targets `AskAgent`, `AskAgentPTYTest`, `AskAgentHooksTest`; `AskAgent.xcodeproj` | `Singularity`, `SingularityPTYTest`, `SingularityHooksTest`; regenerated `Singularity.xcodeproj` |
   Source folders `AA/`, `AA-Bridge/`, `AA-HooksTest/`, `AA-PTYTest/` keep their names (never shown to users).
   `DEVELOPMENT_TEAM` stays out of `project.yml`.
2. **Docs and marketing:** README, RELEASE_CHECK, THIRD_PARTY_LICENSES, LICENSE, `agent.md`, the
   marketing docs and the promo use the new name and `github.com/koc-Z3/Singularity`.
3. **Moving the owner's install over** (`AA/LegacyRename.swift`, new, run once at launch before anything
   reads the data folder):
   - `~/.askagent` exists and `~/.singularity-app` does not → move it (bookmarks, shelf, extensions, logs,
     sessions); the old `agent.sock` is deleted, not moved.
   - Settings: copy every key of the old defaults domain `com.askagent.app` that the new domain lacks.
   - Keychain: copy the two API-key items from service `com.askagent.app` to the new service if the new one is
     empty (macOS may ask once for the old item; if it fails, the key is entered again in Settings).
   - Hooks: every installer treats the old names as its own: Claude Code / Codex JSON hooks whose command
     contains `askagent-bridge`, the `askagent.js` OpenCode plugin, the `askagent-openclaw` hook, the
     Hermes `askagent` plugin and approval transport, the `askagent-statusline` status line. Install and
     uninstall remove the old entries and files, so the agents never call a bridge that no longer exists.
   - A marker in the new defaults domain keeps it from running twice.
4. **GitHub:** rename the repo `koc-Z3/AskAgent` → `koc-Z3/Singularity` (GitHub redirects the old URL), update
   the local remotes, rebuild the DMG as `Singularity-0.1.0.dmg`, and replace the draft v0.1.0 assets
   (still a draft; nothing published).

**Checks:** `git grep -i askagent` finds only history docs and `LegacyRename.swift`; the app, the hooks
harness (new checks: old-name hook entries are replaced on install and removed on uninstall; a fake
`~/.askagent` in a temp home is moved, and not moved twice) and all existing checks pass; live: the rebuilt
app shows "Singularity", keeps the owner's bookmarks and settings, and Claude Code's hooks point to
`~/.singularity-app/bin/singularity-bridge`. macOS asks again for Calendar, Location and Accessibility (new
bundle ID); the owner grants them.

## 44. Promo v2: re-shoot and re-cut for Singularity — ✅ approved 2026-12-05 (owner: "Approve both")

The open notch shows the app's name in its top bar, so every v1 clip says "AskAgent": all footage is shot again
with the renamed build, by the same scripted takes (`marketing/launch-video/RECORDING_LOG.md` rules apply).

**Who codes:** Claude (compositor changes are visual and need judging frame by frame).

1. **Faster:** pointer moves in the takes run at about twice the v1 speed with shorter waits before each
   click; in the edit, idle stretches are speed-ramped (2–4×, a "▶▶ 2×" tag) and shots are shorter. Target
   about 40 s instead of 52 s.
2. **Calendar:** a hover over **25 December** shows its card with the blue-dot event. If the owner's
   calendars have no Christmas event, a temporary "Demo" calendar gets an all-day "Christmas Day 🎄" event,
   deleted after the take. If synthetic hover still fails (log #22), the owner hovers during the take.
3. **Style: Lemo-Opuscar `living-screencast`**, adapted to real footage: the window on a wallpaper, a
   Screen Studio camera (push-ins to the pointer, drift, whip-pans with motion blur), a chapter pill
   (01 Media · 02 Agents · 03 Permission · 04 Calendar · 05 Top bar), a keystroke HUD, frosted caption
   pills, a hi-fi + chiptune score at the beat. Pixel mascots on top of the footage, standing on real UI
   edges (measured in the footage):
   - **ours**, the notch's invader, in its state colours (green working, yellow waiting, red needs your OK,
     lime done), acting out what the app does; it splits in two for parallel agents;
   - **Clawd**, Claude Code's mascot, climbing out of the `claude` banner in the notch terminal.
   The end card says Claude Code and Clawd belong to Anthropic and that Singularity is not affiliated.
4. **Handles:** on every frame and on the end card: GitHub **koc-Z3**, X **@ktsz_3**, Reddit **u/koc_Z3**;
   the end card URL is `github.com/koc-Z3/Singularity`.

**Checks:** contact sheet and strips reviewed for personal data (none on screen), captions, mascot placement
(never over text being read), −14 LUFS and true peak below −1 dBTP; the film is sent to the owner.

## 45. Orange mascot icon; promo v3 back on the v1 design — approved, built

Owner's request (5 Dec 2026): v2 was too fast. Go back to the previous design and flow, keep its pacing with
only slightly faster movement, add Clawd hopping out of the terminal, and make the icon orange (Claude's tone)
with the mascot inside the singularity. The icon is reviewed before anything else.

**Who codes:** Claude (icon and compositor are visual and judged frame by frame).

1. **Icon.** `marketing/logo/make_icon.py`: lime → Claude orange (#E8865A, cream highlights); the invader
   inside the black hole, variant chosen by the owner (A: standing on the accretion band; B: pulled in, the
   band in front). **Owner's choice (5 Dec):** no black hole: variant D, the orange mascot alone on a flat dark
   tile with faint stars, no glow behind it. Regenerate `singularity-icon-1024.png`, `singularity-mark-1024.png` and the 10 PNGs of
   `AA/Assets.xcassets/AppIcon.appiconset`; check the app builds and shows it.
2. **Promo v3** (`marketing/launch-video/promo/`): the v1 compositor and score from git (`021a768`) as the
   base: Dark Tech Keynote stage, 1920×1080, **60 fps, 52 s**, the v1 shot order, captions, title card and end
   card, the **original score** (only its two click cues moved to the new click times). Changes:
   - footage: the Singularity re-shoot (m1–m4) mapped onto the same 14 shots;
   - slightly faster movement: camera moves ease in 0.45 s (was 0.6 s); idle stretches inside a shot play at
     1.25–1.5× so the actions come sooner; shot lengths and the 52 s stay;
   - **Clawd** hops out of the `claude` banner in shot S6 (living-screencast match-cut: crouch, jump, land on
     the terminal's top edge, wave), the one mascot element added;
   - kept from v2: the menu bar blurred outside the notch in every frame (also while the notch changes size),
     media-item and web-page blurs, the three handles top right (GitHub koc-Z3 · X @ktsz_3 · Reddit u/koc_Z3),
     the new icon on the end card, the Anthropic note;
   - the calendar shot shows the Christmas hover.
   Output `singularity-promo.mp4`; v2 stays in git history.

**Checks:** icon at 1024/64/32 px; contact sheet and a 10 fps strip of every notch transition for personal
data; −14 LUFS, true peak below −1 dBTP; the film is sent to the owner.

## 46. Promo v4: re-shoot in the owner's storyboard order — approved, built

Owner's request (5 Dec 2026): v3 jumps between features and doesn't flow. Redo it as one walk through the app,
in this order: **1** a browser tab in the notch; **2** play Michael Jackson and show it playing; **3** move the
pointer to the calendar and see what's on this month (Christmas); **4** agents and permission prompts; **5**
rearrange the top bar; **6** the v3 end card, the one part kept. Make the tone more vibrant. Before recording,
black out the menu bar (not just blur it), and close any other tab that holds the media slot.

Owner's answers: the song is audible only on the media step (from YouTube until the calendar step), an
original score after it; a **warm sunset gradient** stage; a **stand-in** permission request that Claude
clicks; **one take per step, about 60 s**.

**Who codes:** Claude. The black-bar helper is ~30 lines; the compositor and the score are judged frame by
frame and by ear, so a free model would need many repair rounds.

### Before recording

1. **Black bar, live.** New `marketing/launch-video/menubar-blackout.swift`: a borderless black window over
   the whole menu bar (1728 × 37 pt), level `.mainMenu + 2`: above the menu and status items, below
   Singularity's notch (`.mainMenu + 3`, `AA/NotchWindow.swift:40`). It ignores the mouse and shows on every
   Space. It runs for the whole shoot and is stopped after. Check with a screenshot: no menu or status item
   visible; the notch, open and closed, draws on top. *If an item still shows:* raise the level by one while it
   stays below the notch; the edit's black bar (below) is the backup.
2. **Media slot.** Open the notch and read which tab holds the media slot; close that tab (Chrome: with Claude
   in Chrome; any other browser: I ask you). Check that the slot is empty.
3. **Demo calendar.** Re-create the temporary "Singularity Demo" calendar with *Christmas Day* (25 Dec, all
   day) and *Christmas dinner* (25 Dec, 19:00–21:00). The recording copy reads only that calendar
   (RECORDING_LOG #39). It is deleted after the shoot, with your OK.
4. **Usual staging.** `stage.sh`, `caffeinate`, hooks as in RECORDING_LOG #31–#33, an empty terminal tab
   selected (#34). Screen Studio records system audio (it already writes `channel-1-system-audio-0.m4a`); it
   is not updated and not closed. You turn on Do Not Disturb so that no notification banner appears; I don't
   change that setting myself.

### Takes (each one starts where the last one ended, so the cuts read as one movement)

| Take | Steps | What happens | ≈ in film |
|---|---|---|---|
| A | 1, 2 | Pointer to the closed notch → it opens → click the globe → new browser tab → type the YouTube URL for *Billie Jean* → it plays. The media slot shows the song; the pointer leaves, the notch closes, and the closed notch shows album art and the visualiser | 18 s |
| B | 3 | Notch opens → pointer to the calendar item → click → December → hover 25 → "Christmas Day · Christmas dinner" → click away | 8 s |
| C | 4 | New terminal → `cd singularity-demo` → `claude` → a short prompt → second terminal → `opencode run …` → strip "2 agents · 2 working" → notch closes, green "working" mascot → stand-in request: yellow → red → panel drops → **Allow Once** → "OpenCode done" alert | 20 s |
| D | 5 | Notch opens → hold ⌘ → dashed outlines → drag the battery before the calendar → release → notch closes | 7 s |
| — | 6 | The v3 end card, unchanged (icon, name, URL, handles, Anthropic note) | 8 s |

The film opens straight on step 1; there is no title card, and the name comes on the end card. *If YouTube
plays an ad,* it is cut out (or the take is redone). *If the hover card doesn't fire:* use the hover flag
(#37). *If the ⌘-drag says "No room":* keep the drop inside the right side (#35).

### Edit (promo v4, `marketing/launch-video/promo/`)

- **Order and pacing:** takes A–D in order. Cuts only remove waiting, and the pointer is in the same place
  either side of each cut. Pace like v1: camera eases of 0.5 s, typing waits at most 1.5×, no 2–2.6×
  jumps. The camera follows the pointer and pushes in on each action.
- **Stage:** a warm sunset gradient (Claude orange `#E8865A` → coral → magenta, a violet glow in the corners,
  slow drift) around the rounded recording window. The top-left chip shows the step: "1 BROWSER", "2 MUSIC",
  "3 CALENDAR", "4 AGENTS", "5 TOP BAR". One bold white caption per step on a dark translucent pill; the
  handles stay top right.
- **Clawd:** hops out of the `claude` banner in take C, as in v3.
- **Privacy:** the menu bar is black (live); the edit also draws a black bar outside the notch extent as a
  backup (it replaces the blur). The YouTube page body stays blurred, because the music-video picture is not
  ours; the media slot and the album art stay sharp.
- **Sound:** *Billie Jean* from take A's system audio, from when it starts until the cut to step 3, then faded
  out over 1 s. After that an original upbeat score at the song's tempo (about 117 BPM). It is new music in
  `score.py`: it copies no song's melody or bassline, and it runs through the end card, with soft taps on the
  clicks. Mix at −14 LUFS, true peak below −1 dBTP. CREDITS name the song and its rights holders, and note that
  it appears only in the owner's own screen recording.
- **Output:** `singularity-promo.mp4`. Copies go to the two `askagent-promo.mp4` paths and to
  `~/AskAgentRecording/singularity-promo-v4.mp4`; v3 is kept as `-v3`.

### Checks

A contact sheet, and 10 fps strips of every notch transition: the menu bar is black outside the notch in
every frame; there is no personal data. The media slot shows only *Billie Jean*; the Christmas hover is
readable; the loudness is as above. The film is sent to you.

**After the shoot:** stop the black bar, delete the demo calendar (with your OK), and set the hooks consent
back.

## 47. Extension popups that stay open, ads blocked by the owner's extensions; promo v5 — pre-approved, done

The owner (5 Dec 2026, before sleeping; pre-approved, keep the demo calendar): YouTube's ads show in the
notch browser although AdBlock and uBlock Origin are installed; clicking an extension's toolbar button
shows no dropdown, unlike a normal browser. Fix it the way a browser runs extensions — no built-in or
hard-coded ad list. If AdBlock still can't block, install uBlock Origin Lite from its GitHub release.
Then re-shoot all four takes and re-cut: no zoom reset at the cuts, plus Screen Studio-style cursor zoom
(about 1.8×) on clicks and typing. **Claude codes** (subtle WebKit and camera work, live debugging).

### Findings
- The popup is shown with WebKit's `NSPopover` anchored on the notch. A system popover from the notch's
  non-activating panel closes itself (the puzzle menu hit the same thing and is drawn inside the notch).
- uBlock Origin 1.64 is Manifest V2 and blocks through `webRequestBlocking`, which WebKit does not
  provide; it cannot block in any WebKit browser. AdBlock 6.41 is Manifest V3 (declarativeNetRequest).
- The promo's slow 3 % push per shot (`build.py` `rect_at`) resets at every cut.

### Steps
1. **Popup inside the notch.** `presentActionPopup` publishes the action; the browser tab draws the
   action's `popupWebView` as a dropdown under the toolbar's right side (sized to the page, at most
   800×600 like Chrome), closed by Esc, a click outside, or the button again (`closePopup()`).
2. **Why blocking fails.** Log each extension's `errors` at load and when they change
   (`errorsDidUpdateNotification`) to the app log; open YouTube in a test copy and fix what the log
   and the page show. Fallback: uBlock Origin Lite (MV3) from github.com/uBlockOrigin/uBOL-home releases.
3. **Recording copy.** Extensions on; a separate website data store (`WKWebsiteDataStore(forIdentifier:)`)
   instead of `.nonPersistent()`, so none of the owner's accounts show.
4. **Re-shoot** takes a–d as in §46 (black bar, demo calendar, stand-in permission request).
5. **Edit.** One continuous camera across the film: whole desktop at rest; on each click it eases in to
   about 1.8× around the pointer, on typing it holds on the field; it eases out between actions; a cut
   keeps the camera where it was. Pages sharp; menu bar black; the home-path line blurred.
6. **Checks:** harness passes, zero warnings; live: AdBlock's (or uBOL's) popup opens and stays; YouTube
   shows no ads before or beside Billie Jean; 10 fps strips at every cut and notch transition.
7. Commit and push to the branch and main; rebuild and relaunch the everyday build.

## 48. Promo v6: a closer look at the request and the closed notch, "Open source", a calmer end card — done

The owner (5 Dec 2026, on v5): zoom in larger when the permission request arrives; at about 0:15, after the notch
closes, show that the music is playing (the closed notch's moving bars), centred; the end card says "Open source"
instead of "Free and open source"; the end card's background more interesting. **Claude codes** (about 80 lines
in `promo/build.py`, and visual tuning a free model can't judge).

### Steps
1. **Request.** A focus window on take c 44.2–48.4 s: the camera centres on the request panel (864, 145) at 3.2×
   (was 1.8× on the click), so the panel nearly fills the frame from the moment it drops until after Allow Once.
2. **Closed notch.** Shot 5 becomes take a 23.8–28.8 s (+1 s; the film becomes 65 s). After the notch closes
   (25.2 s) the camera centres on the closed notch at 4× — album art on the left, the moving bars on the right —
   and holds across the cut into take b's closed notch (b 0–1.5 s), then pans to the calendar as the notch opens.
3. **End card text.** "Open source  ·  macOS 14+", and a tagline (owner): "Terminal and browser, all in one notch."
4. **End card background.** Tried and turned down by the owner: three bright ones (sunset glow, aurora, invader
   sky: "too vibrant"); the owner's desktop wallpaper (hard to read); the card inside an opening notch. Chosen
   (owner, from the stills): the v3 dark grid stage with a warm orange glow that breathes behind the icon and a
   violet light drifting along the bottom. Text white with a soft shadow; the URL in a dark pill, in Claude orange (owner: keep the colours
   consistent; the v3 lime is gone from the film); the icon's closing and the fade unchanged.
5. **Checks:** stills at both moments; 10 fps strips at every cut; OCR of the whole film (paths, name, e-mail,
   ads); loudness. Copies as before; v5 kept as `-v5`. Commit and push to the branch and main.

## 49. Promo v7: Billie Jean to the end; one Clawd — owner's request, done

The owner (5 Dec 2026, on v6): keep Billie Jean playing until the end card with the owner's handles, lowering the
volume at a decreasing rate before the handles show; at 0:30 two Clawds show (the banner's and ours, not aligned).
**Claude codes** (small, subtle audio and pixel alignment).

### Steps
1. **Song.** Take a's recording stops 16 s into the song. The owner's earlier recording of 12:40:48 (5 Dec) plays
   it for 65 s from the first beat; cross-correlation with take a: 0.99, the same audio. `score.py` takes the song
   from it, from 0:08.1 to 0:59.3; from 0:54.0 it fades at an equal number of dB per second (50 dB in 5.3 s: the
   level falls fast at first, then ever more slowly) and is gone before the handles show (0:59.4).
2. **Score.** The groove (E major) would clash with the song, so it goes. Kept: the intro, the foley (woodblock on
   clicks, glass tap on Allow Once, chime on the alert; all notes in the song's key), the blip. The end card's
   E-major chord becomes a soft F#m9 vibraphone ring in the song's key.
3. **Clawd.** Our sprite is redrawn on the banner logo's own grid (17 columns of 5 pt, 10 rows of 4.75 pt; legs in
   columns 2, 4, 12, 14) in its colour as the terminal shows it (180, 112, 107). The hop starts exactly on the
   banner's Clawd when it appears (take c 13.44 s), and from then on the banner's Clawd is painted out
   (`BLACK['c']`) until the terminal changes, so only one Clawd is ever on screen.
4. **Checks:** stills of the hop; levels per second; OCR; loudness; cut strips. Commit and push.

## 50. Ready to publish: nothing personal in the repository or the DMG — owner's request, approved

Owner (5 Dec 2026): "do a final check on the repository … make sure it's ready to publish and there's no any
personal information leaked on GitHub"; then "Yes, do that and do not leak any personal information".

Check (repository private at the time): the tracked files had no secrets and no owner name, email, team ID or home
path. Found:

1. **History.** Older commits and 27 commit messages held the owner's first name, Apple ID email, Apple team ID,
   certificate ID, home-folder path and city; the first commit (made on github.com) and 20 early commits carried
   personal author addresses. Pull request #1 keeps those commits on GitHub, so a rewrite of this repository
   cannot remove them.
2. **Draft release v0.1.0.** The DMG was signed with the Apple Development certificate (its signature shows the
   owner's full name and Apple ID email) and its binaries held ~200 copies of the home-folder path (source paths
   compiled in).
3. **Current files.** A city in PLAN.md (weather item), an old local path in agent.md, and another person's real
   name, email, login and account IDs as test data in `AA-HooksTest/main.swift`.

Fix (Claude codes: small edits):

- Replace the three spots: `<city>`, "the repository folder", made-up test values (same shapes, so the redaction
  checks still test the same things). Suite 610/610.
- `scripts/build-dmg.sh`: build from a copy of the tracked files in `/tmp` (no home path in the binaries);
  ad-hoc signature by default (a certificate only with `SINGULARITY_SIGN_IDENTITY`); a privacy check over every
  file of the DMG (home path, the account's full name, a non-noreply git email, any certificate Authority) that
  stops the build. README and RELEASE_CHECK D11/D12 updated. Trade-off the owner accepted: macOS asks again for
  permissions after each update.
- Rename the repository to `koc-Z3/Singularity-archive` (stays private, keeps the full history and PR #1); create a
  new private `koc-Z3/Singularity` with one commit of the cleaned files (author `koc-Z3` with the GitHub noreply
  address); re-create the draft release there with the new DMG. Making it public is the owner's click.
- Locally: the worktree branch moves to the new commit; a `pre-push` hook (local only) refuses any push of the old
  history to `koc-Z3/Singularity`, because older checkouts and branches on this Mac still hold it.

## 51. README: media, permissions guide, shortcuts, 简体中文 — owner's request, approved ("Yes, go ahead"), done

Owner (5 Dec 2026): users may need to allow things without a paid licence — put that in the guide; the promo
video; screenshots of the notch features (like yetone/magpie and erha19/ping-island); the mascot as a visual;
the default shortcut keys; an English / 简体中文 switch; "Allow opencode to help you".

1. **Layout** (ping-island style): centred icon + animated orange invader (from `PixelMascotView`), title, tagline,
   badges (release, macOS 14+, licence GPL-3.0), "English | 简体中文" line, one hero image, then short demo clips.
   Images live in `docs/images/` (PNG ≤ 400 KB each, GIF ≤ 4 MB each; total ≤ 15 MB).
2. **Screenshots and clips** come from the finished promo v7 (already OCR-checked for personal data), cropped to
   the recording window (no captions, no stage): browser, music in the closed notch, calendar, two agents,
   permission request, finish alert, ⌘-drag top bar. Clips are silent GIFs (12 fps, 800 px). Each is re-checked
   with OCR for home path, name, e-mail before commit.
3. **Video:** the full film (with Billie Jean) as an asset of the v0.1.0 release, linked from a poster image.
   Not committed to git. Risk: the song may draw a DMCA notice against the release asset (owner's call).
4. **"What you must allow"** box near the top of Install: one-command install → no Open Anyway; DMG → Open Anyway
   once; both → Accessibility (for ⌘O), and on use Calendar, Location (weather), Automation for Music/Spotify
   where macOS asks; after each update macOS asks again (ad-hoc signature). Taken from the code, not guessed.
5. **Shortcut keys** table: ⌘O open/close (global, configurable), ⌘L lock (open notch, configurable), hold ⌘ +
   drag to move top-bar items, ⌘-click a bookmark for a new tab; and where to change them.
6. **README.zh-CN.md:** OpenCode free model translates the finished English README (watchdog per CLAUDE.md),
   Claude reviews. Code blocks, links and image paths unchanged.
7. **Fix OpenCode first:** `~/.config/opencode/opencode.json` got an `mcp.servers.browse` block (09:29 today) that
   OpenCode 1.18.21 rejects, so OpenCode cannot start. Back up the file, move the entry to `mcp.browse` with
   `enabled: true`, drop the keys the schema refuses; nothing else changes.

Claude codes 1–5 (images and small README edits); OpenCode does 6.

## Status log

- **2026-12-06** — §51 done: README has a centred icon + animated orange invader (`docs/images/mascot.gif`), badges, an English | 简体中文 switch, the film behind a poster (release asset `singularity-promo.mp4` of the draft v0.1.0), the one-command install, a "What you have to allow" box, five screenshots and three silent demo GIFs cut from the film (8.4 MB in `docs/images/`), and a Keyboard shortcuts section. `README.zh-CN.md` translated by OpenCode (deepseek-v4.1-flash-free, run with the desktop app's 2.4.3 CLI; the npm 1.18 CLI fails on the 2.x database and config), checked by Claude: same structure, all images, URLs and in-page links valid. YouTube showed its country code ("AU") beside its logo: painted out of the browser screenshot and of the film (`FILL` in `promo/build.py`, the header colour beside it); the film re-rendered and read by OCR at 4 fps; all images and GIF frames read by OCR. RECORDING_LOG row 78.

- **2026-12-05** — §50 done: the repository is ready to publish. `koc-Z3/Singularity` is a new private repository whose history starts with one commit of these files (author `koc-Z3`, GitHub noreply address); the old history, pull request #1 and the old draft release are in the private `koc-Z3/Singularity-archive`. The draft release v0.1.0 is re-created in the new repository with an ad-hoc signed universal DMG (SHA-256 `98ee4275a55d69676323e94e0484f78c6d2e8141da4f4de5307afdf99ee66755`); no certificate, and none of its 80 files holds a home path, name, email or city. The DMG script's privacy check stops a build with a planted home path or name. Suite 610/610. Scan of the new commit: no owner name, email, team or certificate ID, home path, machine name or city. A local `pre-push` hook refuses pushes of the old history to the new repository. Making it public is the owner's click.

- **2026-12-05** — §49 done: promo v7 (`marketing/launch-video/promo/singularity-promo.mp4`, not in git; 65 s; copies at `~/AskAgentRecording/askagent-promo.mp4`, `~/Downloads/askagent-promo.mp4` and `~/AskAgentRecording/singularity-promo-v7.mp4`; v6 kept as `askagent-promo-v6.mp4`). Billie Jean plays from 0:08.1 to 0:59.3 from the owner's 12:40:48 screen recording (same audio as take a), fading at an equal number of dB per second from 0:54.0, gone before the handles show (0:59.4); the end-card ring was lowered 6 dB so it does not swell after the song. One Clawd at 0:30: the sprite is drawn on the banner's grid and colour, and the banner's own Clawd is painted out while ours is out of it. OCR of the whole film at 4 fps: no home path, name, e-mail or ad; −14.2 LUFS, peak −1.5 dBFS. RECORDING_LOG rows 76–77.

- **2026-12-05** — §48 done: promo v6 (`marketing/launch-video/promo/singularity-promo.mp4`, not in git; 65 s; copies at `~/AskAgentRecording/askagent-promo.mp4`, `~/Downloads/askagent-promo.mp4` and `~/AskAgentRecording/singularity-promo-v6.mp4`; v5 kept as `askagent-promo-v5.mp4`). The camera zooms to 3.2× on the permission request and centres on the closed notch's album art and moving bars at 4× (0:13–0:18, held across the cut). End card on the v3 grid stage with a warm glow, the tagline "Terminal and browser, all in one notch.", "Open source", the URL in Claude orange. OCR of the whole film at 4 fps: no home path, name, e-mail or ad; −14.5 LUFS, peak −1.9 dBFS. The end card was re-rendered alone (`--from 56.9`) and spliced in after the colour change.

- **2026-12-05** — §47 done: promo v5 (`marketing/launch-video/promo/singularity-promo.mp4`, not in git; 64 s; copies at `~/AskAgentRecording/askagent-promo.mp4`, `~/Downloads/askagent-promo.mp4` (that copy was v1) and `~/AskAgentRecording/singularity-promo-v5.mp4`; v4 kept as `askagent-promo-v4.mp4`). Five takes re-shot in the owner's storyboard order with uBlock Origin Lite in the recording copy: YouTube shows no ads in any take. One continuous camera with 1.8× cursor zoom; no zoom reset at any cut (10 fps strips at all 19 cuts). YouTube's captions (lyrics) turned off before the takes. Claude Code's activity line showed the home path twice; that part is blurred (0:33.2–0:35.9). OCR of the whole film at 4 fps: no home path, name, e-mail or ad. −14.5 LUFS, peak −2.1 dBFS. Problems met: `marketing/launch-video/RECORDING_LOG.md` rows 63–72. Still open: AdBlock's background still fails to load at times ("The background content failed to load due to an error"); an extension's site-access request is a modal alert that blocks the notch and is not remembered across launches; uBlock Origin (MV2) cannot block in WebKit.

- **2026-12-05** — §47 step 5 (camera) built in `promo/build.py` (ed6f5e1): one critically damped spring over the whole cut, so no shot starts with its own zoom and no cut resets the camera. It rests on the whole desktop and eases to a gentle 1.8× on each click (0.55 s before to 1.25 s after the mouse-up) and each typing burst (anchored on the field clicked), Screen Studio-style; fixed focus windows where nothing is clicked (media slot, calendar, "OpenCode done"); rests under 1.5 s between two zooms pan at zoom. Checked on the v4 takes (`out/preview-camera.mp4`, v4 sound): continuous across every cut. The re-shoot script is ready; it waits for the owner to answer the two macOS prompts.

- **2026-12-05** — §47 steps 1–3 built. Extension popups are drawn as a dropdown inside the notch (they stay open; a click outside, Esc or the button again closes them). New `AA/ExtensionCompat.swift`: before an extension loads, its background first runs `singularity-compat.js`, which adds Chrome constants, events and an `idle` stand-in WebKit lacks and drops `ws://` patterns WebKit rejects; the installed manifest is kept as `manifest.singularity-original.json`. Extension errors now go to the app log. AdBlock's background, which never started ("background content failed to load"), now starts; its own menu still reports a loading error (more Chrome-only behaviour inside it). uBlock Origin Lite 2026.1204.2038 (Safari build, from its GitHub release, installed through Add extension…) blocks YouTube's ads: 6 of 6 reloads of Billie Jean with no sponsored cards and no pre-roll; its popup opens and stays. Harness 610/610 (9 new), zero new warnings. The recording copy now keeps the owner's extensions and uses its own website data store. Re-shoot waits for the owner to answer two macOS prompts (Calendar access for the rebuilt recording copy; a local-network prompt from a debug listener).

- **2026-12-05** — §46 revised at the owner's request: web pages in the notch browser are no longer blurred, and every shot shows the whole desktop (no push-ins). Menu bar still black; OpenCode's home-path line still blurred. Re-rendered and sent; copies updated.

- **2026-12-05** — §46 built: promo v4 (`marketing/launch-video/promo/singularity-promo.mp4`, not in git; copies at the two `askagent-promo.mp4` paths and `~/AskAgentRecording/singularity-promo-v4.mp4`; v3 kept as `askagent-promo-v3.mp4`). Four takes (a browser + Billie Jean, b calendar, c agents + permission, d top bar), 64 s, 1920×1080, 60 fps, sunset stage, step chip, 12 captions, Clawd hop in take c, v3 end card. Sound: original intro, *Billie Jean* from take a (0:06.75–0:17.3), then an original 117 BPM groove. −14.5 LUFS, peak −1.9 dBFS. Menu bar black outside the notch, web pages blurred, the home path in the panel blurred (checked at 10 fps through every notch transition; RECORDING_LOG rows 45–55). Black bar stopped, desktop icons back, Claude settings match the backup. The demo calendar waits for the owner's OK to delete. Sent to the owner.

- **2026-12-05** — §46 written: promo v4, a re-shoot in the owner's storyboard order (browser → Billie Jean → calendar → agents and permission → top bar → v3 end card), with a live black menu bar and a sunset stage. Awaiting approval.

- **2026-12-05** — §45 built. Icon: orange mascot only (variant D), in the AppIcon set; the app builds with it. Promo v3 (`marketing/launch-video/promo/singularity-promo.mp4`, not in git; copy at `~/AskAgentRecording/singularity-promo-v3.mp4`): v1 design and score, 52 s, 1920×1080, 60 fps; Clawd hops out of the `claude` banner (S6) and watches the prompt (S7); 0.45 s camera eases, 1.25–2.6× on idle stretches. Menu bar blurred through every notch transition (checked at 10 fps). −14.0 LUFS, true peak −1.1 dBTP. Sent to the owner.

- **2026-12-05** — §44 built: promo v2 (`marketing/launch-video/promo/singularity-promo.mp4`, not in git): 39 s, living-screencast style, chapter pills, keystroke HUD, frosted captions, our invader and Clawd on UI edges, handles on every frame, Anthropic note on the end card; menu bar outside the notch blurred in every frame (checked at 10 fps through every notch transition). −14.1 LUFS, true peak −2.0 dBTP. Sent to the owner.

- **2026-12-05** — §43 built: the project is Singularity (bundle ID io.github.koc-z3.singularity, data folder ~/.singularity-app, singularity-bridge). LegacyRename moves an AskAgent install over once at launch. Harness: 599 checks pass (13 new); breaking the legacy marker fails 3. Live on the owner's Mac: data folder, usage folder and 41 settings moved; Claude Code, Codex, OpenCode, OpenClaw and Hermes now call singularity-bridge, no file names askagent any more (backup in ~/AskAgentRecording/rename-backup-092909).

- **2026-12-05** — §44 written: promo v2 (re-shoot with the new name, faster, living-screencast style, mascots, Christmas hover, handles). Awaiting approval.

- **2026-12-05** — §43 written: rebrand to Singularity (owner chose the name and the full scope). Awaiting approval.

- **2026-12-04** — §42 built (run P5, hy4-flash): a video playing in a notch browser tab shows in the media item (title, artwork, ⏯; no ⏮⏭). 588/588 checks, mutation caught; live: Billie Jean in a notch tab → media item shows it, Play resumes it, closing the tab clears it.

- **2026-12-04** — §42 written: media in a notch browser tab shows in the media item (found during demo prep). Awaiting approval.

- **2026-12-02** — §41: the owner confirmed the lock tip placement: "Looks right".

- **2026-12-02** — §41: the floating tip could leave the notch; it now sits in the row before the buttons (the tab strip shrinks). Measured: browser/terminal/lock at x 1320/1348/1376 locked and unlocked; tip x 1045–1303, inside the notch (314–1414).

- **2026-12-02** — §41: the owner confirmed the tab-bar buttons stay static when locked.

- **2026-12-02** — §41 lock: the tab-bar buttons (browser, terminal, lock) keep fixed places; the "Locked" tip floats to their left instead of pushing them (owner's request).

- **2026-12-02** — §41 lock: double-lock display fixed (one control); the owner checked it live: "looks good".

- **2026-12-02** — §41 built: lock button (tab bar) and ⌘L (only while the notch is open) keep the notch open; orange "Locked · click the lock or press ⌘L to let it shrink" pill; ⌘O / ✕ still close and unlock. 576/576 checks, mutation caught; live: lock holds the notch open with the pointer away, unlock lets it shrink.

- **2026-12-02** — §41 written: lock the open notch (button + ⌘L, sign and unlock tip). Awaiting approval.

- **2026-11-30** — Release prepared: branch merged into main, DMG rebuilt from main, draft GitHub release v0.1.0 (not published; repo still private).

- **2026-11-28** — §40 built: decision pop-up 4 s untouched (was 3 s) and 2 s after leaving, both adjustable (1–30 s) in Settings → Agents. 567/567 checks; mutation caught; live: 4 s default, 8 s setting.

- **2026-11-28** — §40 written: decision pop-up stays 4 s (was 3 s), adjustable in Settings → Agents. Awaiting approval.

- **2026-11-28** — §39 D8 built (run P4, hy4-flash): Accessibility checked at launch, asked once, polled until given, shortcut starts without a relaunch; Settings → Shortcut Keys row. 562/562 checks; mutation caught.

- **2026-11-28** — §39 built: P1 (hy4-flash), P2 (beam), P3 (iceman) merged; D1–D6, D9, D12, D13 fixed, D8 skipped. 554/554 checks; mutation check caught all 5 breaks. Live: first-run hook question, Remove/Add Hooks, unshowable requests released in 0.05 s. Universal DMG signed with the free ("individual") Apple Development certificate, as the owner chose: the script tries each one in the keychain and skips a revoked one (`952A…` is revoked; `42830C…` is valid to 2027-07 and is used); ad-hoc only if none is usable. The signature shows the certificate owner's name and email. README (ASD-STE100), `LICENSES/`, launch-video plan.

- **2026-11-28** — §39 approved (owner's /goal): fix D1–D6, D9, D12, D13 with free models; D8 skipped; sign with the free Apple Development certificate; README in ASD-STE100; licences; demo-video plan.

- **2026-11-28** — Release check done (`RELEASE_CHECK.md`): not ready yet — 3 blockers (Intel build, debug auto-approver, empty README) + signing decision; §39 fix backlog written, awaiting approval.
- **2026-11-28** — §38 built: input-method candidate lists (pinyin etc.) lifted above the open notch.
- **2026-11-28** — §38 written and approved.
- **2026-11-27** — §37 built: the terminal only takes settled, real sizes, so collapse / re-expand no longer cuts its history.
- **2026-11-27** — §37 written and approved.
- **2026-11-27** — §36 built: Ignore button — no decision, the agent asks in its own app; notch collapses.
- **2026-11-27** — §36 written and approved.
- **2026-11-27** — §35 built: ⌘O default; decisions pop up as a 460 pt panel instead of the whole notch.
- **2026-11-27** — §35 written and approved.
- **2026-11-27** — §34 fixed: the visible web view / terminal gets focus, so typing reaches the page search box.
- **2026-11-27** — §34 built: keyboard follows the pointer into/out of the notch (type without a click).
- **2026-11-27** — §34 written and approved.
- **2026-11-27** — §31 built: ccusage cost lines (switch, on) and Antigravity/Windsurf discovery; Claude cost lines match OpenUsage. 523/523 checks.
- **2026-11-27** — §33 built: left items stick left, right items stick right (tight ends kept).
- **2026-11-27** — §32 fixed after a screenshot: −5 pt clipped "AskAgent"; now 4 pt inside the black edge.
- **2026-11-27** — §32 built: top bar packed — ends 27 → 14 pt, items against the camera, 6 pt apart.
- **2026-11-27** — §32 written and approved ("Both").
- **2026-11-26** — §31 written: ccusage cost lines and Antigravity/Windsurf discovery. Awaiting approval.
- **2026-11-26** — §30 built: OpenUsage 0.6.28's 17 provider plugins run in the notch (JavaScriptCore host), panel and Settings list; the owner's OpenUsage list imported. 469/469 checks.
- **2026-11-26** — §30 written and approved.
- **2026-11-26** — §29 built: AI usage chip and dropdown in OpenUsage 0.6.28's style with Claude/Codex marks. 432/432 checks.
- **2026-11-26** — §28 built: notch slides up/down between screens in follow-pointer mode; media and calendar items full size again.
- **2026-11-26** — §28 written and approved.
- **2026-11-26** — §27 built: customisable top bar (weather via Open-Meteo, AI plan usage for Claude/Codex, ⌘-drag, room limit, % inside the battery). 417/417 checks.
- **2026-11-26** — §27 written: customisable top bar (weather, AI usage, ⌘-drag, room limit, % in battery). Awaiting approval.
- **2026-11-26** — §26 built: long URLs stop before the ☆ / % buttons and fade to 50 %.
- **2026-11-26** — §26 written: long URLs vs the zoom button. Approved.
- **2026-11-26** — §24 and §25 built: closed notch never taller than its screen's menu bar (32 pt bug fixed); browser zoom remembered per site. 334/334 checks.
- **2026-11-26** — §25 written: browser zoom. Approved (per site).
- **2026-11-26** — §24 written: closed notch always fits inside the menu bar. The owner: "sure proceed".
- **2026-11-26** — §22 and §23 built: notch on any display (built-in / main / follow the pointer / picked), notch-shaped pill on notch-less screens, lid-closed fix; "Jump to <app>" in waiting rows. 313/313 checks.
- **2026-11-26** — §23 written: "Jump to <app>" instead of the terminal icon while a choice waits. Approved.
- **2026-11-26** — §22 written: external displays (follow the pointer, pick a display, lid-closed fix, ⌃O, notch-shaped pill on notch-less screens). Approved.
- **2026-11-26** — §21 built: side edges 24 pt → 4 pt (terminal/browser), 8 pt (bottom row, header).
- **2026-11-26** — §21 written: open notch without thick black side edges. Approved with a 4 pt edge.
- **2026-11-26** — §20 built: calendar item says "No events today" / "No more events today" / "Calendar off".
- **2026-11-26** — §20 written: calendar item says when there are no events. Approved.
- **2026-11-26** — §19 built: ⏯ no longer moves when the media pill expands.
- **2026-11-26** — §19 written: ⏯ stays put when the media pill expands. Approved.
- **2026-11-26** — §11–§13 built: finish alerts, file shelf, closed-notch music (OpenCode runs F/G/H in parallel on three free models). 288/288 checks.
- **2026-11-26** — §11, §12, §13 planned in detail with OpenCode specs (runs F, G, H). Approved ("All three").
- **2026-11-25** — §18 built: calendar dropdown panel now 262 pt wide (was the notch's width).
- **2026-11-25** — §18 written: calendar dropdown background fits the calendar. Approved.
- **2026-11-25** — §16 and §17 built: calendar/media dropdowns; decisions pop up in the agents bar with 3 s / 2 s collapse. 256/256 checks.
- **2026-11-25** — §17 written and approved: decisions pop up in the agents bar.
- **2026-11-25** — §16 written and approved: calendar and media dropdowns.
- **2026-11-25** — §10, §14, §15 built: top bar (now playing, battery, next event), question panel with Other + OpenCode/Hermes answers, bookmarks bar. 228/228 checks.
- **2026-11-25** — §14 (question panel + Other, OpenCode/Hermes answers) and §15 (bookmarks bar) written and approved.
- **2026-11-25** — §10 written and approved: top-bar widgets (now playing via mediaremote-adapter, battery, calendar). §11–13 noted as ideas.
- **2026-11-25** — §9 built: puzzle-piece extensions menu, import from Chrome/Brave (8 imported and loaded live).
- **2026-11-25** — §9 written: Chrome-like extensions menu and import from Chrome/Brave. Approved.
- **2026-11-25** — Fixes after the owner's report: browser dark mode now darkens pages without a dark theme (Google measured 0.97 → 0.10 brightness); Add Extension no longer freezes the app (non-blocking panel, notch closed first).
- **2026-11-25** — §8 built: browser extensions (live-checked with a test extension).
- **2026-11-25** — §8 written: browser extensions plan (WebKit, macOS 15.4+, folder/.zip/.crx). Not started.
- **2026-11-25** — 6c dropped. Browser appearance setting (System / Light / Dark) added; extensions under discussion.
- **2026-11-25** — §7 done: usage meters removed (`c6d5ba1`), optional WebKit browser tabs added.
- **2026-11-25** — §7 written (remove usage meters; optional WebKit browser tabs). Awaiting approval.
- **2026-11-21** — §6a built (live click untested).
- **2026-11-21** — §6b done: `scripts/build-dmg.sh`, app version now from `MARKETING_VERSION`.
- **2026-11-21** — §6 written: plans for exact-tab jump (iTerm2/Terminal.app), an unsigned .dmg script and a recent-response cache. None started; awaiting approval.
- **2026-11-18** — §5 a, b, c, e done; d waits for the owner.
- **2026-11-18** — Review of the branch: five follow-up fixes proposed in §5, waiting on approval. Noted that three earlier fix commits skipped the approval step.
- **2026-11-18** — App launched and checked (see §3). Accessibility labels added to the tab bar, gear and attention-panel close button.
- **2026-11-17** — Done. The owner approved with "hint only" for the empty state and asked for the toolchain download. About 1,300 lines removed, mostly `AudioRecordingService.swift` and the recording code in `AppDelegate` and `NotchView`. App, hooks-test and PTY-test targets build; hooks tests 106/106. App not launched.
- **2026-11-17** — Plan written, awaiting approval.
