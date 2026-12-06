# Recording log — problems met and how to avoid them

Read this before each recording session. Add each new problem with its fix.

| # | Problem | Cause | Fix / rule |
|---|---|---|---|
| 1 | Mac locked while waiting; nothing could be typed | Display sleep → lock screen | Run `caffeinate -d -i -t 2700 &` before a take |
| 2 | Calendar item said "Calendar off" after access was granted | Singularity read the access state only at launch, asked only when the item was switched on in Settings | Fixed in `47cc44c`: asks at launch, re-checks when the calendar opens |
| 3 | Grant in System Settings went to the wrong copy | The recording build is unsigned: macOS treats it as another app; System Settings relaunched the Debug build | `tccutil reset Calendar io.github.koc-z3.singularity`, then launch the recording copy so it asks |
| 4 | Claude Code in the notch had this session's env (email, "child session", auto mode) | `open` passes the caller's environment | Launch with `env -i HOME=… USER=… PATH=/usr/bin:/bin open --env ZDOTDIR=… Singularity.app` |
| 5 | `claude`/`opencode` not found in the notch terminal | Clean env has no user PATH | `export PATH=…` in the demo `.zshrc` |
| 6 | Claude might skip the permission request | User default mode was auto | `"permissions": {"defaultMode": "default"}` in `~/singularity-demo/.claude/settings.json` |
| 7 | Synthetic Return not received | Helper exited right after posting the key | Sleep 60 ms after posting |
| 8 | URL appended to the old address | Field kept `https://www.google.com/` | `cmd a` before typing; submit with AXConfirm |
| 9 | Click to focus the terminal paused the YouTube video | Browser tab was the active tab | Click the tab by label first, then click inside |
| 10 | Notch closed after "New terminal"; Calendar took focus | Calendar.app window had been activated | Minimise Calendar's window via AX; re-hover and check `demo front` before typing |
| 11 | No small pop-up when the notch shrank | Pop-up shows only for requests not yet seen; it stays 4 s if untouched | Let the request arrive while the notch is closed; click within 4 s |
| 12 | Claude's real permission request needs a human click | Claude must not approve Claude permission prompts | Film the pop-up with a stand-in request (`singularity-bridge`); real runs use tools that need no permission |
| 13 | Claude listed calendar names (incl. an email) in the terminal | Prompt said "use osascript" | Do not show calendar-listing output on camera |
| 14 | Personal Calendar window on screen | `osascript` launched Calendar.app | Minimise its window via AX (hide() did not work) |
| 15 | YouTube auto-played the next video; sidebar shows a "Sponsored" tile | YouTube | Crop/zoom to the notch in the edit; keep clips short |
| 16 | Take deleted after the Claude window appeared in shot | Owner unhid Claude mid-take | Record short separate clips; edit later |
| 17 | `find` in `~/Library/Containers` raised privacy prompts | TCC | Never search there |
| 18 | Screen Studio "update available" banner | — | Click "Not now" (do not update) |
| 19 | New notch terminals start in `~` | By design | First command in a take: `cd singularity-demo` |
| 20 | Clip 1 recorded Claude's full-screen Space | Claude's window was full screen | Set `AXFullScreen=false`, then minimise it; restore full screen after |
| 21 | `NSRunningApplication.hide()` left windows on screen | — | Minimise each window via AX (`kAXMinimizedAttribute`); run `stage.sh` before every clip |
| 22 | Calendar hover card never appeared | SwiftUI `onHover` ignores synthetic mouse moves | See #37 |
| 23 | ⌘-drag of a top-bar item did nothing | Drag started before ⌘ mode drew its outlines | Hold ⌘ (flag file), wait for the dashed outlines, then drag; drop inside the area (x≈1330, not 1372) |
| 24 | Starting/stopping Screen Studio by mouse puts the menu in shot | — | ⌘⌥3 (keycode 20) opens the display recorder, Start at (864,598); ⌘⌥↩ finishes |
| 25 | No separate "error" animation to film | The app has none: red mascot = "Needs your OK" | Use the permission clip's red flash as the alert shot |

## Editing

| # | Problem | Cause | Fix / rule |
|---|---|---|---|
| 26 | Lemo-Opuscar's headless browser would not install | Playwright's Chrome download timed out | Compose with Python (Pillow) + ffmpeg in `promo/build.py`; the sampler still works |
| 27 | ffmpeg here has no `drawtext` | Built without freetype | Draw captions and cards with Pillow |
| 28 | No pointer in the raw video | Screen Studio records the pointer separately | Draw it from `mousemoves-0.json`, `cursors/*.png`, `cursors.json` hotspots; ripples from `mouseclicks-0.json` |
| 29 | Event times | — | `processTimeMs − sessions[0].processTimeStartMs` (metadata.json) = time in the mp4 |
| 30 | Third-party pages in the notch browser (logos, music video) | Brand and copyright rules | Blur the page body; keep Singularity's own UI sharp; never use the song's audio |

## Re-shoot for Singularity (5 Dec 2026)

| # | Problem | Cause | Fix / rule |
|---|---|---|---|
| 31 | The session driving the shoot showed up as an agent in the notch (its commands could appear on camera) | Its Claude Code hooks report to the app like any other session | During takes: Singularity hooks only in `~/singularity-demo/.claude/settings.json`; none in `~/.claude/settings.json` |
| 32 | Removed user-level hooks came back | The app installs hooks at every launch when consent is "granted" | Set `agentHooksConsent` to `declined` for the shoot, `granted` after |
| 33 | Demo `claude` printed "hook failed … /Users/<name>/…" | Dead hooks of another app in the user's `~/.claude/settings.json` | Demo shell: `alias claude='claude --setting-sources project,local'` (not visible on screen) |
| 34 | A background terminal showed a full path with the user name | Earlier output left in the selected tab | Select an empty tab before every take; check frames for paths |
| 35 | ⌘-drag of the battery to the left side refused ("No room") | The longer "Singularity" title leaves no room on the left | Rearrange within the right side (battery before the calendar) |
| 36 | Helper found no "Calendar," element | Looked before the notch had opened | Wait in a loop until the element exists |
| 37 | Hover card needs a real hover (#22) | Synthetic moves don't fire SwiftUI `onHover` | Recording copy only: `/tmp/singularity-demo-hover` holds the day to hover while the pointer rests on it |
| 38 | `defaults write … topBarLayout '{…}'` failed | The value is a JSON string | Use `-string '{…}'` |
| 39 | A calendar with a person's name would show in the hover card | — | Recording copy reads only a temporary "Singularity Demo" calendar; delete it after |
| 40 | Menu bar shows the owner's status items and the front app's menus | macOS | Blur the menu bar outside the notch in every shot (owner's request) |
| 41 | Media item showed another app's page title | Another browser's media session | Keep those seconds out of the cut, or blur the media item there |
| 42 | Menu bar icons and the YouTube page showed for ~0.3 s while the notch closed | The notch shrinks faster than an interpolated blur edge followed | Blur outside the *closed* notch from the moment it starts to change; widen only once fully open (measured every 0.1 s). Strip every transition at 10 fps before delivery |
| 43 | A dark block hid the closed notch's own mascot | The media-item blur (#41) was on for the whole take, also after the notch closed | Limit each blur to the seconds the notch is open |
| 44 | Camera overshoot read outside the decoded crop ("box offset can't be negative") | The ease overshoots its target | Decode with a 20 pt margin and clamp the camera to the crop |

## Storyboard re-shoot (5 Dec 2026, promo v4)

| # | Problem | Cause | Fix / rule |
|---|---|---|---|
| 45 | Menu bar status items must not be seen at all (owner) | Many menu-bar apps | Live black bar: a click-through window at level `.mainMenu + 2` (above status items, below the notch at `+ 3`); the edit paints it black again |
| 46 | A ⌘-drag opened a status app's panel under the black bar | The notch had not opened, and the bar lets clicks through | Before any drag, wait for the app log's "keyboard: taken" line (notch open); otherwise stop the take |
| 47 | Finding "Billie Jean" in the accessibility tree took ~60 s | An open web page makes the tree huge | While a page is open, click by coordinates (calendar 1157,16; battery 1346,16) |
| 48 | YouTube autoplay moved on to another song between takes | Billie Jean ended | Re-open the URL off camera before the next take; keep the takes back to back |
| 49 | The recording copy asked for Calendar access again; the everyday build asked again after | Each unsigned build is a new app to macOS | The owner answers both prompts |
| 50 | Desktop icons with personal file names | Finder draws the desktop | `defaults write com.apple.finder CreateDesktop -bool false; killall Finder`; delete the key after |
| 51 | OpenCode's activity line in the panel showed `/Users/<name>/…` | `ls -la` with the full path | Blur that line in the edit; check every panel frame |
| 52 | The song stopped for 0.9 s in take a | YouTube refreshed the page once (`themeRefresh`) | Take the song's audio from after the refresh |
| 53 | A sliver of the page showed beside the calendar dropdown | Rectangular sharp area vs rounded UI | Keep UI sharp with rounded masks at measured edges |
| 54 | The URL was typed into a terminal | "Michael" matched the media item, not the tab; the address field was not found | Click tabs by coordinates; check the focused element before typing |
| 55 | A faint blurred band stayed on the wallpaper for 1.4 s after Allow Once | The path blur ran on a fixed time range past the panel's retract | End each blur range on the frame the UI is gone (measured at 30 fps); check the frames after a retract too |

## Promo v5 preparation (5 Dec 2026, PLAN.md §47)

| # | Problem | Cause | Fix / rule |
|---|---|---|---|
| 56 | YouTube showed ads with AdBlock and uBlock Origin installed | AdBlock's background threw at start-up on Chrome pieces WebKit lacks (`webRequest.ResourceType`, `idle`, `ws://` filter patterns); WebKit only says "background content failed to load". uBlock Origin 1.64 is MV2 (`webRequestBlocking`), which WebKit can't run | `ExtensionCompat` adds the missing pieces before each background starts; uBlock Origin Lite (Safari build, GitHub release) blocks the ads. To see a background's real error: wrap it in try/catch and report the stack |
| 57 | An extension's toolbar button showed no dropdown | WebKit's `NSPopover` from the notch's non-activating panel closed itself | Draw the popup's web view as a dropdown inside the notch |
| 58 | `log show` printed "too many arguments" | zsh's own `log` builtin | Call `/usr/bin/log` |
| 59 | Two macOS prompts stayed in the middle of the screen (Calendar for the rebuilt recording copy; "Python … local networks" from a debug listener) | Each unsigned rebuild is a new app to macOS; Python's `http.server` triggers Local Network privacy | Only the owner answers them, so no take until they're gone. Never run a local server on a shoot day; rebuild the recording copy before the owner is away |
| 60 | Text typed into the open panel's "Go to folder" sheet was lost | Typed before the sheet appeared | Wait for the sheet, then type |
| 61 | The camera zoomed in at the start of each shot and jumped back at the next cut (owner) | Each shot had its own camera move, starting from the full frame | One critically damped spring over the whole cut (`camera_track` in `promo/build.py`); cuts change the picture, never the camera. Zoom only on clicks and typing (1.8×), and pan at zoom across rests shorter than 1.5 s |
| 62 | A macOS prompt can wait for hours while the owner is away | Prompts need the owner | `demo/prompts` counts the prompt windows (`UserNotificationCenter`); wait for 0 before any take. `osascript` to Calendar also starts Calendar.app: check the stage after it |
| 63 | Claude Code got the prompt before it was ready: "Answer in onesentence." on screen | Claude Code took ~10 s to start; the prompt was typed after 7 s | Wait 13 s after `claude` before typing; zoom on every typed line to check it |
| 64 | A take hung for 6 minutes behind "'Voyager' wants access to www.youtube.com" | An owner's extension asked for site access after the recording copy relaunched; the app asks with a modal alert, which blocks the notch, and the answer lasts only until the next launch | After any relaunch, open the YouTube tab and wait for extension alerts before a take; answer them (owner: allow). Stop a take that runs past its expected length |
| 65 | Old agents ("done") stayed in the strip after their terminals closed | Finished sessions linger 5 min (`AgentSession.prune`, `doneLinger`) | End stand-ins with a `SessionEnd` event through the bridge, then wait 5 min before the next agents take, or relaunch |
| 66 | Billie Jean ended and autoplay moved on during retakes | Song is 4:54 | Re-open the URL off camera just before each take that shows the media slot |
| 67 | YouTube showed the song's lyrics as closed captions over the video | The page remembered captions on; lyrics must not be in the film | Click the video's title area, then press `c` once to turn captions off; check a frame of the video before each take |
| 68 | Take d showed OpenCode's error trace with the home path ("/Users/…") | The OpenCode terminal tab from take c/e was still in front when the notch opened for the top-bar take | Before take d, put the Billie Jean tab in front; check the whole open notch for paths in every take |
| 69 | Take c had no "OpenCode done" alert | OpenCode finished after the take stopped | A separate take e that waits for the test file and then for the `opencode run` process to exit (a brightness probe gave a false start) |
| 70 | After each take d the battery stayed where it was dragged | The top-bar layout is saved at once; `defaults write` is not read while the app runs | ⌘-drag it back between takes (`demo drag 1104 16 1350 16 900` with ⌘ held); `restore` writes the default layout while the app is closed |
| 71 | Each relaunch of a rebuilt copy asked again for Calendar access | The recording copy (Release) and the everyday build (Debug) are unsigned copies with the same bundle id; macOS asks again for each | Owner allows Claude to answer (5 Dec 2026): read the prompt with AX, press "Allow Full Access" when it is the only prompt, tell the owner |
| 72 | Take d once showed the video's end screen | Billie Jean (4:54) ended between takes | Re-open the URL off camera just before take d too (#66) |
| 73 | The first v5 cut showed "/Users/<name>/singularity-demo" in Claude Code's activity line (0:33) | The card shows the tool's input as given: `find /Users/…`, `Read · /Users/…/calc.py`; frame checks only covered OpenCode's line | Blur the path part of the line (`EXTRA` in `promo/build.py`); OCR every take used at 10 fps and the finished film at 4 fps for "/Users", the name, the e-mail and ads before sending |
| 74 | The end card's link was lime green, a colour nothing else in the film uses (owner) | Kept from the v3 card | One accent colour across the film: Claude orange (icon, caption dots, step chip, link); text white or grey. Check every new colour against it |
| 75 | End-card backgrounds were too bright or hard to read (owner) | Bright gradients and a busy wallpaper fight white text | Show stills of options before rendering; text needs a dark, quiet area behind it |
| 76 | Billie Jean could not play on to the end card: take a's own audio holds only 16 s of the song | Take a was cut short; later takes have no music | Cross-correlate the other Screen Studio recordings with take a's song (4 kHz FFT, local energy floored so silence can't win): the 12:40:48 recording is the same audio (0.99) with 65 s of the song. The v6 groove under the song was dropped (its key clashed); the song fades at an equal number of dB per second and is gone before the handles show |
| 77 | Two Clawds at 0:30, side by side and out of line (owner) | Our hopping sprite used square cells and another orange, and the banner's own Clawd stayed in place after ours hopped out | Redraw the sprite cell for cell on the banner's grid (cells 5 × 4.75 pt, its clay colour) and paint the banner's Clawd out (`BLACK` in `promo/build.py`) while ours is out of it; check with a 10 fps strip |
| 78 | YouTube showed "AU" beside its logo in takes a, b and d: the country the page was loaded from | Frame checks looked for the home path, name, e-mail and ads, not for location hints | Paint it with the header colour beside it (`FILL` in `promo/build.py`, source points, so the camera can't move it out of the box); paint windows must cover every frame the page shows, up to the notch closing; add location words (country codes, cities, time zones) to the OCR check |
