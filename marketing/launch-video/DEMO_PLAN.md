# AskAgent launch video — production plan

How to make the launch film and its cut-downs: real footage from **Screen Studio**, motion-graphic cards and
the beat-locked edit from **Lemo-Opuscar** (style: Dark Tech Keynote), an original score on a 120 BPM grid.
The creative side (structure, shots, beat sheet, cue map, sound) is in [`TREATMENT.md`](TREATMENT.md). This
file is the practical side: marketing, set-up, recording, commands, editing, exports and posting.

## 0. Deliverables

| File | Format | Length | Where it goes |
|---|---|---|---|
| `askagent-launch.mp4` | 1920×1080, 30 fps, −14 LUFS, burned-in toasts | 66 s | GitHub release, YouTube, Reddit (r/macapps, r/SideProject) |
| `askagent-launch-30s.mp4` | 1920×1080 **and** 1080×1080 | 30 s | X / Twitter, Reddit feeds, LinkedIn |
| `askagent-launch-vertical.mp4` | 1080×1920 | 30 s | Shorts, Reels, TikTok |
| `docs/media/askagent-demo.gif` | 960 px wide, 15 fps, < 8 MB | 10 s loop | top of the README |
| `poster.jpg` | 1920×1080 (+ 1200×675 crop) | — | video thumbnail, X card, GitHub social preview (1280×640) |
| `subtitles_en.srt` | SRT | — | YouTube / LinkedIn upload |

## 1. Marketing brief

- **Audience:** Mac developers who run Claude Code, Codex, OpenCode, OpenClaw or Hermes in terminals and lose
  time because an agent sits waiting for a "yes" in a window they are not looking at.
- **One-line promise:** *Your coding agents ask in the notch. You answer in one click.*
- **Hook (first 2 s of every cut-down):** the real panel dropping from the notch and the click on
  **Allow Once**. No logo first, no title card first.
- **Proof points, in this order:** answers permission requests and questions · 5 agents · a terminal and a
  browser in the notch · top bar with media, calendar, weather, battery and AI usage for 17 providers · free,
  open source (GPL-3.0) · macOS 14+, Apple silicon and Intel.
- **Say it before the comments do:** not notarised (first launch: Open Anyway); hooks are added only after
  you click **Add Hooks**, and **Remove Hooks** takes them out; no analytics.
- **Call to action:** "Star it on GitHub" + the DMG link. One CTA per post.
- **Brand rule:** other products appear only by name, as the agents AskAgent works with. No other company's
  logo is in the film. Music is our own (section 6). Album art in shot is our own poster.

## 2. Make the notch visible to Screen Studio

AskAgent's notch window sets `sharingType = .none`, so screen recorders and screen sharing can't see it (on
purpose, for privacy). Record from a **temporary recording build**. Never commit it.

```bash
cd ~/Documents/AskAgent                     # your clone of the repository
git switch -c demo-recording
sed -i '' 's/sharingType = .none/sharingType = .readOnly/' AA/NotchWindow.swift
xcodegen generate
xcodebuild -project AskAgent.xcodeproj -scheme AskAgent -configuration Release \
  -derivedDataPath build/demo build CODE_SIGNING_ALLOWED=NO
osascript -e 'tell application id "com.askagent.app" to quit'
open build/demo/Build/Products/Release/AskAgent.app
```

After the last take:

```bash
osascript -e 'tell application id "com.askagent.app" to quit'
git checkout AA/NotchWindow.swift && git switch - && git branch -D demo-recording
open /Applications/AskAgent.app
```

## 3. A clean demo Mac

Best: a separate macOS user, so no personal calendar event, email, account name or usage number appears.
**System Settings → Users & Groups → Add User…** ("Demo"), log in, install AskAgent, sign in to Claude Code
(and Codex / OpenCode if you show them).

In the demo user (or your own account, after a backup):

```bash
# 1. Back up AskAgent's settings (restore at the end with defaults import)
defaults export com.askagent.app ~/Desktop/askagent-before-demo.plist

# 2. Demo settings (quit AskAgent first; open it again afterwards)
osascript -e 'tell application id "com.askagent.app" to quit'
defaults write com.askagent.app notchOpenWidth -int 1000
defaults write com.askagent.app notchOpenHeight -int 560
defaults write com.askagent.app browserTabsEnabled -bool true
defaults write com.askagent.app closedNotchMusic -bool true
defaults write com.askagent.app finishAlerts -bool true
defaults write com.askagent.app weatherUseLocation -bool false
defaults write com.askagent.app weatherCity -string "San Francisco"
open -a AskAgent

# 3. Hide desktop icons (Screen Studio can also do this) and silence notifications
defaults write com.apple.finder CreateDesktop false && killall Finder
# Do Not Disturb: turn it on in Control Centre (Focus) before you record

# 4. A mid-tone wallpaper so the black notch has an edge (not pure black)
osascript -e 'tell application "System Events" to tell every desktop to set picture to "/System/Library/Desktop Pictures/Solid Colors/Space Gray.png"'
```

Top-bar items (which side, order, AI usage providers) are set in **Settings → Top Bar**: media + calendar on
the left; weather, AI usage, battery on the right. Turn on only the AI providers you are happy to show.

Restore everything after the shoot:

```bash
defaults import com.askagent.app ~/Desktop/askagent-before-demo.plist
defaults write com.apple.finder CreateDesktop true && killall Finder
```

### Demo content

```bash
# A small project with one bug for the agent to fix
mkdir -p ~/askagent-demo && cd ~/askagent-demo && git init -q
printf 'def add(a, b):\n    return a - b\n' > calc.py
cp /System/Library/Desktop\ Pictures/Solid\ Colors/Silver.png ~/askagent-demo/screenshot.png   # a file for the shelf shot

# Calendar: one demo event 25 minutes from now (local "AskAgent Demo" calendar)
osascript <<'EOF'
tell application "Calendar"
  if not (exists calendar "AskAgent Demo") then make new calendar with properties {name:"AskAgent Demo"}
  set d to (current date) + 25 * minutes
  make new event at end of events of calendar "AskAgent Demo" with properties {summary:"Ship AskAgent 0.1", start date:d, end date:d + 30 * minutes}
end tell
EOF
```

In each AskAgent terminal tab, before a take:

```bash
export PS1='%1~ ❯ '; clear          # no user or host name in shot
```

## 4. Making the agent moments happen

**Real agents (hero takes S01–S05).** In an AskAgent terminal tab, in `~/askagent-demo`:

```bash
claude "Fix the bug in calc.py, then run a one-line test with python3 -c."
```

Claude Code (default permission mode) asks to edit the file and to run the command → the compact panel drops
from the notch (S01 **Allow Once**, S02 **Bypass**). For the question (S03):

```bash
claude "Before you change anything, use the AskUserQuestion tool to ask me: pytest or unittest?"
```

For S04 (**Ignore**), have a second terminal (Terminal.app) with a Claude Code session in view: after Ignore,
Claude Code shows its own prompt there. For S05, start `codex` and `opencode` sessions in other tabs.

**Repeatable stand-ins (retakes, exact timing).** The bridge accepts the same JSON a hook sends. Each command
waits until you click in the notch, then prints the answer:

```bash
BR=~/.askagent/bin/askagent-bridge
# Permission request
printf '%s' '{"hook_event_name":"PermissionRequest","session_id":"demo-1","cwd":"'$HOME'/askagent-demo","tool_name":"Bash","tool_input":{"command":"python3 -c \"import calc; print(calc.add(2, 2))\""}}' \
  | $BR --source claude --event PermissionRequest

# Question
printf '%s' '{"hook_event_name":"PermissionRequest","session_id":"demo-2","cwd":"'$HOME'/askagent-demo","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Which test framework should I use?","header":"Tests","multiSelect":false,"options":[{"label":"pytest","description":"Short tests, good output"},{"label":"unittest","description":"Built into Python"}]}]}}' \
  | $BR --source claude --event PermissionRequest

# Finish alert (S08): start a session, wait ~4 min, then stop it
printf '%s' '{"hook_event_name":"SessionStart","session_id":"demo-3","cwd":"'$HOME'/askagent-demo"}' | $BR --source claude --event SessionStart
printf '%s' '{"hook_event_name":"Stop","session_id":"demo-3","cwd":"'$HOME'/askagent-demo"}' | $BR --source claude --event Stop

# Clean up stand-in sessions afterwards
for s in demo-1 demo-2 demo-3; do printf '%s' '{"hook_event_name":"SessionEnd","session_id":"'$s'"}' | $BR --source claude --event SessionEnd; done
```

## 5. Screen Studio

### Project settings (once)

- **Record:** *Display* → the built-in screen (the one with the notch); for S13 a second recording of the
  external display. Frame rate **60 fps**. Microphone off, system audio off (music is added later), camera off.
- **Cursor:** size 1.4×, *smooth movement* on (medium), *hide when idle* on, *click effect* on, click sound off.
  Pointer movements slow and straight; pause 0.5 s on a button before you click.
- **Zoom:** turn **auto-zoom off** (the notch opens on hover, not on clicks). Add manual zoom segments:
  2.0× on top-centre for notch shots, 2.5× for the closed-notch shots (S08, S12), 1.0× for S14/S15.
  Zoom easing: smooth; start each zoom 0.5 s before the action.
- **Look for Lemo-Opuscar compositing (master film):** background *none* / padding 0, no shadow, no rounded
  corners — the keynote stage adds its own frame.
- **Look for a direct Screen Studio export (README GIF, quick posts):** background a dark gradient, padding 6 %,
  corner radius 12, shadow on.

### Takes

One Screen Studio recording per shot, named by shot number. Record 3 takes each; keep the cleanest.
Each take: 2 s still before the action, 2 s still after (handles for the edit).

| Shot | Do | Zoom | Notes |
|---|---|---|---|
| S01 | Trigger a permission request; let the panel drop; click **Allow Once** | 2.0× top-centre | the hero shot; also used for the README GIF |
| S02 | Second request; click **Bypass** | 2.0× | |
| S03 | Question; click **pytest**; **Other…**, type `keep it simple`, **Send** | 1.8× | type at a steady pace |
| S04 | Request; click **Ignore**; then show Terminal.app with Claude Code's own prompt | 2.0× → 1.0× | record the Terminal.app part as S04b |
| S05 | Three agents running; open the notch; hold on the three rows | 1.6× | |
| S06 | Hover to open; type `git status` with no click | 2.0× | keyboard follows pointer |
| S07 | Click the globe; open the project page; bookmarks bar visible | 1.6× | |
| S08 | Wait for "Claude done · 4m 12s" on the closed notch | 2.5× | use the stand-in timer |
| S09 | Hold ⌘ and drag the weather item to the other side, then back | 2.0× | do the swap on a count of 4 |
| S10 | Click the AI usage item; hold on the dropdown | 2.0× | only providers you want public |
| S11 | Drag `screenshot.png` from Finder onto the notch; drag it into a terminal tab | 1.4× | |
| S12 | Play `askagent-theme.m4a` (the film's score, our own poster as art) in Music; hold on the closed notch | 2.5× | record after the score exists (section 6) |
| S13 | Settings → Display → *Follow the pointer*; move the pointer to the other display and back | 1.0× | record both displays (S13a built-in, S13b external) |
| S14 | Hover; let the notch open slowly to full width; do nothing for 6 s | 1.0× | |
| S15 | Move the pointer away; the notch closes into the pill | 1.0× → 2.0× | |

Export each take: **MP4, 3840×2160 (or "Original"), 60 fps, quality High**, file name `S01.mp4` … into
`marketing/launch-video/footage/`.

For the README GIF, export S01 straight from Screen Studio as **GIF, 960 px, 15 fps** (or use the ffmpeg
command in section 8 on the finished film).

## 6. Music on the beat

Make the score first; the picture locks to it (Lemo-Opuscar DIRECTOR.md §7).

- **Recommended: an original score** written as events and rendered with Lemo-Opuscar's sampler (VCSL
  marimba, vibraphone, celesta, glockenspiel — CC0) plus synthesised sine pulse and plucked bass, at exactly
  **120 BPM**, following the cue map in `TREATMENT.md` §6. No licence questions on any platform, and every
  bar line is known to the frame (bar *n* starts at (n−1)×2 s; frame = seconds × 30).
- **If you use a licensed track instead** (your own, or a royalty-free library that allows social use):
  measure tempo and the first downbeat, then set the grid from them:

  ```bash
  python3 -m pip install --user librosa
  python3 - track.wav <<'EOF'
  import sys, librosa
  y, sr = librosa.load(sys.argv[1])
  tempo, beats = librosa.beat.beat_track(y=y, sr=sr, units="time")
  print("BPM", float(tempo), "first beats", [round(b, 3) for b in beats[:8]])
  EOF
  ```

  Then use `beat = 60 / BPM` and `t0 = first downbeat` in `timeline.js` (below) instead of 0.5 s and 0.

A cut, click or caption is "on the beat" when `(t − t0) / beat` is a whole number. Section 7 checks this.

## 7. Edit and compose in Lemo-Opuscar

The film is one web page that draws any frame from its time `t` (the library's page contract:
`window.render(t)`, `window.DUR`, `window.EV`, `window.TEXTS`). Keynote shots are drawn in code; footage shots
are drawn from image sequences, so every cut is frame-exact and every sound sits on its frame.

### Set-up

```bash
LIB=~/lemo-opuscar
SKILL=$(ls -d ~/.claude/plugins/cache/lemolab/lemo-opuscar/*/skills/lemo-opuscar | head -1)
sh "$SKILL/scripts/setup.sh"              # library (already cloned)
sh "$SKILL/scripts/setup.sh" deps         # core tools: npm packages, headless browser, Python venv (a few minutes)
sh "$SKILL/scripts/setup.sh" deps music   # sampled instruments for the score
sh "$SKILL/scripts/setup.sh" demo dark-keynote   # read its techniques only (after TREATMENT.md, as now)
PROJ="$PWD/marketing/launch-video"
```

Project folder layout (`$PROJ`):

```text
TREATMENT.md   DEMO_PLAN.md   CREDITS   build.sh
index.html               # the page: stage, grid, cards, footage windows, toasts
src/timeline.js          # ONE source of truth: BPM, bars, shots, cuts, toasts, events (from TREATMENT.md)
src/keynote.js           # K1–K5 drawing (stage, light reveal, glyph-noise number, put-away, CRT-off)
src/footage.js           # draws footage/<shot>/%05d.jpg for the frame at t, inside a 1 px-border window
footage/S01.mp4 …        # Screen Studio exports
footage/S01/00001.jpg …  # extracted frames (below)
audio/score.py           # cue map → sampler events → score.wav
audio/mix.py             # score + foley from events.json (core/audio/sfx.py) → mix.wav
out/                     # renders
```

### Footage → frames (30 fps, trimmed to the shot's slot plus handles)

```bash
cd "$PROJ/footage"
for f in S*.mp4; do s="${f%.mp4}"; mkdir -p "$s"
  ffmpeg -loglevel error -y -i "$f" -vf "fps=30,scale=1920:-2:flags=lanczos" -q:v 3 "$s/%05d.jpg"
done
```

Each shot in `timeline.js` names its source and in-point, for example
`{ id: "S01", t0: 12.0, t1: 16.0, src: "S01", in: 1.20 }` (start the footage 1.20 s into the take). The page
draws frame `round((t − t0 + in) × 30) + 1`.

### Beat check (run after every timeline change)

```bash
node -e '
const tl = require(process.argv[1]); const beat = 60 / tl.bpm, t0 = tl.t0 || 0;
const bad = tl.cues.filter(c => Math.abs(((c.t - t0) / beat) - Math.round((c.t - t0) / beat)) > 1e-6);
console.log(bad.length ? bad : "every cue is on the beat"); process.exit(bad.length ? 1 : 0);
' "$PROJ/src/timeline.js"
```

(`timeline.js` ends with `if (typeof module !== "undefined") module.exports = TL; else window.TL = TL;`
where `TL = { bpm, t0, cues: [{t, what}], shots, toasts }`, so the page and this check read the same object.)

### Review, render, mix, master

```bash
cd "$LIB"
node core/render/still.mjs "$PROJ" 2 7 12 14 27 33 47 52 61 --out "$PROJ/stills"     # key frames
.venv/bin/python core/render/sheet.py "$PROJ/stills/sheet.jpg" "$PROJ"/stills/t_*.jpg --cols 3
node core/render/readcheck.mjs "$PROJ"                    # every caption on screen long enough
node core/render/events.mjs "$PROJ"                       # events.json for the foley
.venv/bin/python "$PROJ/audio/score.py"                   # → $PROJ/out/score.wav
.venv/bin/python "$PROJ/audio/mix.py"                     # → $PROJ/out/mix.wav (music ducks under key foley)
node core/render/video.mjs "$PROJ" --fps 30 --workers 4 --out "$PROJ/out/video.mp4"
sh core/render/mux.sh "$PROJ/out/video.mp4" "$PROJ/out/mix.wav" "$PROJ/askagent-launch.mp4" 30 0
.venv/bin/python core/render/srt.py "$PROJ/cues.json" "$PROJ/subtitles_en.srt"
```

`mux.sh` normalises to −14 LUFS with a true-peak limit (grain 0: this style has none). `build.sh` in the
project folder runs all of the above in order (one command, per the library's rules).

### Checks before export (Lemo-Opuscar DIRECTOR.md §11)

- Contact sheet + one full-speed viewing with sound; one fix round.
- Every cue on the beat (check above); no black or empty frames; toasts never over the notch or the button
  being clicked.
- Reading time passes (`readcheck.mjs`); loudness about −14 LUFS.
- Every row of the sound table in `TREATMENT.md` §7 is audible in the mix.
- `CREDITS` lists the fonts (Inter, Inter Tight, JetBrains Mono — OFL), the sample libraries the score used
  (`sampler.py` writes the lines), and "footage: AskAgent, recorded with Screen Studio".
- No personal data in any frame (user name, host name, email, real calendar entries, private usage numbers).

## 8. Cut-downs and exports

**30 s social cut** — a second timeline (`src/timeline-30.js`; the page picks it when `location.search` has
`cut=30`), 15 bars at 120 BPM:
S01 hook (0–4 s, no cold open) · S03 + S04 (4–8 s) · K3 "5" (8–12 s) · montage S06–S13 at one bar each but only
6 of them (12–24 s) · K5 end card (24–30 s).

```bash
cd "$LIB" && node core/render/video.mjs "$PROJ" --q 'cut=30' --fps 30 --out "$PROJ/out/video-30.mp4"
sh core/render/mux.sh "$PROJ/out/video-30.mp4" "$PROJ/out/mix-30.wav" "$PROJ/askagent-launch-30s.mp4" 30 0
```

(`mix-30.wav`: run `audio/mix.py --cut 30`, which renders the 30 s arrangement of the same score.)

**Square (1:1) from the 30 s cut** — the notch stays centred, black bars become the keynote stage colour:

```bash
ffmpeg -i "$PROJ/askagent-launch-30s.mp4" -vf "scale=1080:-2,pad=1080:1080:0:(oh-ih)/2:color=0x0B0C10" \
  -c:v libx264 -crf 18 -pix_fmt yuv420p -c:a copy "$PROJ/askagent-launch-30s-square.mp4"
```

**Vertical (9:16)** — render a vertical layout of the same timeline (page width 1080, height 1920: footage window
on the top third at full width, toasts and label chips below it, cards full frame):

```bash
node core/render/video.mjs "$PROJ" --q 'cut=30&format=vertical' --size 1080x1920 --fps 30 --out "$PROJ/out/video-vertical.mp4"
sh core/render/mux.sh "$PROJ/out/video-vertical.mp4" "$PROJ/out/mix-30.wav" "$PROJ/askagent-launch-vertical.mp4" 30 0
```

**README GIF** (10 s from the master: S01 + S08):

```bash
ffmpeg -ss 12 -t 10 -i "$PROJ/askagent-launch.mp4" \
  -vf "fps=15,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  -loop 0 docs/media/askagent-demo.gif
ls -lh docs/media/askagent-demo.gif     # keep it under 8 MB; lower fps or width if not
```

Then replace the comment at the top of `README.md` with `![AskAgent demo](docs/media/askagent-demo.gif)`.

**Poster / thumbnail** — a still of S01 at the click (lime ring), the keynote stage around it, one line:
"Answer your agents from the notch."

```bash
ffmpeg -ss 14.0 -i "$PROJ/askagent-launch.mp4" -frames:v 1 -q:v 2 "$PROJ/poster.jpg"
ffmpeg -i "$PROJ/poster.jpg" -vf "scale=1280:640:force_original_aspect_ratio=increase,crop=1280:640" docs/media/social-preview.jpg
```

## 9. Posting

**GitHub**

- Release `v0.1.0`: attach `AskAgent-0.1.0.dmg`; notes = what it does (3 bullets), install (Open Anyway),
  hooks consent, "not notarised", checksum (`shasum -a 256 AskAgent-0.1.0.dmg`), link to the video.
- Repository → Settings → *Social preview*: `docs/media/social-preview.jpg`.
- About: "Your coding agents ask in the notch. Terminal, browser and agent requests in the Mac notch."
  Topics: `macos`, `notch`, `swiftui`, `claude-code`, `codex`, `opencode`, `ai-agents`, `developer-tools`.

**X / Twitter** (native upload of the 30 s cut, captions burned in)

1. "My coding agents kept waiting for a 'yes' in windows I wasn't looking at. So I put them in the notch. 🧵"
   + video.
2. "When Claude Code, Codex or OpenCode needs permission, a small panel drops from the notch. Allow, Bypass,
   or Ignore (it asks in its own window instead)." + S01 GIF.
3. "It answers questions too, and the notch has a terminal, a browser, and a top bar: media, calendar,
   weather, battery, AI plan usage." + S09/S10 clip.
4. "Free and open source (GPL-3.0). macOS 14+, Apple silicon and Intel. Not notarised yet — first launch is
   Open Anyway." + link.
5. "Star it if it saves you a context switch: github.com/koc-Z3/AskAgent"

**Reddit** (read each subreddit's self-promotion rules first; post as the developer; native video upload)

- r/macapps — title: "I made AskAgent: answer your coding agents' permission requests from the MacBook notch
  (free, open source)". Body: what it does, how hooks work and how to remove them, privacy (no analytics;
  what calls the network), "not notarised" + Open Anyway, link. Answer comments for the first 2 hours.
- r/ClaudeAI, r/ChatGPTCoding, r/LocalLLaMA (OpenCode with local models) — lead with the agent workflow,
  not the notch.
- r/SideProject, r/opensource — lead with "free, GPL-3.0, here's the code".

**Hacker News (optional)** — "Show HN: AskAgent – answer coding-agent permission prompts from the Mac
notch"; first comment: why, how the bridge works, what's not done yet.

## 10. Feature coverage

| Feature | Shot |
|---|---|
| Permission requests: Allow Once, Deny, Bypass, Ignore, Jump to | S01, S02, S04 (Deny and Jump to: in the 66 s cut, add to S05 if time allows) |
| Questions with options and Other… | S03 |
| Several agents (Claude Code, Codex, OpenCode, OpenClaw, Hermes) | S05, K3 |
| Compact pop-up (not the whole notch) | S01 |
| Finish alerts | S08 |
| Terminal tabs, keyboard follows pointer | S06 |
| Browser tabs, bookmarks | S07 |
| Top bar: media, weather, calendar, battery, ⌘-drag | S09 |
| AI usage (17 providers) | S10 |
| File shelf | S11 |
| Music in the closed notch | S12 |
| Multiple displays, follow the pointer | S13 |
| Settings, customisation | S14 (open notch, gear visible) — optional 2 s insert of Settings → Top Bar |
| Free, open source, macOS 14+, Apple silicon + Intel | K4a, K4b |

## 11. Time plan

| Step | Time |
|---|---|
| Demo user, settings, demo content (sections 2–3) | 45 min |
| Score (section 6) | 2–3 h |
| Recording, 15 shots × 3 takes (section 5) | 2 h |
| Lemo-Opuscar page, keynote shots, edit (section 7) | 1 day |
| Mix, review, fix round | 3 h |
| Cut-downs, GIF, poster, posts (sections 8–9) | 2 h |
