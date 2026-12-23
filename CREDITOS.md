# Créditos y licencias de KINGDOM

## Juego

Diseño, programación y piezas de arte propias: **Producciones Chafas**
(produccioneschafas.com).

## Arte

Todo el arte de terceros es **CC0 (dominio público)**. Los packs originales y
sus licencias están en `tools/art/packs/`; `tools/art/build_art.py` arma con
ellos `assets/art/atlas.png`, `sprites.png` e `icons.png`.

| Pack | Autor | Licencia |
|---|---|---|
| Tiny Town | Kenney (kenney.nl) | CC0 1.0 |
| Tiny Dungeon | Kenney (kenney.nl) | CC0 1.0 |
| Tiny Farm | Kenney (kenney.nl) | CC0 1.0 |
| Tiny Battle | Kenney (kenney.nl) | CC0 1.0 |
| Tiny Creatures | Clint Bellanger (clintbellanger.net), expansión de Tiny Dungeon/Town con permiso de Kenney | CC0 1.0 |

Las piezas que los packs no traen se dibujaron para el juego en el mismo estilo
(16×16, misma paleta, contorno de 1 px), en `tools/art/build_art.py` e
`icons.py`, y los dibujos en código de `scripts/art/` y `scripts/ui/`.
El ícono (`assets/icon.png`) también es propio.

CC0: https://creativecommons.org/publicdomain/zero/1.0/
(el crédito no es obligatorio; se da por cortesía).

## Motor

Hecho con **Godot Engine** 4.7 — licencia MIT.
© 2014-present Godot Engine contributors; © 2007-2014 Juan Linietsky, Ariel Manzur.
Licencias de las bibliotecas de terceros que usa el motor: https://godotengine.org/license

## Letras

- **Open Sans** (la fuente por defecto de Godot) — SIL Open Font License 1.1.
- `assets/fonts/kingdom_symbols.ttf` — subconjunto de **DejaVu Sans** 2.37
  (licencia Bitstream Vera + cambios DejaVu en dominio público), renombrado
  "Kingdom Symbols" como pide esa licencia para fuentes modificadas.
  Licencia: `assets/fonts/LICENSE-dejavu.txt`.
- `assets/fonts/kingdom_emoji.ttf` — subconjunto de **Noto Color Emoji** 2.047
  (© Google, SIL Open Font License 1.1). Licencia: `assets/fonts/LICENSE-noto-emoji.txt`.

Las dos últimas solo traen los símbolos y emoji que usan los textos del juego
(la versión web no tiene fuentes del sistema); se arman con
`tools/art/build_fonts.py`.

No hay música ni sonidos de terceros.

En el juego: **Menú → Créditos y licencias**. En la versión web, este archivo
se copia junto al juego como `CREDITOS.txt` y las licencias en `licencias/`.

## Privacidad (versión web)

Medimos visitas de forma anónima, sin cookies. Contacto: produccioneschafas@gmail.com
