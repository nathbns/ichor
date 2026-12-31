# Makes the font around the cups out of Familjen Grotesk (SIL Open Font License, see OFL-Familjen.txt):
#   uv run --with fonttools fonts/make_familjen.py FamiljenGrotesk[wght].ttf
# https://github.com/Familjen-Sthlm/Familjen-Grotesk
# Three weights, the Latin alphabet, no hints, and figures as wide as they are drawn.
import pathlib
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

KEEP = "U+0020-017F,U+0192,U+0218-021B,U+02C6-02DD,U+2000-206F,U+20A0-20BF,U+2190-2193"
here = pathlib.Path(__file__).parent
for style, weight in {"Regular": 400, "Medium": 500, "SemiBold": 600}.items():
    font = instantiateVariableFont(TTFont(sys.argv[1]), {"wght": weight}, updateFontNames=False)
    font["name"].setName("Familjen Grotesk " + style, 4, 3, 1, 0x409)
    font["name"].setName("FamiljenGrotesk-" + style, 6, 3, 1, 0x409)
    table = font["GSUB"].table
    figures = {}
    for f in table.FeatureList.FeatureRecord:
        if f.FeatureTag == "pnum":
            for i in f.Feature.LookupListIndex:
                for s in table.LookupList.Lookup[i].SubTable:
                    figures.update(getattr(s, "ExtSubTable", s).mapping)
    for t in font["cmap"].tables:
        for code in t.cmap:
            t.cmap[code] = figures.get(t.cmap[code], t.cmap[code]) if 0x30 <= code <= 0x39 else t.cmap[code]
    out = here / f"FamiljenGrotesk-{style}.ttf"
    font.save(out)
    subset.main([str(out), f"--unicodes={KEEP}", "--layout-features=ccmp,locl,kern,mark,mkmk", "--name-IDs=*", "--notdef-outline", "--no-hinting", f"--output-file={out}"])
    print(out.name, out.stat().st_size)
