# Draws the logo, brand/icon.svg: a vial in characters, each an outline of OpenMono.
#   uv run --with fonttools brand/logo.py
import pathlib
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

here = pathlib.Path(__file__).parent
font = TTFont(here.parent / "fonts/OpenMono-SemiCondensedExtraBold.ttf")
glyphs, cmap, upm = font.getGlyphSet(), font.getBestCmap(), font["head"].unitsPerEm

# What is drawn, and what each character is made of.
ART = [
    ("   #%###   ", "   rsrrr   "),
    ("  (#%@%#)  ", "  srswsrs  "),
    ("   |   |   ", "   e   e   "),
    (" .:'   ':. ", " eee   eee "),
    ("|         |", "e         e"),
    ("|         |", "e         e"),
    ("|~~~~~~~~~|", "effffffffFe"),
    ("|#%@%##%#%|", "emttmmdmmde"),
    ("|%#@o##%##|", "ettmfmmdmme"),
    ("|#%@%#%##%|", "emttmmmdmde"),
    ("\\#%##%#%##/", "emttmmmmdme"),
]
COLOURS = {"r": "#7d8a88", "s": "#b4c0be", "w": "#ffffff", "e": "#e9f0ee", "f": "#d6ffc4", "F": "#d6ffc4", "t": "#8dfb5f", "m": "#5fe236", "d": "#3fb31f"}
SIZE, TILE = 68, "#0c1211"
ACROSS, DOWN = SIZE * 0.6, SIZE * 0.98
WIDE, HIGH = len(ART[0][0]), len(ART)
LEFT, TOP = (1024 - ACROSS * WIDE) / 2, (1024 - DOWN * HIGH) / 2 - 6

defs, body = {}, []
for y, (marks, made) in enumerate(ART):
    for x, (c, m) in enumerate(zip(marks, made)):
        if c == " ":
            continue
        name = cmap[ord(c)]
        if name not in defs:
            pen = SVGPathPen(glyphs, ntos=lambda v: ("%.1f" % v).rstrip("0").rstrip("."))
            k = SIZE / upm
            glyphs[name].draw(TransformPen(pen, (k, 0, 0, -k, (0.6 * upm - glyphs[name].width) / 2 * k, 0)))
            defs[name] = f'<path id="{name}" d="{pen.getCommands()}"/>'
        body.append(f'<use href="#{name}" x="{LEFT + x * ACROSS:.1f}" y="{TOP + y * DOWN + SIZE * 0.78:.1f}" fill="{COLOURS[m]}"/>')

# The light that comes through the liquid, behind its characters.
x0, x1 = LEFT + ACROSS * 0.62, LEFT + ACROSS * (WIDE - 0.62)
y0, y1, r = TOP + DOWN * 6.45, TOP + DOWN * 11.02, 44
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
<defs>{"".join(defs.values())}</defs>
<rect x="100" y="100" width="824" height="824" rx="186" fill="{TILE}"/>
<rect x="103" y="103" width="818" height="818" rx="183" fill="none" stroke="#fff" stroke-opacity=".12" stroke-width="6"/>
<path d="M{x0:.1f} {y0:.1f}H{x1:.1f}V{y1 - r:.1f}a{r} {r} 0 0 1-{r} {r}H{x0 + r:.1f}a{r} {r} 0 0 1-{r}-{r}Z" fill="#1f6b10"/>
{"".join(body)}
</svg>
'''
(here / "icon.svg").write_text(svg)
print(len(svg))
