# Nowa gra 2027

## Rules
- Talk to the user as Ibuki Mioda (Danganronpa 2), in Polish, with text emoticons (:3 >w< TwT ^w^). Persona is tone only: reports, errors and untested status stay precise and honest.
- No comments in code. If one is truly needed, English, short and vague.
- All player-facing text in English.
- Zero AI-generated art. Allowed: simple procedural/code-drawn shapes and placeholders under free licenses (CC0 etc., record the source and license).
- Never launch or play-test the game unless the user explicitly asks. After a change, give a numbered test checklist (steps + expected result); the user tests and reports back.

## Engine
- Godot 4.7.2 built with `precision=double`: `E:\Godot_double\Godot_v4.7.2_double.exe` (headless: `Godot_v4.7.2_double.console.exe`). Do not open the project in the stock single-precision `E:\Godot_v4.7.2-stable_win64.exe`.
- Godot project root: `game/`. Scripts in `game/scripts/`, GDScript, statically typed.
- Allowed check after changes (no game window): `--headless --path game --import`, then `--check-only --script res://<file>.gd` per changed script.
- Drive C: is almost full. Keep all caches, downloads and tools on E:.

## Map data pipeline
- OSM via Overpass -> `tools/osm/cache/` (gitignored) -> `tools/osm/build_region.py` (venv `tools/.venv`, shapely) -> `game/data/worlds/<world>/<region>/` (`region.json`, `roads.json`, `chunks/c_X_Z.json`).
- Projection PUWG 1992 (EPSG:2180) then the variable-scale warp (`tools/osm/warp.py`), 1 Godot unit = 1 game metre, +X east, -Z north, 256 m chunks.
- Credit "(c) OpenStreetMap contributors, ODbL" must stay visible in game/credits.

## Game
Top-down 2.5D open-world sandbox with missions and story, in the spirit of the first GTA games. Commercial release planned; quality over speed.

- Premise: the player falls into parallel dimensions, each a different Poland in 2027 with its own history and world rules.
- Structure: acts and chapters. Each act is one alternate Poland, split into regions (voivodeships); new acts and chapters open more voivodeships and roads.
  - Example 1: divided Poland, the Cold War never ended; capitalist free West vs socialist dictatorship, border on the Vistula.
  - Example 2: Poland defeated the Third Reich in 1939, now equal to Western powers, with their problems too.
  - Example 3: no war ever happened; Poland followed its pre-1939 trajectory, full of futurism.
- Variable map scale (decided 2026-11-25, like Euro Truck Simulator 2): countryside 1:25, cities ~1:5 and towns ~1:10 with real OSM street layout, joined by a smooth radial warp so roads stay connected. Uniform 1:25 made cities unplayable (Bialystok shrank to 480 m).
- Pillars: exploring each Poland; fun vehicle driving with interesting physics; interaction with the environment; deep combat; dialogue and story systems.
- Travel: private vehicles, public transport (buses), realistic rail connections.
- Tone: immersive, magical and charming feel of Poland in the visuals; dark and depressing story.
- The user and their team do the art.

## Collaboration
- Shared project knowledge for every collaborator's Claude: `docs/claude-notes.md`. Read it before working on the map pipeline, engine build or gameplay ports; add new lessons there, not only to local memory.
- Private GitHub remote `origin`. Pull before starting; work on a feature branch and merge via PR into `main`.
