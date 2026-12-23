class_name Fonts
extends RefCounted
## Fallback fonts for the symbols (✕ → ♂ ⚔ ...) and emoji (🏰 📜 ...) that the
## default font (Open Sans) lacks. Phones and PCs also find them in the system
## fonts, but the web build has none. Built by tools/art/build_fonts.py.

const FILES := ["res://assets/fonts/kingdom_symbols.ttf", "res://assets/fonts/kingdom_emoji.ttf"]


## Adds them as fallbacks of the default font. Call before building the UI.
static func install() -> void:
	var base: Font = ThemeDB.fallback_font
	if base == null:
		return
	var fb: Array[Font] = base.fallbacks
	for p in FILES:
		if not ResourceLoader.exists(p):
			continue
		var f := load(p) as Font
		if f != null and not fb.has(f):
			fb.append(f)
	base.fallbacks = fb
