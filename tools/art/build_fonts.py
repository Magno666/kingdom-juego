#!/usr/bin/env python3
"""Builds the two small fallback fonts for symbols and emoji that Godot's
default font (Open Sans) lacks. Phones and PCs find them in the system fonts,
but the web build has no system fonts: without these, the ✕ of every window,
the arrows and the emoji in buttons show as empty boxes.

    pip install fonttools
    python3 tools/art/build_fonts.py

Sources (Debian/Ubuntu packages fonts-dejavu-core and fonts-noto-color-emoji):
- DejaVu Sans (Bitstream Vera license + public domain DejaVu changes): the
  subset is renamed "Kingdom Symbols", as that license asks of modified fonts.
- Noto Color Emoji (SIL Open Font License 1.1, no reserved font name).
Only the characters the game's texts use are kept (scan of scripts/ and data/);
run again after adding new symbols to a text.
"""
import re
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/fonts"
DEJAVU = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
EMOJI = "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf"


def used_chars():
    text = ""
    for p in list((ROOT / "scripts").rglob("*.gd")) + list((ROOT / "data").glob("*.json")):
        if p.name == "restore.json":
            continue
        text += p.read_text(encoding="utf-8")
    # Everything outside Latin-1 (Open Sans has Latin-1 and general punctuation).
    return sorted({c for c in text if ord(c) > 0xFF})


def cmap(path):
    return set(TTFont(path, fontNumber=0)["cmap"].getBestCmap())


def make(src, chars, dest, rename=None):
    opts = subset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    font = subset.load_font(src, opts)
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=[ord(c) for c in chars])
    sub.subset(font)
    if rename:
        for rec in font["name"].names:
            if rec.nameID in (1, 3, 4, 6, 16):
                rec.string = rename if rec.nameID != 6 else rename.replace(" ", "")
    subset.save_font(font, str(dest), opts)
    print(dest.relative_to(ROOT), dest.stat().st_size, "bytes:", "".join(chars))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    chars = used_chars()
    dejavu, emoji = cmap(DEJAVU), cmap(EMOJI)
    # Symbols in the plain font when it has them (they take the label colour);
    # the rest (pictures like 🏰) from the emoji font.
    sym = [c for c in chars if ord(c) in dejavu]
    emo = [c for c in chars if ord(c) not in dejavu and ord(c) in emoji]
    emo += [c for c in "\ufe0f\u200d" if ord(c) in emoji and c not in emo]
    missing = [c for c in chars if ord(c) not in dejavu and ord(c) not in emoji]
    if missing:
        print("not in either font:", "".join(missing))
    make(DEJAVU, sym, OUT / "kingdom_symbols.ttf", "Kingdom Symbols")
    make(EMOJI, emo, OUT / "kingdom_emoji.ttf")


main()
