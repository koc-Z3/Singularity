"""Singularity app icon (PLAN.md §43, recoloured §45): a black hole with a lensed ring and the
accretion band across it, in Claude's orange; the notch's pixel mascot sits inside the hole.
`python make_icon.py [A|B]`: A = the mascot stands on the band, B = the band passes in front of it. Writes singularity-icon.svg (with the macOS
squircle) and singularity-mark.svg (the mark alone, transparent)."""
import random
grid = ["..X.....X..","...X...X...","..XXXXXXX..",".XX.XXX.XX.","XXXXXXXXXXX","X.XXXXXXX.X","X.X.....X.X","...XX.XX..."]
def inv(px, color):
    return ''.join(f'<rect x="{c*px}" y="{r*px}" width="{px}" height="{px}" fill="{color}"/>' for r,row in enumerate(grid) for c,ch in enumerate(row) if ch=='X')
DEFS = '''<defs>
<radialGradient id="bg" cx="50%" cy="40%" r="75%"><stop offset="0" stop-color="#111113"/><stop offset="1" stop-color="#111113"/></radialGradient>
<radialGradient id="halo" cx="50%" cy="50%" r="50%"><stop offset=".60" stop-color="#FFF1E6" stop-opacity="0"/><stop offset=".655" stop-color="#FFFFFF"/><stop offset=".70" stop-color="#FFD2B8"/><stop offset=".80" stop-color="#E8865A" stop-opacity=".75"/><stop offset="1" stop-color="#C2552F" stop-opacity="0"/></radialGradient>
<linearGradient id="band" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#E8865A" stop-opacity="0"/><stop offset=".22" stop-color="#E07A4F"/><stop offset=".5" stop-color="#FFFFFF"/><stop offset=".78" stop-color="#E07A4F"/><stop offset="1" stop-color="#E8865A" stop-opacity="0"/></linearGradient>
<radialGradient id="hole" cx="50%" cy="46%" r="50%"><stop offset=".86" stop-color="#000"/><stop offset="1" stop-color="#100806"/></radialGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="16" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<filter id="haze" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="34"/></filter>
<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="12" stdDeviation="16" flood-opacity=".45"/></filter>
<clipPath id="sq"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath>
</defs>'''
random.seed(3)
stars = ''.join(f'<circle cx="{random.randint(130,900)}" cy="{random.randint(130,900)}" r="{random.choice([1.6,2,2.6])}" fill="#fff" opacity="{random.choice([.25,.35,.5])}"/>' for _ in range(26))
import sys
VARIANT = (sys.argv[1] if len(sys.argv) > 1 else 'D').upper()
ORANGE = '#E8865A'
def mascot(cx, cy, px=17):
    w, h = 11 * px, 8 * px
    if VARIANT == 'A':                        # standing on the accretion band
        return f'<g transform="translate({cx - w / 2} {cy - 9 - h})" filter="url(#glow)">{inv(px, ORANGE)}</g>'
    if VARIANT == 'B':                        # pulled in, the band in front
        return f'<g transform="translate({cx} {cy}) rotate(-10) translate({-w / 2} {-h / 2 - 6})" filter="url(#glow)">{inv(px, ORANGE)}</g>'
    return f'<g transform="translate({cx - w / 2} {cy - h / 2})" filter="url(#glow)">{inv(px, ORANGE)}</g>'
def mark(cx=512, cy=566):
    if VARIANT == 'C':                        # the ring's glow only, the mascot in the middle
        return f'''
<circle cx="{cx}" cy="{cy}" r="318" fill="#E8865A" opacity=".10" filter="url(#haze)"/>
<circle cx="{cx}" cy="{cy}" r="292" fill="url(#halo)" filter="url(#glow)"/>
<circle cx="{cx}" cy="{cy}" r="186" fill="url(#hole)"/>
{mascot(cx, cy, 22)}'''
    if VARIANT == 'D':                        # the mascot alone, crisp, no light behind it (owner, 5 Dec 2026)
        px = 44
        w, h = 11 * px, 8 * px
        return f'<g transform="translate({cx - w / 2} {cy - h / 2})">{inv(px, ORANGE)}</g>'
    front = VARIANT == 'B'
    band = f'''<path d="M{cx-372} {cy} Q{cx} {cy+44} {cx+372} {cy} Q{cx} {cy+18} {cx-372} {cy} Z" fill="url(#band)" filter="url(#glow)"/>
<rect x="{cx-360}" y="{cy-7}" width="720" height="14" rx="7" fill="url(#band)"/>'''
    return f'''
<circle cx="{cx}" cy="{cy}" r="318" fill="#E8865A" opacity=".10" filter="url(#haze)"/>
<circle cx="{cx}" cy="{cy}" r="292" fill="url(#halo)" filter="url(#glow)"/>
<ellipse cx="{cx}" cy="{cy}" rx="372" ry="30" fill="url(#band)" opacity=".45" filter="url(#glow)"/>
<circle cx="{cx}" cy="{cy}" r="186" fill="url(#hole)"/>
{mascot(cx, cy) if front else band}
{band if front else mascot(cx, cy)}'''
icon = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{DEFS}
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)" filter="url(#shadow)"/>
<g clip-path="url(#sq)">{stars}{mark(512, 512 if VARIANT in 'CD' else 566)}</g>
<rect x="101" y="101" width="822" height="822" rx="184" fill="none" stroke="#fff" stroke-opacity=".10" stroke-width="2"/>
</svg>'''
open(f'singularity-icon{"" if len(sys.argv) < 3 else sys.argv[2]}.svg','w').write(icon)
open(f'singularity-mark{"" if len(sys.argv) < 3 else sys.argv[2]}.svg','w').write(f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{DEFS}{mark(512,566)}</svg>')
