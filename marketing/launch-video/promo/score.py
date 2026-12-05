"""Score and pre-mix for the Singularity promo v7 (PLAN.md §49, TREATMENT.md §4).

  0 … song_in          an intro written for this film: bowed vibraphone pad, shaker, a sparkle on the two clicks,
                       a tom riser into the song
  song_in … song_out   Billie Jean, continuous from its first beat, from the owner's own screen recording of YouTube.
                       From song_fade it fades out at an equal number of dB per second (the level falls fast at first,
                       then ever more slowly) and is gone before the end card shows the owner's handles
  over the song        foley: a woodblock on clicks, a glass tap on Allow Once, a two-note chime on the alert
  end card             a soft F#m9 vibraphone ring in the song's key under its tail; a blip as the icon closes

Run with the library's Python: $LIB/.venv/bin/python score.py out/score.wav out/premix.wav
"""
import json, os, subprocess, sys
LIB = os.environ.get('LIB', os.path.expanduser('~/lemo-opuscar'))
sys.path.insert(0, LIB)
import numpy as np, soundfile as sf
from core.audio import sampler as S
from core.audio.sfx import SR

HERE = os.path.dirname(os.path.abspath(__file__))
C = json.load(open(os.path.join(HERE, 'out', 'cues.json')))
DUR = C['dur']
BEAT = 60 / 117
S.seed(11)
# The song: the owner's screen recording of 5 Dec 2026, 12:40:48 (an earlier take a), which plays Billie Jean for
# 65 s from its first beat (take a's recording stops 16 s into the song). Same audio as take a: cross-correlation 0.99.
SONG = os.path.expanduser(os.environ.get('SONG', '~/Screen Studio Projects/Built-in Retina Display 2026-12-05 '
                                                 '12:40:48.screenstudio/recording/channel-1-system-audio-0.m4a'))
SONG_FIRST_BEAT = 17.42
SONG_FADE_DB = 50.0

ev, fx = [], []


def E(t, inst, pitch, dur, vel, pan=0.0, gain=1.0, bus=None, **kw):
    if 0 <= t < DUR:
        d = dict(t=t, inst=inst, pitch=pitch, dur=dur, vel=vel, pan=pan, gain=gain)
        d.update(kw)
        (ev if bus is None else bus).append(d)


# ---------------------------------------------------------------- intro (0 … song_in)
song_in, song_out, fade0, end = C['song_in'], C['song_out'], C['song_fade'], C['end_card']
for k, p in enumerate(['E4', 'B4', 'G#4', 'D#5']):
    E(0.05, 'vibraphone_bowed', p, song_in - .3, .45, -.3 + .2 * k, .45, attack=.4)
E(0.05, 'harp', 'E2', 3.0, .6, 0, .7)
k = 0
while k * BEAT / 2 < song_in - .1:
    t = k * BEAT / 2
    E(t, 'shaker', 'down' if k % 2 == 0 else 'up', None, .15 + .25 * t / song_in, .3, .5)
    k += 1
for t in C['clicks'][:2]:
    for j, p in enumerate(['B6', 'E7']):
        E(t + j * .06, 'glockenspiel', p, .6, .35, .3, .45)
for j in range(8):                                                                   # riser into the song
    E(song_in - 1.6 + j * .2, 'toms', 'high' if j % 2 else 'low', None, .25 + .07 * j, 0, .5)
E(song_in - .9, 'shaker', 'roll', None, .5, 0, .6)

# ---------------------------------------------------------------- foley over the song
allow, alert = C['allow'], C['alert']
for t in C['clicks'][2:]:
    E(t, 'woodblock', 'a', None, .35, .2, .35, bus=fx)
E(allow, 'glockenspiel', 'B6', 1.2, .7, 0, .75, bus=fx)
E(allow, 'hand_chimes', 'E6', 1.5, .5, 0, .6, bus=fx)
E(alert, 'glockenspiel', 'G#6', .6, .55, .2, .6, bus=fx)
E(alert + .14, 'glockenspiel', 'E7', .9, .5, .2, .55, bus=fx)

# ---------------------------------------------------------------- end card: F#m9 under the song's tail, the blip
for j, p in enumerate(['F#3', 'C#4', 'A4', 'E5', 'G#5']):
    E(end + .5, 'vibraphone', p, 6.5, .45, -.4 + .2 * j, .15, release=2.5, bus=fx)
for p in ['F#4', 'A4', 'C#5', 'E5']:
    E(end + .3, 'vibraphone_bowed', p, 6.0, .4, 0, .11, attack=1.5, bus=fx)
E(end + 7.5, 'glockenspiel', 'E7', .4, .4, 0, .5, bus=fx)
E(end + 7.62, 'glockenspiel', 'B6', .4, .3, 0, .4, bus=fx)

n = int((DUR + 1.5) * SR)
fit = lambda x: np.pad(x, ((0, max(0, n - len(x))), (0, 0)))[:n]
intro_mix = fit(S.room(S.render(ev, dur=DUR + 1.5, master=False), size=.3, mix=.12))
fx_mix = fit(S.room(S.render(fx, dur=DUR + 1.5, master=False), size=.3, mix=.12))
tt = np.arange(n) / SR
gate = np.where(tt < song_in - .25, 1.75, 0).astype(np.float32)                    # the intro makes way for the song
fo = (tt >= song_in - .25) & (tt < song_in)
gate[fo] = 1.75 * (1 - (tt[fo] - (song_in - .25)) / .25)
mix = intro_mix * gate[:, None] + fx_mix
mix = mix[:int(DUR * SR)]
fade = int(.8 * SR)
mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
mix = mix / max(np.abs(mix).max(), 1e-6) * .9
out = sys.argv[1] if len(sys.argv) > 1 else 'out/score.wav'
sf.write(out, mix.astype(np.float32), SR)
print('wrote', out, len(ev) + len(fx), 'events')

# ---------------------------------------------------------------- pre-mix with the song
if len(sys.argv) > 2:
    seg = song_out - song_in
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', str(SONG_FIRST_BEAT), '-t', f'{seg:.3f}', '-i', SONG,
                          '-ac', '2', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True).stdout
    song = np.frombuffer(raw, np.float32).reshape(-1, 2).copy()
    st = np.arange(len(song)) / SR
    song *= np.minimum(1, st / .08)[:, None]
    p = np.clip((st - (fade0 - song_in)) / (song_out - fade0), 0, 1)                # equal dB per second
    g = 10 ** (-SONG_FADE_DB * p / 20)
    g[p >= 1] = 0
    song *= g[:, None]
    rms = lambda x: float(np.sqrt(np.mean(x ** 2)) + 1e-9)
    intro_ref = mix[int(1 * SR):int(7.5 * SR)]
    song *= rms(intro_ref) * 1.64 / rms(song[int(1 * SR):int(20 * SR)])            # v6's song-to-intro balance
    pre = mix.copy()
    i = int(song_in * SR)
    pre[i:i + len(song)] += song[:len(pre) - i]
    pre = pre / max(np.abs(pre).max(), 1e-6) * .9
    sf.write(sys.argv[2], pre.astype(np.float32), SR)
    print('wrote', sys.argv[2], f'song {song_in:.2f}–{song_out:.2f} s, fading from {fade0:.2f} s')
print(S.credits(sorted({e['inst'] for e in ev + fx})))
