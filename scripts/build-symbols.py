"""Regenera los símbolos web. El archivo resultante se incluye en Git.

python3 -m pip install 'fonttools[woff]==4.61.1'
npm install --prefix node_modules/.cache/focus-font --ignore-scripts material-symbols@0.51.0
python3 scripts/build-symbols.py node_modules/.cache/focus-font/node_modules/material-symbols
"""
import re
import string
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont


ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "public/fonts"
FILENAME = "material-symbols-outlined.woff2"


def symbols():
    # Incluye literales JSX y cadenas de mapas, formularios y respuestas de la API.
    literal = re.compile(r"""(?:["'`]|>)\s*([a-z0-9_]+)\s*(?:["'`]|<)""")
    names = {"event", "directions_run", "directions_bike", "pool", "hiking", "sports"}
    for folder in ("src", "api"):
        for path in (ROOT / folder).rglob("*.js*"):
            if path.suffix in {".js", ".jsx"}:
                names.update(literal.findall(path.read_text(encoding="utf-8")))
    return names


def build(package):
    font = TTFont(package / FILENAME, recalcTimestamp=False)
    keep = symbols()
    alphabet = string.ascii_letters + string.digits + "_ "
    cmap = font.getBestCmap()
    letters = {cmap[ord(c)]: c.lower() for c in alphabet}
    included = set()
    # Las ligaduras comparten las mismas letras. Recortar solo por Unicode
    # conservaría toda la fuente. Los iconos de calendarios antiguos ajenos
    # al catálogo actual reciben el símbolo de evento en vez de texto crudo.
    for lookup in font["GSUB"].table.LookupList.Lookup:
        for table in lookup.SubTable:
            sub = getattr(table, "ExtSubTable", table)
            for first, ligatures in getattr(sub, "ligatures", {}).items():
                for ligature in ligatures:
                    name = "".join(letters[g] for g in [first, *ligature.Component])
                    if name in keep or name.startswith("sports_"):
                        included.add(name)
                    else:
                        ligature.LigGlyph = "event"
    if not {"event", "wb_sunny", "checklist", "calendar_month", "settings"} <= included:
        raise ValueError("Faltan símbolos de navegación en el subconjunto")
    options = subset.Options()
    options.layout_features = ["*"]
    builder = subset.Subsetter(options)
    builder.populate(text=alphabet)
    builder.subset(font)
    # Focus solo varía el relleno y el peso.
    instantiateVariableFont(font, {"opsz": 24, "GRAD": 0}, inplace=True)
    DEST.mkdir(exist_ok=True)
    font.save(DEST / FILENAME)
    notice = (
        "Material Symbols Outlined (material-symbols 0.51.0)\n"
        "Copyright 2026 Google LLC. All Rights Reserved.\n"
        "Subset for Focus with fixed optical size and grade, and a generic event fallback.\n\n"
    )
    (DEST / "LICENSE.txt").write_text(notice + (package / "LICENSE").read_text(encoding="utf-8"), encoding="utf-8")
    print(f"{len(included)} símbolos · {(DEST / FILENAME).stat().st_size} bytes")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
