# Makes the fonts of Ichor out of OpenMono 1.002 by Anomaly (SIL Open Font License, see OFL.txt):
#   uv run --with fonttools --with brotli fonts/make.py FOLDER_OF_THE_TTF_FILES
# https://github.com/anomalyco/openmono/releases/tag/v1.002
# Only the Latin alphabet is kept, no hints, which macOS does not read, and no ligatures: "###" and "---"
# have to stay as they are drawn. The space that never breaks is half as wide: in French it stands
# before "%", "$" and ":".
import copy
import pathlib
import sys
from fontTools import subset
from fontTools.ttLib import TTFont

# The panel, then the number in the icon.
STYLES = ["Regular", "SemiCondensed", "SemiCondensedMedium", "SemiCondensedSemiBold", "SemiCondensedExtraBold", "UltraCondensedBold"]
KEEP = "U+0020-017F,U+0192,U+0218-021B,U+02C6-02DD,U+2000-206F,U+20A0-20BF,U+2190-2193,U+21E7,U+2303,U+2318,U+2325"
here = pathlib.Path(__file__).parent
for style in STYLES:
    out = here / f"OpenMono-{style}.ttf"
    subset.main([str(pathlib.Path(sys.argv[1]) / out.name), f"--unicodes={KEEP}", "--layout-features=ccmp,locl,mark,mkmk", "--name-IDs=*", "--notdef-outline", "--no-hinting", "--desubroutinize", f"--output-file={out}"])
    font = TTFont(out)
    space = font.getBestCmap()[0x20]
    font["glyf"]["narrow"] = copy.deepcopy(font["glyf"][space])
    font["hmtx"]["narrow"] = (font["hmtx"][space][0] // 2, 0)
    for table in font["cmap"].tables:
        if 0xA0 in table.cmap:
            table.cmap[0xA0] = "narrow"
    font.save(out)
    print(out.name, out.stat().st_size)

# The same for the site, lighter: what French and English need, and the letters of its title.
SITE = "U+0020-007E,U+00A0-00FF,U+0152,U+0153,U+2013,U+2014,U+2019,U+2026,U+20AC,U+2191"
web = here.parent / "docs/fonts"
web.mkdir(parents=True, exist_ok=True)
for style in STYLES + ["ExtraCondensedBlack"]:
    source = here / f"OpenMono-{style}.ttf"
    out = web / f"OpenMono-{style}.woff2"
    subset.main([str(source if source.exists() else pathlib.Path(sys.argv[1]) / source.name), f"--unicodes={SITE}", "--layout-features=ccmp,locl,mark,mkmk", "--name-IDs=*", "--flavor=woff2", f"--output-file={out}"])
    print(out.name, out.stat().st_size)
