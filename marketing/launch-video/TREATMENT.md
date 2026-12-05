# Singularity launch film — treatment

Style: **Dark Tech Keynote** (Lemo-Opuscar `styles/dark-keynote`) for every code-made shot, intercut with
**real footage recorded in Screen Studio**. The code-made shots keep all of the style's invariants
(near-black stage, hairline 48 px grid, one accent, Inter / Inter Tight / JetBrains Mono, toast captions,
snap-grid motion on the beat). The footage shots are the product itself; the keynote stage frames them.

- **Accent:** lime `#B7F34A` = "answered / Singularity". **Problem colour:** red `#FF4D4D` = "an agent is
  waiting". Red exists only before the turn (bar 7) and never returns.
- **Tempo:** 120 BPM, 4/4. One beat = 0.5 s = 15 frames at 30 fps. One bar = 2 s. Every cut, key action and
  caption lands on a beat; big moments land on a downbeat.
- **Length:** master 66 s (32 bars + one bar of ring-out). Cut-downs: 30 s (social), 10 s loop (README GIF).
- **Frame rate:** 30 fps (the style says 24; real UI footage with a moving pointer judders at 24, and every
  social platform plays 30 cleanly). Noted as the one deviation.
- **No voice-over.** Feeds autoplay muted, so the story must read from picture + toasts. Music carries it.

## 1. Three candidate structures

1. **"Waiting in the dark" (before → after).** Agents pile up unseen requests in background windows; one
   pop-up under the notch answers them; the rest of the film is everything else the notch can do. Strong
   problem/turn, easy to cut down.
2. **"One request, end to end" (a single journey).** Follow one permission request from the agent's hook,
   through the bridge, into the notch, and back. Clear mechanism, but slow for a feed and hides the other
   features.
3. **"The notch fills up" (a list that turns).** Start with an empty black pill; each bar adds one feature
   until the notch is full, then everything is put away into the pill again. Pure montage; no problem, so
   weak motivation.

**Chosen: 1, with the ending of 3.** The pain (agents waiting where you can't see them) is the reason to
install; the turn is the product's signature moment; the montage shows breadth; the "put-away" ending
returns everything to the tiny black pill — the product's promise that it stays out of the way.

## 2. Logline and arc

**Logline:** Your coding agents keep stopping to ask you things in windows you can't see — Singularity puts every
question in the notch, answers it in one click, and then disappears again.

- **Setup (0:00–0:12):** a closed notch, calm; then terminal windows pile up, each with a red "waiting"
  badge and a growing timer. Freeze.
- **Turn (0:12–0:30):** a small panel drops from the real notch; one click on **Allow Once**; red is gone.
  Questions, Bypass, Ignore, several agents at once. The giant "5" (agents supported).
- **Ending (0:30–1:06):** a beat-locked montage of everything else (terminal, browser, top bar, AI usage, file
  shelf, music, displays), a breath, two fact cards, the real notch closing into its pill, end card.

## 3. Benchmark (grammar only — nothing copied)

- **Learn from:** keynote product reveals (one line per screen, the lone giant number, light sweeps);
  software launch films (1 px lines, one accent, snap-grid motion); process music (one pattern that
  builds by addition and accelerates by dividing the beat).
- **Don't learn:** any company's shots, music, type or logos; fake OS chrome; "hacker" green-on-black clichés;
  stock "typing hands" shots; a feature list read out as bullets.

## 4. Shot list

`K` = code-made keynote shot (Lemo-Opuscar page). `S` = Screen Studio footage, composited on the keynote stage
as a rounded window (1 px border at ~8 % white, soft shadow) unless marked **full**.

| # | Time | Shot | Framing / angle | Camera | Why |
|---|---|---|---|---|---|
| K1 | 0:00–0:04 | A closed notch pill alone on the stage; a cursor blinks below it | Extreme close-up, front | Locked, then 2 % push | One small thing alive on a screen: where every answer will happen |
| K2 | 0:04–0:10 | Code-drawn terminal cards spawn faster and faster; each has a red WAITING badge and a timer | Wide, grid visible | Continuous pull-back (log space) | Accumulation: the problem is volume and invisibility |
| K2f | 0:10–0:12 | Everything freezes mid-spawn | Wide → medium | Push-in through the frozen frame toward top-centre | Time stopped: the instant before the turn |
| S01 | 0:12–0:16 | **Real:** compact decision panel drops from the notch; pointer clicks **Allow Once** | Close (Screen Studio zoom 2.0× on top-centre), **full** | Locked; Screen Studio zoom eases out to 1.6× on the click | The signature moment; real pixels prove it exists |
| S02 | 0:16–0:18 | **Real:** a second request; click **Bypass** | Close | Locked | Shows the "allow the rest of this session" choice |
| S03 | 0:18–0:22 | **Real:** question panel; click an option; then **Other…** and type 3 words, **Send** | Medium-close | Locked | Agents ask questions, not only permissions |
| S04 | 0:22–0:24 | **Real:** click **Ignore**; the notch closes; cut to the agent's own terminal showing its normal prompt | Close → medium | Match cut on the panel's last frame | Singularity never traps a request |
| S05 | 0:24–0:26 | **Real:** three agent rows at once (Claude Code, Codex, OpenCode) with phase badges | Medium | Slow 3 % push | Several agents, one place |
| K3 | 0:26–0:30 | Giant **5** from glyph noise; then five mono labels, one per beat | Centre, giant type | Near-locked, light sweep | The number is the message; labels name the agents |
| S06 | 0:30–0:32 | **Real:** hover opens notch; `git status` typed with no click | Close | Locked | Keyboard follows the pointer |
| S07 | 0:32–0:34 | **Real:** new browser tab, a page loads, bookmarks bar | Medium | Locked | A browser in the notch |
| S08 | 0:34–0:36 | **Real:** closed notch shows "Claude done · 4m 12s" | Extreme close (2.5×) | Locked | Finish alerts |
| S09 | 0:36–0:38 | **Real:** top bar — media, weather, calendar, battery; ⌘-drag swaps two items on the beat | Close | Locked | Customisable top bar |
| S10 | 0:38–0:40 | **Real:** AI usage dropdown with provider bars | Close | Locked | Quota and reset times |
| S11 | 0:40–0:42 | **Real:** drag a file onto the notch; drag it out into a terminal tab (path types itself) | Medium | Locked | File shelf |
| S12 | 0:42–0:44 | **Real:** closed notch shows album art and the visualiser moving to this film's own score | Extreme close | Locked | Music in the closed notch |
| S13 | 0:44–0:46 | **Real:** pointer crosses to the external display; notch slides up here, down there | Two halves, J-cut | Hard cut on beat 3 | Multiple displays, follow the pointer |
| S14 | 0:46–0:50 | **Real:** the notch opens slowly to full width over the desktop; nothing cuts | Wide, **full** | Locked long take | The breath |
| K4a | 0:50–0:54 | "Free and open source." | One line, centre-left | Locked; light reveal | Fact |
| K4b | 0:54–0:58 | "macOS 14+ · Apple silicon and Intel" | One line | Locked | Fact |
| S15 | 0:58–1:00 | **Real:** open notch closes into the closed pill | Close, **full** | Locked | Put-away: it gets out of the way |
| K5 | 1:00–1:06 | End card: pill glyph + **Singularity** + `github.com/koc-Z3/Singularity` | Centre | Locked; CRT-off of the pill at 1:05.5 | Call to action |

## 5. Beat sheet (bars of 2 s at 120 BPM)

| Bars | Time | Picture | Caption toast (bottom-centre) |
|---|---|---|---|
| 1–2 | 0:00–0:04 | K1: pill; cursor blinks on every beat | 0:01.0–0:04.0 "Your coding agents need you." |
| 3–5 | 0:04–0:10 | K2: cards spawn on 8ths (bar 3–4), 16ths (bar 5); timers climb | 0:05.0–0:09.5 "They wait in windows you can't see." |
| 6 | 0:10–0:12 | K2f: freeze at 0:10.0; push-in; silence 0:10.0–0:11.75; light sweep 0:11.5 | — |
| 7–8 | 0:12–0:16 | S01: panel lands 0:12.0; click **Allow Once** 0:14.0 (bar 8 downbeat); lime ring | 0:12.5–0:16.0 "Answer them from the notch." |
| 9 | 0:16–0:18 | S02: click **Bypass** 0:17.0 | 0:16.0–0:18.0 "Bypass: allow the rest of the session." |
| 10–11 | 0:18–0:22 | S03: option click 0:19.0; type "keep it simple" 0:20.0–0:21.0; **Send** 0:21.5 | 0:18.0–0:21.5 "Answer its questions too." |
| 12 | 0:22–0:24 | S04: **Ignore** 0:22.0; notch closes 0:22.5; agent's own prompt 0:23.0 | 0:22.5–0:24.5 "Or let the agent ask itself." |
| 13 | 0:24–0:26 | S05: three agents | — |
| 14–15 | 0:26–0:30 | K3: "5" locks 0:26.0–0:27.0 (digit per 16th); labels 0:27.0, 27.5, 28.0, 28.5, 29.0 | (no caption over the number) |
| 16–23 | 0:30–0:46 | S06–S13, one per bar, cut on each downbeat; label chip top-left (mono caps) | label chips only: TERMINAL, BROWSER, FINISH ALERTS, TOP BAR, AI USAGE, FILE SHELF, MUSIC, DISPLAYS |
| 24–25 | 0:46–0:50 | S14 long take | — |
| 26–27 | 0:50–0:54 | K4a | (the line is the card) |
| 28–29 | 0:54–0:58 | K4b | (the line is the card) |
| 30 | 0:58–1:00 | S15 | — |
| 31–33 | 1:00–1:06 | K5 end card; final chord on 1:00.0; ring-out | (the card) |

Reading time (DIRECTOR.md §7, letters ÷ 15 + 1.5 s): every toast and card above meets it — the longest toast
("They wait in windows you can't see.", 34 letters → 3.8 s) is held 4.5 s; K4b (35 → 3.8 s) is held 4 s;
the end card is held 6 s (title cards ≥ 4 s).

## 6. Cue map (music grid first)

| Bars | Section | Instruments (keynote sound palette) | Cuts / actions on |
|---|---|---|---|
| 1–2 | Intro | low sine pulse on downbeats; felt cursor tick on every beat | toast at bar 1 beat 3 |
| 3–5 | Build (disorder) | marimba pattern enters bar 3, a 2nd marimba phases +1/16 per bar; shaker on 8ths → 16ths in bar 5; detuned "notification" pings (random pan) per spawned card | card spawns on 8ths / 16ths |
| 6 | Freeze | digital zero 0:10.0–0:11.75 (all tracks); a −60 dB room only; shimmer swells 0:11.5 (J-cut into the turn) | push-in, light sweep |
| 7–9 | Turn | **first sound after silence:** felt mallet + sine drop at 0:12.0; vibraphone chord on 0:14.0 with the click (glass tap, centred); marimba returns in one key (order replaces disorder) | panel land 0:12.0, click 0:14.0, Bypass 0:17.0 |
| 10–13 | Agents | + celesta melody (4 notes, repeats); low-profile key clicks on typing | option 0:19.0, Send 0:21.5, Ignore 0:22.0 |
| 14–15 | Number | everything drops to pulse + digit grains; one glockenspiel note per label | digits per 16th, labels per beat |
| 16–23 | Montage | full groove: marimba + vibes + plucked synth bass (with 2nd/3rd harmonics) + shaker; from bar 20 the beat divides (16ths) — acceleration without a tempo change | a cut on every downbeat; one foley per shot (window whoosh, file plop, tick) |
| 24–25 | Breath | subtractive: notes removed one per beat until one pad chord is left | none (long take) |
| 26–29 | Facts | pad + pulse; a single bowed-vibraphone note under each card | card in on downbeat |
| 30 | Put-away | each beat removes one layer; window whoosh reversed as the notch closes | close lands on 0:59.5 |
| 31–33 | End | final chord (all instruments, one hit) on 1:00.0; ring-out; CRT-off blip 1:05.5 | — |

## 7. Sound design table

| Section | Ambience | Main foley | Music state |
|---|---|---|---|
| Intro | quiet room, fan very low | cursor tick per beat | pulse only |
| Build | room + coil whine rising | scattered detuned pings, stacking thumps | phasing marimbas, shaker |
| Freeze | digital zero → −60 dB room | — | silent; shimmer J-cut |
| Turn | room | felt mallet + sine drop, glass tap on click | one-key marimba + vibes |
| Agents | room | key clicks, panel whoosh, Ignore "retract" | + celesta |
| Number | none | digit grains, glockenspiel per label | pulse |
| Montage | room (L-cut between shots) | whoosh, file plop, tick, slide | full groove, 16ths from bar 20 |
| Breath | room | none | one pad chord |
| Facts / End | none | light-sweep shimmer, CRT-off | pad → final chord |

The music track the footage plays in S12 (Music.app) is this score itself, so the visualiser in the shot moves
to the film's own beat. Record S12 after the score is rendered (DEMO_PLAN.md, step 5).

## 8. Titles and captions

- **Toasts:** bottom-centre dark translucent pill, 1 px light border, Inter 500 ~40 px (at 1080p), a small
  lime "speaking" dot; rise + fade in 0.16 s, land on the beat; never over the notch or a button being clicked
  (footage is lifted 40 px while a toast is up).
- **Label chips (montage):** top-left, JetBrains Mono caps, wide tracking, on a raised dark surface.
- **Cards (K3–K5):** Inter Tight 600 for the "5" (tracking −4.5 %); Inter 600 for fact lines, one line per
  screen; the URL in JetBrains Mono.
- **Typed text is its own subtitle:** text typed in footage (`git status`, "keep it simple") is not repeated as a
  toast; it goes only into `subtitles_en.srt`.
- All fonts are OFL (Inter, Inter Tight, JetBrains Mono) and listed in `CREDITS`.
