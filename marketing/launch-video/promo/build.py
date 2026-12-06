"""Compose the Singularity promo v5 (TREATMENT.md, PLAN.md §47) from the raw Screen Studio takes.

One walk through the app in the owner's storyboard order: a browser tab in the notch → Billie Jean plays and
shows in the top bar → the calendar (Christmas) → agents and a permission request → rearranging the top bar →
the v3 end card. Warm sunset stage; the menu bar outside the notch is black in every frame. v5: re-shot with
uBlock Origin Lite blocking YouTube's ads, one continuous camera with a gentle cursor zoom.

Usage: python build.py out/video.mp4 [--from S] [--to S] | out.png --still T | subtitles_en.srt --srt | --cues
Raw takes: $RAW/a.mp4 … e.mp4 (symlinks into the Screen Studio projects; the project folder next to each
mp4 holds the pointer data, since the raw video has no pointer).
"""
import json, math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.expanduser(os.environ.get('RAW', '~/AskAgentRecording/raw4'))
W, H, FPS = 1920, 1080, 60
WX, WY, WW, WH, WR = 192, 72, 1536, 864, 26
PX = 2.0                       # source pixels per point (Retina)
ORANGE = (232, 134, 90)         # Claude orange, the app icon's colour
CELL_ASPECT = 5 / 4.75          # Clawd: Claude Code's banner cells are 5 pt wide, 4.75 pt tall (§49)


def font(name, size):
    return ImageFont.truetype(os.path.join(HERE, 'fonts', name), size)


# ---------------------------------------------------------------- the cut (TREATMENT.md §4–5)
# The camera is not set per shot: one continuous camera follows clicks and typing (camera_track).
# Takes (RECORDING_LOG rows 56+): a browser + Billie Jean, b calendar, c agents + permission, d top bar,
# e the finish alert (OpenCode was slower than take c lasted).
# Each take starts with the notch closed and the pointer low, so every cut lands on the same state.
STEP = {1: 'BROWSER', 2: 'MUSIC', 3: 'CALENDAR', 4: 'AGENTS', 5: 'TOP BAR'}
SHOTS = [
    # 1 · a browser tab in the notch
    dict(dur=3.2, clip='a', src=0.7, step=1),
    dict(dur=3.0, clip='a', src=5.5, step=1),
    # 2 · Billie Jean plays; the top bar shows it; it keeps playing in the closed notch
    dict(dur=2.5, clip='a', src=11.7, step=2),
    dict(dur=3.6, clip='a', src=19.0, step=2),
    dict(dur=5.0, clip='a', src=23.8, step=2),
    # 3 · the calendar: this month, Christmas
    dict(dur=2.8, clip='b', src=0.6, step=3),
    dict(dur=4.8, clip='b', src=3.6, step=3),
    # 4 · agents: Claude Code, OpenCode, a permission request, the finish alert
    dict(dur=2.0, clip='c', src=1.75, step=4),
    dict(dur=2.8, clip='c', src=6.1, step=4),
    dict(dur=1.9, clip='c', src=13.1, step=4,
         clawd=[dict(kind='hop', t0=0.34, frm=(384.5, 138.5), to=(820, 63), px=4.75, aspect=CELL_ASPECT)]),
    dict(dur=2.6, clip='c', src=23.0, step=4,
         clawd=[dict(kind='stand', t0=0, at=(880, 556), eyes='d', dots=1.7, px=4.75, aspect=CELL_ASPECT)]),
    dict(dur=1.6, clip='c', src=27.4, step=4),
    dict(dur=2.6, clip='c', src=32.0, speed=1.5, step=4),
    dict(dur=1.8, clip='c', src=36.0, speed=1.5, step=4),
    dict(dur=1.8, clip='c', src=39.6, speed=1.5, step=4),
    dict(dur=4.2, clip='c', src=44.0, step=4),
    dict(dur=3.2, clip='e', src=56.8, step=4),
    # 5 · ⌘-drag rearranges the top bar
    dict(dur=2.6, clip='d', src=0.6, step=5),
    dict(dur=5.0, clip='d', src=3.1, step=5),
    # 6 · the v3 end card, unchanged (owner, 5 Dec 2026)
    dict(dur=8.0, card='end'),
]
_t = 0.0
for _s in SHOTS:
    _s['at'] = round(_t, 4)
    _s['chip'] = (_s['step'], STEP[_s['step']]) if 'step' in _s else None
    _t += _s['dur']
DUR = round(_t, 4)


def out_time(clip, src_t):
    """Output time at which source time src_t of a take is on screen (first shot that shows it)."""
    for s in SHOTS:
        if s.get('clip') == clip:
            sp = s.get('speed', 1.0)
            if s['src'] <= src_t < s['src'] + s['dur'] * sp:
                return round(s['at'] + (src_t - s['src']) / sp, 3)
    return None


def shot_at(i):
    return SHOTS[i]['at']


CAPTIONS = [
    (0.3, shot_at(2), 'A browser, right in the notch.'),
    (shot_at(2) + .2, shot_at(4), 'Play music. It shows up in the top bar.'),
    (shot_at(4), shot_at(5), 'Close the notch. The music keeps going.'),
    (shot_at(5) + .1, shot_at(6), 'Your calendar, one click away.'),
    (shot_at(6), shot_at(7), "Hover a day to see what's on."),
    (shot_at(7) + .1, shot_at(11), 'Real terminals. Run Claude Code…'),
    (shot_at(11), shot_at(14), '…and OpenCode, side by side.'),
    (shot_at(14), shot_at(15), 'Close it. They keep working.'),
    (shot_at(15), out_time('c', 46.59), 'Needs your OK? It drops down.'),
    (out_time('c', 46.59), shot_at(16), 'One click.'),
    (shot_at(16), shot_at(17), "And it tells you when they're done."),
    (shot_at(17) + .1, shot_at(19), '⌘-drag to rearrange the top bar.'),
]
TYPED = [  # typed in the footage: its own subtitle, only in the .srt (TREATMENT.md §8)
    (shot_at(1), shot_at(2), 'youtube.com/watch?v=…'),
    (shot_at(8), shot_at(9), 'cd singularity-demo · claude'),
    (shot_at(9), shot_at(11), 'What does calc.py do? Answer in one sentence.'),
    (shot_at(12), shot_at(13), 'opencode run "Write a unit test for add() in calc.py"'),
]
HANDLES = [('GitHub', 'koc-Z3'), ('X', '@ktsz_3'), ('Reddit', 'u/koc_Z3')]


def cues():
    """Times the score and the mix follow (score.py, build.sh)."""
    return dict(
        dur=DUR, end_card=SHOTS[-1]['at'],
        song_in=out_time('a', 13.62), song_out=SHOTS[-1]['at'] + 2.3, song_fade=SHOTS[-1]['at'] + 2.3 - 5.3,
        clicks=[out_time('a', 3.44), out_time('a', 5.75), out_time('b', 2.83), out_time('c', 3.11),
                out_time('c', 27.65), out_time('d', 5.23)],
        allow=out_time('c', 46.59), panel=out_time('c', 44.5), alert=out_time('e', 57.3),
        steps=[shot_at(0), shot_at(2), shot_at(5), shot_at(7), shot_at(17)],
    )


# ---------------------------------------------------------------- privacy (RECORDING_LOG #30, #40, #45–#47)
# The menu bar was black during the shoot (a click-through window above it, below the notch). The edit paints
# it black again outside the open notch, which also hides macOS's own recording dot. Web pages in the notch
# browser stay sharp (owner, 5 Dec 2026); the ads are gone (uBlock Origin Lite). Before Billie Jean plays, the
# media slot showed the Claude app's window title: painted black like the empty slot it was in v4 (BLACK).
OPEN = (333, 1395)
MENU_H = 37                    # menu bar height in points (notch Macs)
PAGE = (333, 98, 1062, 608)    # web page body in the notch browser
PAGE_ON = {}                   # pages stay sharp (owner, 5 Dec 2026)
KEEP = {'b': [(2.95, 9.4, (1119.5, 34.5, 261.5, 249.5), 11),     # the calendar dropdown (measured edges)
              (4.85, 8.25, (1169.5, 214.5, 199.5, 100.5), 9)]}   # and the Christmas hover card while it shows
EXTRA = {'c': [(27.3, 29.1, (399, 679, 500, 18)),          # Claude's activity line: "Bash · find /Users/<name>/…"
               (31.9, 33.7, (399, 679, 500, 18))]}         # and "Read · /Users/<name>/…/calc.py" (OCR, 10 fps)
BLACK = {'a': [(0.0, 11.95, (408, 2, 338, 29), 14.5)],
         'c': [(13.44, 27.8, (341, 90, 88, 50), 0)]}   # the banner's own Clawd once ours hops out of it (§49)   # the media slot until Billie Jean takes it (11.9 s)
# YouTube's country code ("AU") beside its logo reveals where the owner is (§51): fill it with the header colour
# just left of it (the header takes the video's tint, so a fixed colour would show).
FILL = {'a': [(8.0, 25.3, (505, 112, 15, 11))], 'b': [(1.0, 99, (505, 112, 15, 11))], 'd': [(0.0, 99, (505, 112, 15, 11))]}


# ---------------------------------------------------------------- pointer data
class Pointer:
    def __init__(self, clip):
        rec = os.path.dirname(os.path.realpath(os.path.join(RAW, clip + '.mp4')))
        meta = json.load(open(os.path.join(rec, 'metadata.json')))['sessions'][0]
        t0 = meta['processTimeStartMs']
        mv = json.load(open(os.path.join(rec, 'mousemoves-0.json')))
        self.t = np.array([(m['processTimeMs'] - t0) / 1000 for m in mv])
        self.x = np.array([m['x'] for m in mv])
        self.y = np.array([m['y'] for m in mv])
        self.ids = [m.get('cursorId', 'arrow') for m in mv]
        mc = json.load(open(os.path.join(rec, 'mouseclicks-0.json')))
        self.clicks = [((c['processTimeMs'] - t0) / 1000, c['x'], c['y']) for c in mc if c['type'] == 'mouseDown']
        self.ups = [(c['processTimeMs'] - t0) / 1000 for c in mc if c['type'] == 'mouseUp']
        kp = os.path.join(rec, 'keystrokes-0.json')
        self.keys = sorted((k['processTimeMs'] - t0) / 1000 for k in (json.load(open(kp)) if os.path.exists(kp) else [])
                           if k['type'] == 'keyDown')
        info = {c['id']: c for c in json.load(open(os.path.join(rec, 'cursors.json')))}
        self.img = {}
        for cid in set(self.ids):
            p = os.path.join(rec, 'cursors', cid + '.png')
            if cid in info and os.path.exists(p):
                self.img[cid] = (Image.open(p).convert('RGBA'), info[cid])

    def at(self, ts):
        if len(self.t) == 0:
            return None
        x = float(np.interp(ts, self.t, self.x))
        y = float(np.interp(ts, self.t, self.y))
        i = int(np.clip(np.searchsorted(self.t, ts) - 1, 0, len(self.ids) - 1))
        cid = self.ids[i] if self.ids[i] in self.img else 'arrow'
        return x, y, cid


# ---------------------------------------------------------------- stage, window, type
SUN_PAD = (240, 140)            # the sunset is drawn larger than the frame and drifts slowly


def make_sunset():
    """Warm sunset stage (PLAN.md §46): violet sky at the top, magenta, coral, Claude orange low on the right.
    Returns the oversized stage and the window's shadow mask."""
    bw, bh = W + SUN_PAD[0], H + SUN_PAD[1]
    yy, xx = np.mgrid[0:bh, 0:bw].astype(np.float32)
    u = np.clip(yy / bh * .78 + xx / bw * .30 - .04, 0, 1)                 # 0 top-left … 1 bottom-right
    stops = [(0.0, (38, 16, 74)), (.30, (104, 30, 112)), (.55, (196, 56, 112)), (.76, (238, 104, 92)),
             (1.0, (250, 160, 86))]
    img = np.zeros((bh, bw, 3), np.float32)
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        m = (u >= p0) & (u <= p1)
        k = ((u - p0) / (p1 - p0))[..., None]
        img[m] = (np.array(c0) * (1 - k) + np.array(c1) * k)[m]
    sun = np.exp(-(((xx - bw * .80) / (bw * .22)) ** 2 + ((yy - bh * .98) / (bh * .30)) ** 2))[..., None]
    img = img * (1 - .45 * sun) + np.array([255, 196, 120]) * .45 * sun
    haze = np.exp(-(((xx - bw * .12) / (bw * .25)) ** 2 + ((yy - bh * .18) / (bh * .30)) ** 2))[..., None]
    img = img + np.array([70, 40, 120]) * .35 * haze
    rng = np.random.default_rng(3)
    img += rng.normal(0, 1.6, img.shape[:2])[..., None]                   # fine grain against banding
    big = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    sh = Image.new('L', (W, H), 0)
    ImageDraw.Draw(sh).rounded_rectangle((WX, WY + 20, WX + WW, WY + WH + 20), WR, fill=150)
    return big, sh.filter(ImageFilter.GaussianBlur(30))


SHADOW = Image.new('RGB', (W, H), (34, 8, 34))


def sunset_at(big, sh, t):
    ox = SUN_PAD[0] / 2 + SUN_PAD[0] / 2 * .8 * math.sin(2 * math.pi * t / 26)
    oy = SUN_PAD[1] / 2 + SUN_PAD[1] / 2 * .8 * math.cos(2 * math.pi * t / 34)
    stage = big.crop((int(ox), int(oy), int(ox) + W, int(oy) + H))
    return Image.composite(SHADOW, stage, sh)


def make_stage():
    """The v3 Dark Tech Keynote stage, kept for the end card."""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    base = np.array([7, 8, 11], np.float32)
    lift = np.exp(-(((xx - W / 2) / (W * .45)) ** 2 + ((yy + 120) / (H * .55)) ** 2))[..., None] * np.array([22, 25, 32])
    glow = np.exp(-(((xx - W * .82) / (W * .25)) ** 2 + ((yy - H * .75) / (H * .35)) ** 2))[..., None] * np.array([6, 10, 18])
    img = base + lift + glow
    g = np.zeros((H, W), np.float32)
    for i, x in enumerate(range(0, W, 48)):
        g[:, x] = .06 if i % 4 == 0 else .03
    for i, y in enumerate(range(0, H, 48)):
        g[y, :] = np.maximum(g[y, :], .06 if i % 4 == 0 else .03)
    img = img + g[..., None] * 255 * .55
    r = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    img *= (1 - .5 * np.clip(r - .45, 0, 1) ** 1.5)[..., None]
    stage = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    sh = Image.new('L', (W, H), 0)
    ImageDraw.Draw(sh).rounded_rectangle((WX, WY + 18, WX + WW, WY + WH + 18), WR, fill=200)
    sh = sh.filter(ImageFilter.GaussianBlur(28))
    windowed = Image.composite(Image.new('RGB', (W, H), (0, 0, 0)), stage, sh)
    return stage, windowed


def round_mask():
    m = Image.new('L', (WW * 2, WH * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, WW * 2 - 1, WH * 2 - 1), WR * 2, fill=255)
    return m.resize((WW, WH), Image.LANCZOS)


def border_layer():
    b = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(b).rounded_rectangle((WX - 1, WY - 1, WX + WW, WY + WH), WR + 1, outline=(255, 255, 255, 22), width=1)
    return b


def ease(p):
    p = min(1.0, max(0.0, p))
    s = 1.3                                  # fast-out, one small overshoot (STYLE.md §5)
    p -= 1
    return p * p * ((s + 1) * p + s) + 1


def smooth(p):
    p = min(1.0, max(0.0, p))
    return p * p * (3 - 2 * p)


# ---------------------------------------------------------------- camera (PLAN.md §47)
# One camera for the whole film, in output time, so a cut never resets it. At rest it shows the whole
# desktop (REST). Like Screen Studio's cursor zoom it eases in to ZOOM around each click (and holds through
# a drag) and while typing, centred on the pointer (typing: on the field clicked last), then eases out.
REST = (0, 0, 1728)
SCREEN = (1728, 1117)
ZOOM = 1.8
LEAD, HOLD = 0.55, 1.25          # zoom target starts before a click, holds after the mouse-up
TYPE_GAP, TYPE_TAIL = 1.4, 0.9   # key presses closer than this are one burst; hold after the last key
OMEGA = 6.5                      # critically damped spring: settles in about 0.7 s
BRIDGE = 1.5                     # a rest shorter than this (output s) between two zooms pans instead of zooming out
# Moments with no click or typing that still need a closer look (source seconds per take, point, zoom).
FOCUS = {
    'a': [(19.2, 25.0, (560, 18), 2.2),           # the pointer rests on the media slot
          (25.0, 29.0, (864, 16), 4.0)],          # the closed notch: album art and the moving bars, centred (§48)
    'b': [(0.0, 1.5, (864, 16), 4.0),             # held across the cut until the notch opens again
          (3.6, 8.4, (1250, 150), 2.0)],          # the calendar dropdown and the Christmas hover card
    'c': [(6.0, 9.6, (700, 230), 1.8),            # `cd singularity-demo`, `claude` at the top of the terminal
          (13.1, 15.1, (640, 230), 1.8),          # the banner; Clawd hops out
          (21.8, 25.9, (760, 470), 1.8),          # the prompt line at the bottom
          (31.8, 36.9, (700, 230), 1.8),          # `opencode run …`
          (44.2, 48.4, (864, 145), 3.2)],         # the permission request fills the frame (§48)
    'e': [(56.8, 60.2, (864, 22), 2.4)],          # "OpenCode done" in the closed notch
}


def zoom_windows(ptr):
    """(start, end, anchor, zoom) in source time; anchor (x, y) is fixed, None follows the pointer."""
    wins = []
    ups = sorted(ptr.ups)
    for tc, x, y in ptr.clicks:
        up = next((u for u in ups if u >= tc), tc)
        wins.append((tc - LEAD, max(up, tc) + HOLD, None, ZOOM))
    burst = []
    for k in ptr.keys + [1e9]:
        if burst and k - burst[-1] > TYPE_GAP:
            k0, k1 = burst[0], burst[-1]
            field = [(x, y) for tc, x, y in ptr.clicks if tc <= k0 and k0 - tc < 15]
            wins.append((k0 - 0.35, k1 + TYPE_TAIL, field[-1] if field else None, ZOOM))
            burst = []
        if k < 1e9:
            burst.append(k)
    return wins


def camera_track():
    """Per output frame index: (x, y, w) in source points."""
    ptrs, targets = {}, []
    for shot in SHOTS:
        n = int(round(shot['dur'] * FPS))
        if 'card' in shot:
            targets += [None] * n
            continue
        clip = shot['clip']
        if clip not in ptrs:
            p = Pointer(clip)
            ptrs[clip] = (p, zoom_windows(p) + [(t0, t1, at, z) for t0, t1, at, z in FOCUS.get(clip, [])])
        p, wins = ptrs[clip]
        sp = shot.get('speed', 1.0)
        for i in range(n):
            ts = shot['src'] + i / FPS * sp
            hit = [w for w in wins if w[0] <= ts < w[1]]
            if not hit:
                targets.append('rest')
                continue
            fixed = [w for w in hit if w[2] is not None]
            win = fixed[-1] if fixed else hit[-1]
            pos = win[2] or p.at(ts)[:2]
            targets.append((win[3], pos[0], pos[1]))
    rest = (1.0, REST[0] + REST[2] / 2, REST[1] + REST[2] * 9 / 32)
    i = 0
    while i < len(targets):                # short rests between two zooms: hold the zoom, pan to the next one
        if targets[i] != 'rest':
            i += 1
            continue
        j = i
        while j < len(targets) and targets[j] == 'rest':
            j += 1
        nxt = targets[j] if j < len(targets) else None
        bridge = i > 0 and nxt not in (None, 'rest') and (j - i) < BRIDGE * FPS
        for k in range(i, j):
            targets[k] = nxt if bridge else rest
        i = j
    track = []
    state = None
    vel = [0.0, 0.0, 0.0]
    dt = 1 / FPS
    for tg in targets:
        if tg is None:                   # the end card: the camera stays where it was
            track.append(track[-1] if track else REST)
            continue
        goal = (math.log(tg[0]), tg[1], tg[2])
        if state is None:
            state = list(goal)
        for k in range(3):
            acc = OMEGA * OMEGA * (goal[k] - state[k]) - 2 * OMEGA * vel[k]
            vel[k] += acc * dt
            state[k] += vel[k] * dt
        z = math.exp(state[0])
        w = REST[2] / z
        h = w * 9 / 16
        x = min(max(state[1] - w / 2, 0), SCREEN[0] - w)
        y = min(max(state[2] - h / 2, 0), SCREEN[1] - h)
        track.append((x, y, w))
    return track


# ---------------------------------------------------------------- overlays
F_CAP = font('Inter-Bold.ttf', 36)
F_CHIP = font('Inter-SemiBold.ttf', 19)
F_X = font('Inter-SemiBold.ttf', 21)
F_XL = font('Inter-Medium.ttf', 21)


def caption_layer(text, alpha, rise):
    tw = F_CAP.getlength(text)
    pw, ph = int(tw + 96), 66
    x0 = (W - pw) // 2
    y0 = int(970 + 8 * (1 - rise))
    lay = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    d.rounded_rectangle((x0, y0, x0 + pw, y0 + ph), ph // 2, fill=(24, 10, 30, int(222 * alpha)),
                        outline=(255, 255, 255, int(40 * alpha)), width=1)
    d.ellipse((x0 + 30, y0 + ph // 2 - 6, x0 + 42, y0 + ph // 2 + 6), fill=ORANGE + (int(255 * alpha),))
    d.text((x0 + 60, y0 + ph // 2), text, font=F_CAP, fill=(245, 246, 248, int(255 * alpha)), anchor='lm')
    return lay


def chrome_layer(chip):
    lay = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    x = W - WX
    for i, (k, v) in enumerate(reversed(HANDLES)):
        x -= F_X.getlength(v)
        d.text((x, 38), v, font=F_X, fill=(255, 255, 255, 235), anchor='lm')
        x -= 8 + F_XL.getlength(k)
        d.text((x, 38), k, font=F_XL, fill=(255, 255, 255, 160), anchor='lm')
        if i < len(HANDLES) - 1:
            x -= 24
            d.ellipse((x + 8, 36, x + 12, 40), fill=(255, 255, 255, 120))
    if chip:                                               # (step number, name): "1 · BROWSER"
        n, name = chip
        spaced = f'{n}   ·   ' + ' '.join(name)
        tw = F_CHIP.getlength(spaced)
        d.rounded_rectangle((WX, 22, WX + tw + 44, 54), 16, fill=(24, 10, 30, 225), outline=(255, 255, 255, 40), width=1)
        d.ellipse((WX + 14, 34, WX + 22, 42), fill=ORANGE + (255,))
        d.text((WX + 32, 38), spaced, font=F_CHIP, fill=(246, 238, 240, 255), anchor='lm')
    return lay


def pill(d, cx, cy, w, h, alpha=1.0, dot=True):
    d.rounded_rectangle((cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), h / 2, fill=(0, 0, 0, int(255 * alpha)),
                        outline=(255, 255, 255, int(40 * alpha)), width=1)
    if dot:
        d.ellipse((cx + w / 2 - h * .62, cy - h * .16, cx + w / 2 - h * .3, cy + h * .16), fill=ORANGE + (int(255 * alpha),))


def light_reveal(layer, t, x0, x1):
    """Only pixels the light band has passed turn on (STYLE.md §8)."""
    a = np.asarray(layer).astype(np.float32)
    front = x0 + (x1 - x0) * smooth(t)
    xs = np.arange(W, dtype=np.float32)
    m = np.clip((front - xs) / 120, 0, 1)
    glint = np.exp(-((xs - front) / 60) ** 2) * .18 * (1 if t < 1 else 0)
    a[..., 3] *= (m + 0 * glint)[None, :]
    a[..., :3] = np.clip(a[..., :3] + glint[None, :, None] * 255, 0, 255)
    return Image.fromarray(a.astype(np.uint8))


F_TITLE = font('InterDisplay-Bold.ttf', 150)
F_LINE = font('Inter-Medium.ttf', 44)
F_URL = font('Inter-SemiBold.ttf', 38)


LOGO = Image.open(os.path.join(HERE, '..', '..', 'logo', 'singularity-icon-1024.png')).convert('RGBA')
F_NOTE = font('Inter-Medium.ttf', 19)


def paste_logo(lay, cx, cy, size, alpha=1.0, sy=1.0):
    w, h = max(1, int(size)), max(1, int(size * sy))
    lg = LOGO.resize((w, h), Image.LANCZOS)
    if alpha < 1:
        lg.putalpha(lg.split()[3].point(lambda v: int(v * alpha)))
    lay.alpha_composite(lg, (int(cx - w / 2), int(cy - h / 2)))


def card(kind, t, stage):
    img = stage.copy().convert('RGBA')
    lay = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    if kind == 'title':
        paste_logo(lay, W / 2, 300, 190 * (0.6 + 0.4 * ease(t / 0.35)), alpha=min(1, t / 0.2))
        d.text((W / 2, 500), 'Singularity', font=F_TITLE, fill=(246, 247, 250, 255), anchor='mm')
        lay = light_reveal(lay, (t - 0.25) / 1.0, W * .2, W * .85)
        if t > 1.6:
            a = smooth((t - 1.6) / 0.4)
            l2 = Image.new('RGBA', (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(l2).text((W / 2, 640 + 10 * (1 - a)), 'Your coding agents, in the notch.', font=F_LINE,
                                    fill=(170, 176, 188, int(255 * a)), anchor='mm')
            lay = Image.alpha_composite(lay, l2)
    else:  # end card (PLAN.md §48): the v3 layout, a tagline, "Open source"; the icon closes CRT-style at 7.5 s
        close = smooth((t - 7.5) / 0.35)
        if close < 1:
            paste_logo(lay, W / 2, 250, 160 * (1 - .4 * close), alpha=min(1, t / 0.2) * (1 - close * .3), sy=max(.02, 1 - close))
        fade = 1 - smooth((t - 7.3) / 0.5)
        al = lambda t0: int(255 * smooth((t - t0) / 0.3) * fade)
        d.text((W / 2, 405), 'Singularity', font=F_TITLE, fill=(255, 255, 255, al(0)), anchor='mm')
        d.text((W / 2, 532), TAGLINE, font=F_TAG, fill=(255, 255, 255, al(.6)), anchor='mm')
        d.text((W / 2, 597), 'Open source  ·  macOS 14+', font=F_SUB, fill=(196, 200, 210, al(1.2)), anchor='mm')
        url, a3 = 'github.com/koc-Z3/Singularity', al(1.8)
        uw = F_URL.getlength(url)
        d.rounded_rectangle((W / 2 - uw / 2 - 28, 682 - 34, W / 2 + uw / 2 + 28, 682 + 34), 34, fill=(14, 8, 24, int(a3 * .67)))
        d.text((W / 2, 682), url, font=F_URL, fill=ORANGE + (a3,), anchor='mm')
        a4 = al(2.4)
        parts = []
        for k, v in HANDLES:
            parts += [(k + ' ', F_XL, (226, 228, 234)), (v, F_X, (255, 255, 255)), ('      ', F_XL, (0, 0, 0))]
        parts = parts[:-1]
        x = W / 2 - sum(f.getlength(p) for p, f, _ in parts) / 2
        for p, f, col in parts:
            d.text((x, 760), p, font=f, fill=col + (a4,), anchor='lm')
            x += f.getlength(p)
        d.text((W / 2, 1010), 'Claude Code and Clawd belong to Anthropic. Singularity is an independent project, '
               'not affiliated with Anthropic.', font=F_NOTE, fill=(255, 255, 255, int(al(3.0) * .75)), anchor='mm')
        sh = lay.split()[3].point(lambda v: int(v * .45)).filter(ImageFilter.GaussianBlur(10))
        img = Image.alpha_composite(img, Image.merge('RGBA', (*Image.new('RGB', (W, H), (20, 6, 30)).split(), sh)))
    img = Image.alpha_composite(img, lay)
    if kind == 'end' and t > 7.6:
        img = Image.blend(img, Image.new('RGBA', (W, H), (0, 0, 0, 255)), smooth((t - 7.6) / 0.4))
    return img.convert('RGB')


TAGLINE = 'Terminal and browser, all in one notch.'
F_TAG = font('Inter-SemiBold.ttf', 46)
F_SUB = font('Inter-Medium.ttf', 34)
_GLOW = {}


def end_stage(stage, t):
    """The v3 dark grid stage with a warm orange glow that breathes behind the icon and a violet light that
    drifts along the bottom (owner's pick, 5 Dec 2026)."""
    if not _GLOW:
        yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
        _GLOW['xx'], _GLOW['yy'] = xx, yy
        _GLOW['g'] = np.exp(-(((xx - W / 2) / (W * .30)) ** 2 + ((yy - 280) / (H * .45)) ** 2))[..., None]
        _GLOW['base'] = np.asarray(stage, np.float32)
    xx, yy = _GLOW['xx'], _GLOW['yy']
    g2 = np.exp(-(((xx - W * (.5 + .25 * math.sin(t / 2.5))) / (W * .35)) ** 2 + ((yy - H * 1.05) / (H * .35)) ** 2))[..., None]
    img = _GLOW['base'] + np.array([232, 134, 90]) * (.22 + .04 * math.sin(t * 1.3)) * _GLOW['g'] + np.array([150, 60, 140]) * .25 * g2
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


# ---------------------------------------------------------------- footage
def reader(shot, n):
    ux, uy, uw, uh = 0, 0, 3456, 2234         # the whole screen: the camera can go anywhere
    sp = shot.get('speed', 1.0)
    cmd = ['ffmpeg', '-v', 'error', '-ss', f"{shot['src']:.3f}", '-i', os.path.join(RAW, shot['clip'] + '.mp4'),
           '-vf', f'crop={uw}:{uh}:{ux}:{uy},setpts=(PTS-STARTPTS)/{sp},fps={FPS}',
           '-frames:v', str(n), '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-']
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = uw * uh * 3
    last = None
    for _ in range(n):
        buf = p.stdout.read(size)
        if len(buf) == size:
            last = Image.frombuffer('RGB', (uw, uh), buf, 'raw', 'RGB', 0, 1).copy()
        yield last, (ux, uy)
    p.stdout.close()
    p.wait()


def blur_box(img, box, strength=56, dim=.5):
    box = (max(0, int(box[0])), max(0, int(box[1])), min(img.width, int(box[2])), min(img.height, int(box[3])))
    if box[2] - box[0] < 2 or box[3] - box[1] < 2:
        return
    reg = img.crop(box)
    small = reg.resize((max(1, reg.width // strength), max(1, reg.height // strength)), Image.BOX)
    reg = small.resize(reg.size, Image.BILINEAR).filter(ImageFilter.GaussianBlur(strength // 3))
    reg = Image.blend(reg, Image.new('RGB', reg.size, (16, 17, 21)), dim)
    img.paste(reg, box)


def apply_privacy(img, clip, ts, off):
    ox, oy = off
    box = lambda r: (r[0] * PX - ox, r[1] * PX - oy, (r[0] + r[2]) * PX - ox, (r[1] + r[3]) * PX - oy)
    clamp = lambda b: (max(0, int(b[0])), max(0, int(b[1])), min(img.width, int(b[2])), min(img.height, int(b[3])))
    for t0, t1 in PAGE_ON.get(clip, []):
        if t0 <= ts < t1:
            kept = []
            for k0, k1, r, rad in KEEP.get(clip, []):              # sharp UI over the page, rounded like it
                if k0 <= ts < k1:
                    b = clamp(box(r))
                    if b[2] > b[0] and b[3] > b[1]:
                        m = Image.new('L', (b[2] - b[0], b[3] - b[1]), 0)
                        ImageDraw.Draw(m).rounded_rectangle((0, 0, m.width - 1, m.height - 1), rad * PX, fill=255)
                        kept.append((b, img.crop(b), m))
            blur_box(img, box(PAGE))
            for b, reg, m in kept:
                img.paste(reg, b[:2], m)
    for t0, t1, r in EXTRA.get(clip, []):
        if t0 <= ts < t1:
            blur_box(img, box(r), strength=20, dim=.55)
    for t0, t1, r in FILL.get(clip, []):
        if t0 <= ts < t1:
            b = clamp(box(r))
            sx, sy = b[0] - 3, (b[1] + b[3]) // 2
            if b[2] > b[0] and b[3] > b[1] and 0 <= sx < img.width and 0 <= sy < img.height:
                ImageDraw.Draw(img).rectangle(b, fill=img.getpixel((sx, sy)))
    for t0, t1, r, rad in BLACK.get(clip, []):
        if t0 <= ts < t1:
            ImageDraw.Draw(img).rounded_rectangle(box(r), rad * PX, fill=(0, 0, 0))
    mh = MENU_H * PX - oy                                  # black menu bar outside the notch
    if mh > 0:
        d = ImageDraw.Draw(img)
        if OPEN[0] * PX - ox > 0:
            d.rectangle((0, 0, OPEN[0] * PX - ox, mh), fill=(0, 0, 0))
        if OPEN[1] * PX - ox < img.width:
            d.rectangle((OPEN[1] * PX - ox, 0, img.width, mh), fill=(0, 0, 0))
    return img


# ---------------------------------------------------------------- Clawd (Lemo-Opuscar living-screencast)
# Claude Code's mascot, 18×10 square pixels (the terminal logo's quadrant characters, demo/clawd.js). It is
# born from the `claude` banner in the notch terminal (match-cut), crouches, hops out and lands on a top edge.
CLAY, EYE = (180, 112, 107), (0, 0, 0)          # the banner logo's colour in this terminal, eyes the terminal's black (§49)


def clawd_cells(eyes='n', arms='down', legs='stand'):
    """Clawd on the grid of Claude Code's banner logo (take c, 14.0 s): 17 columns of 5 pt by 10 rows of 4.75 pt.
    Body columns 2-14 rows 0-7, arms 0-1 and 15-16, legs 2, 4, 12, 14, eyes in columns 4 and 12."""
    P = {}
    for r in range(8):
        for c in range(2, 15):
            P[(c, r)] = 1
    if arms == 'up':
        arm = [(c, r) for r in (0, 1, 2, 3) for c in (0, 1, 15, 16)]
    elif arms == 'wave':
        arm = [(c, r) for r in (4, 5) for c in (0, 1)] + [(c, r) for r in (0, 1, 2, 3) for c in (15, 16)]
    else:
        arm = [(c, r) for r in (4, 5) for c in (0, 1, 15, 16)]
    for p in arm:
        P[p] = 1
    for c, h in dict(stand=[(2, 2), (4, 2), (12, 2), (14, 2)], tuck=[(2, 1), (4, 1), (12, 1), (14, 1)])[legs]:
        for r in range(8, 8 + h):
            P[(c, r)] = 1
    for p in dict(n=[(4, 2), (4, 3), (12, 2), (12, 3)], d=[(4, 3), (4, 4), (12, 3), (12, 4)],
                  l=[(3, 2), (3, 3), (11, 2), (11, 3)], blink=[(4, 3), (12, 3)],
                  happy=[(3, 3), (4, 2), (5, 3), (11, 3), (12, 2), (13, 3)])[eyes]:
        P[p] = 2
    return P


def draw_clawd(d, cx, feet, px, eyes='n', arms='down', legs='stand', sq=0.0, flip=False, aspect=1.0):
    sx, sy = px * aspect * (1 + sq * .7), px * (1 - sq)
    x0, y0 = round((cx - 8.5 * sx) * 2) / 2, round((feet - 10 * sy) * 2) / 2    # stepped on a half-pixel grid
    for (c, r), v in clawd_cells(eyes, arms, legs).items():
        if flip:
            c = 16 - c
        col = EYE if v == 2 else CLAY
        d.rectangle((x0 + c * sx, y0 + r * sy, x0 + (c + 1) * sx - .01, y0 + (r + 1) * sy - .01), fill=col + (255,))
    return x0, y0


def clawd_layer(frame, shot, tl, t, rect):
    acts = shot.get('clawd')
    if not acts:
        return frame
    rx, ry, rw = rect
    k = WW / rw
    to_out = lambda p: (WX + (p[0] - rx) * k, WY + (p[1] - ry) * k)
    beat = .08 * max(0.0, math.cos(2 * math.pi * t / 0.5)) ** 10                # breathes on the beat
    blink = int(t * 10) % 31 == 0
    d = ImageDraw.Draw(frame, 'RGBA')
    for a in acts:
        px = a.get('px', 6.0) * k                          # the banner logo's pixel, in points
        asp = a.get('aspect', 1.0)
        lt = tl - a['t0']
        if lt < 0:
            continue
        if a['kind'] == 'stand':
            x, y = to_out(a['at'])
            eyes = 'blink' if blink else a.get('eyes', 'n')
            draw_clawd(d, x, y, px, eyes=eyes, sq=beat, aspect=asp)
            if a.get('dots') is not None and tl >= a['dots']:
                n = 1 + int(t / 0.25) % 3
                for i in range(n):
                    d.rectangle((x - 3 * px + i * 3 * px, y - 13 * px, x - 1 * px + i * 3 * px, y - 11 * px), fill=(235, 235, 240, 255))
            continue
        (fx, fy), (txo, tyo) = to_out(a['frm']), to_out(a['to'])
        if lt < .2:                                        # comes alive in the banner: blinks
            draw_clawd(d, fx, fy, px, eyes='blink' if .08 < lt < .14 else 'n', aspect=asp)
        elif lt < .32:                                     # anticipation crouch
            draw_clawd(d, fx, fy, px, eyes='n', legs='tuck', sq=.28 * (lt - .2) / .12, aspect=asp)
        elif lt < .72:                                     # the hop: stretch, arms up, tucked legs
            p = (lt - .32) / .4
            e = p * p * (3 - 2 * p)
            x = fx + (txo - fx) * e
            y = fy + (tyo - fy) * e - 4 * (60 * k + abs(fy - tyo) * .5) * p * (1 - p)
            draw_clawd(d, x, y, px, eyes='n', arms='up', legs='tuck', sq=-.2 if p < .8 else .15, aspect=asp)
        else:                                              # landing squash, dust, then a wave
            q = lt - .72
            sq = .3 * math.exp(-q * 14) * math.cos(q * 30) if q < .35 else beat
            happy = q > .35
            arms = 'wave' if .35 < q < 1.3 and int(q / .18) % 2 == 0 else 'down'
            draw_clawd(d, txo, tyo, px, eyes='happy' if happy and not blink else 'n', arms=arms, sq=sq, aspect=asp)
            if q < .4:
                for i in range(6):
                    side = 1 if i % 2 else -1
                    dx = side * (10 + (i // 2 + 1) * 9) * px / 4 * (1 - (1 - q / .4) ** 2)
                    dy = -(4 + (i // 2) * 3) * px / 4 * math.sin(math.pi * q / .4)
                    sz = px * .7 * (1 - q / .4 * .6)
                    d.rectangle((txo + dx - sz / 2, tyo + dy - sz, txo + dx + sz / 2, tyo + dy),
                                fill=(207, 199, 182, int(255 * (1 - q / .4))))
    return frame


def draw_pointer(view, ptr, ts, rect, scale):
    pos = ptr.at(ts)
    if not pos:
        return
    x, y, cid = pos
    rx, ry, rw = rect
    k = WW / rw                                           # output px per point
    cimg, info = ptr.img.get(cid, ptr.img.get('arrow'))
    sw, shh = info['standardSize']['width'], info['standardSize']['height']
    cs = k * 1.15
    im = cimg.resize((max(1, int(sw * cs)), max(1, int(shh * cs))), Image.LANCZOS)
    px, py = (x - rx) * k - info['hotSpot']['x'] * cs, (y - ry) * k - info['hotSpot']['y'] * cs
    # click ripple
    d = ImageDraw.Draw(view, 'RGBA')
    for ct, cx, cy in ptr.clicks:
        dt = ts - ct
        if 0 <= dt < .45:
            r = (8 + 34 * smooth(dt / .45)) * k / 1.6
            a = int(200 * (1 - dt / .45))
            ox, oy = (cx - rx) * k, (cy - ry) * k
            d.ellipse((ox - r, oy - r, ox + r, oy + r), outline=(255, 255, 255, a), width=max(2, int(3 * k / 1.6)))
    if -60 < px < WW and -60 < py < WH:
        view.paste(im, (int(px), int(py)), im)


def render(out, t_from=0.0, t_to=DUR, still=None):
    stage, _ = make_stage()                               # the v3 dark grid stage, under both cards
    sun, sun_sh = make_sunset()
    mask = round_mask()
    border = border_layer()
    chrome = {s.get('chip'): chrome_layer(s.get('chip')) for s in SHOTS}
    last = None                                           # the last footage frame, for the blend into the end card
    ptrs = {}
    track = camera_track()
    enc = None
    if not still:
        enc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}',
                                '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-preset', 'medium', '-crf', '16',
                                '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], stdin=subprocess.PIPE)
    for shot in SHOTS:
        a, b = shot['at'], shot['at'] + shot['dur']
        if b <= t_from or a >= t_to:
            continue
        if still is not None and not (a <= still < b):
            continue
        n = int(round(shot['dur'] * FPS))
        if 'card' in shot:
            frames = ((None, None) for _ in range(n))
        else:
            if shot['clip'] not in ptrs:
                ptrs[shot['clip']] = Pointer(shot['clip'])
            frames = reader(shot, n)
        for i, (src, off) in enumerate(frames):
            t = a + i / FPS
            if t < t_from or t >= t_to or (still is not None and abs(t - still) > .5 / FPS):
                continue
            ts_local = i / FPS
            if 'card' in shot:
                frame = card(shot['card'], ts_local, end_stage(stage, ts_local) if shot['card'] == 'end' else stage)
                if last is not None and ts_local < .4:
                    frame = Image.blend(last, frame, smooth(ts_local / .4))
            else:
                sp = shot.get('speed', 1.0)
                ts = shot['src'] + ts_local * sp
                src = apply_privacy(src.copy(), shot['clip'], ts, off)
                rx, ry, rw = track[min(len(track) - 1, int(round(t * FPS)))]
                rx = min(max(rx, off[0] / PX), (off[0] + src.width) / PX - rw)
                ry = min(max(ry, off[1] / PX), (off[1] + src.height) / PX - rw * 9 / 16)
                rect = (rx, ry, rw)
                box = (rx * PX - off[0], ry * PX - off[1], (rx + rw) * PX - off[0], (ry + rw * 9 / 16) * PX - off[1])
                view = src.resize((WW, WH), Image.BICUBIC, box=box)
                draw_pointer(view, ptrs[shot['clip']], ts, rect, 1.0)
                frame = sunset_at(sun, sun_sh, t)
                frame.paste(view, (WX, WY), mask)
                frame = frame.convert('RGBA')
                frame = Image.alpha_composite(frame, border)
                frame = Image.alpha_composite(frame, chrome[shot.get('chip')])
                frame = clawd_layer(frame, shot, ts_local, t, rect)
                for c0, c1, text in CAPTIONS:
                    if c0 <= t < c1:
                        p = (t - c0) / .16
                        q = (c1 - t) / .12
                        alpha = smooth(min(p, q, 1))
                        frame = Image.alpha_composite(frame, caption_layer(text, alpha, smooth(min(p, 1))))
                frame = frame.convert('RGB')
                last = frame
            if still is not None:
                frame.save(out)
                return
            enc.stdin.write(frame.tobytes())
        print(f"shot {shot.get('clip', shot.get('card'))} @ {a:.1f}s done", flush=True)
    if enc:
        enc.stdin.close()
        enc.wait()


def srt(path):
    def ts(s):
        return f'{int(s // 3600):02d}:{int(s % 3600 // 60):02d}:{int(s % 60):02d},{int(round(s % 1 * 1000)):03d}'
    rows = sorted(CAPTIONS + TYPED)
    with open(path, 'w') as f:
        for i, (a, b, text) in enumerate(rows, 1):
            f.write(f'{i}\n{ts(a)} --> {ts(b)}\n{text}\n\n')


if __name__ == '__main__':
    args = sys.argv[1:]
    out = args[0] if args else ''
    if '--cues' in args:
        print(json.dumps(cues(), indent=1))
    elif '--srt' in args:
        srt(out)
    elif '--still' in args:
        render(out, still=float(args[args.index('--still') + 1]))
    else:
        tf = float(args[args.index('--from') + 1]) if '--from' in args else 0.0
        tt = float(args[args.index('--to') + 1]) if '--to' in args else DUR
        render(out, tf, tt)
