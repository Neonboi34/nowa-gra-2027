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

- Premise (changed 2026-11-30): one large Poland in 2027, in a world similar to ours but with a different history and geography. The old idea of several parallel Polands (one per act) is dropped.
- Extent: today's Poland plus Lviv, Grodno, Kaliningrad (Królewiec), regions of Czechoslovakia and Polabia (Mecklenburg, Brandenburg, Berlin, Saxony, Saxony-Anhalt right of the Elbe, Wagria and Lauenburg with Lübeck). Added 2026-12-09: Lithuania, Belarus and parts of Ukraine (central and north Ukraine, incl. the Sumy region, removed on purpose) plus Belgorod and Rostov, mostly as archipelagos; no island joins another except as on the act map. Owner's sketches: `docs/design/world-map-sketch.png` (grey lines = Vistula with tributaries) and `docs/design/world-map-2026-12.png` (current, colour = act).
- Layout (owner, 2026-11-30): a sea strait along the Toruń-Eberswalde ice-marginal valley cuts off a north-west island (Mecklenburg, Wagria, Szczecin, Koszalin, the whole Tricity). Islets in the strait, west to east: Berlin, Gorzów Wielkopolski, Bydgoszcz, Grudziądz/Kwidzyn. Tooling and data: `tools/world/` (see `docs/claude-notes.md`).
- Geography (option A, decided 2026-11-30): real OSM/GUGiK data stays the source of places, roads and terrain, deformed by a control-point world warp into the sketch's shape; coasts and straits come from the sketch. Not built yet; it moves world coordinates, so existing regions get rebuilt.
- Fidelity (owner rule, 2026-11-30, important): real data is the starting point, not a constraint. Bend real geography, roads, paths, water, fields and buildings whenever the faithful result looks bad at game scale or something nicer or more playable is possible; famous places must stay recognisable. Explicit owner decisions (scale, world layout, act borders) still hold, and the world's history is still not to be invented.
- Structure: the story is split into acts and chapters on that one map, and acts unlock regions. Owner's act map: `docs/design/world-acts.png`, with colours in `tools/world/world_layout.json` `acts`. The order of the acts is not decided.
  - Pomorze: the island and the islets.
  - Podlasie-Mazury: north of the lower Vistula and the Bug, including Kaliningrad and the Grodno part of the interwar Białystok voivodeship (not the whole Hrodna oblast).
  - Centrum: between the Oder and the Vistula.
  - Lublin-Lwów: east of the Vistula and south of the Bug, plus the Brest island and the Zakarpattia island.
  - Czechosłowacja-Kraków: Kraków, Slovakia, Moravia, eastern Bohemia, Dresden, Lusatia and mainland Brandenburg.
  - Praga: Prague, Bohemia west of Prague, Chemnitz and Leipzig.
  - Podlasie-Mazury also takes the Lithuanian Suwałki island.
  - Litwa: archipelago of 3 main islands (Klaipėda with its island, main Lithuania with Kaunas, the Vilnius island).
  - Białoruś: archipelago of 5 main islands; the smallest, in the middle, holds Minsk. Grodno and Brest are not in it.
  - Ukraina zachodnia: western Ukraine without Lviv (Volhynia, Stanisławów, Odesa, Mykolaiv, Uman), the Budjak island and the Kyiv island.
  - Ukraina wschodnia: roughly the left bank of the Dnieper without Sumy, Crimea, the Kherson island and the Zaporizhzhia island.
  - Rosja pogranicze: Belgorod and the Rostov region.
- Act borders in Poland, Czechia and Germany are the real rivers (in Belarus and Ukraine the sketch's straits, not rivers): cities on a border river are split between two acts (Warsaw, Frankfurt/Słubice, Wrocław and others on the Oder).
- Ambition: building the map may take a very long time, and the owner accepts that; the world must be rich in many well-known real places.
- This world's history is not defined yet: ask the owner, do not invent it.
- Variable map scale (decided 2026-11-25, like Euro Truck Simulator 2): countryside 1:25, cities ~1:5 and towns ~1:10 with real OSM street layout, joined by a smooth radial warp so roads stay connected. Uniform 1:25 made cities unplayable (Bialystok shrank to 480 m).
- Pillars: exploring this Poland; fun vehicle driving with interesting physics; interaction with the environment; deep combat; dialogue and story systems.
- Travel: private vehicles, public transport (buses), realistic rail connections.
- Tone: immersive, magical and charming feel of Poland in the visuals; dark and depressing story.
- The user and their team do the art.

## Collaboration
- New collaborator or first session on a new machine: read `docs/ONBOARDING.md` first (setup, work done, open tasks, workflow).
- Shared project knowledge for every collaborator's Claude: `docs/claude-notes.md`. Read it before working on the map pipeline, engine build or gameplay ports; add new lessons there, not only to local memory.
- Private GitHub remote `origin`. Pull before starting; work on a feature branch and merge via PR into `main`.
