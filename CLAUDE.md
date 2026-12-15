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
Open-world RPG with top-down and isometric views (both in game, switched as needed): choices, dialogue and reactivity in the spirit of Fallout: New Vegas, driving and sandbox in the spirit of the first GTA games. Commercial release planned; quality over speed. Full concept (owner notes 2026-12-15, proposals awaiting approval, open questions): `docs/design/concept.md`.

- Premise (changed 2026-11-30): one large Poland in 2027, in a world similar to ours but with a different history and geography. The old idea of several parallel Polands (one per act) is dropped.
- Story frame (owner, 2026-12-15): a premade protagonist (not designed yet) comes into this world from ours, shortly after the EU won a war with Russia in 2027, and has about 2 in-game years to change the fate of Eastern Europe before the Russian rematch. Many endings tailored to the player, more than New Vegas; the player makes moral choices, never balances a front line like a general, and the war's outcome follows from their consequences. The calendar moves only with the player's actions and decisions, never with exploration. Companions like New Vegas. Nothing is won or lost before the big battle, which is always the finale (maybe an easter-egg ending); play after the ending is undecided. Factions: main = EU, Polish political factions, Russia; many smaller mostly regional ones (Dejvonia = fictional estate gang, the Homeless, Police, the Chinese, more to come).
- Quests (owner, 2026-12-15): main quests are open, no yellow-paint path and no exact map marker; info is given orally, the player notes it and finds the place by studying the map; any approach (gameplay creativity, dialogue, even siding with the target) has consequences for the region, relations and the ending.
- Extent: today's Poland plus Lviv, Grodno, Kaliningrad (Królewiec), regions of Czechoslovakia and Polabia (Mecklenburg, Brandenburg, Berlin, Saxony, Saxony-Anhalt right of the Elbe, Wagria and Lauenburg with Lübeck). Added 2026-12-09: Lithuania, Belarus and parts of Ukraine (central and north Ukraine, incl. the Sumy region, removed on purpose) plus Belgorod and Rostov, mostly as archipelagos; no island joins another except as on the act map. Owner's sketches: `docs/design/world-map-sketch.png` (grey lines = Vistula with tributaries) and `docs/design/world-map-2026-12.png` (current, colour = act).
- Layout (owner, 2026-11-30): a sea strait along the Toruń-Eberswalde ice-marginal valley cuts off a north-west island (Mecklenburg, Wagria, Szczecin, Koszalin, the whole Tricity). Islets in the strait, west to east: Berlin, Gorzów Wielkopolski, Bydgoszcz, Grudziądz/Kwidzyn. Tooling and data: `tools/world/` (see `docs/claude-notes.md`).
- Geography (option A, decided 2026-11-30): real OSM/GUGiK data stays the source of places, roads and terrain, deformed by a control-point world warp into the sketch's shape; coasts and straits come from the sketch. Not built yet; it moves world coordinates, so existing regions get rebuilt.
- Fidelity (owner rule, 2026-11-30, important): real data is the starting point, not a constraint. Bend real geography, roads, paths, water, fields and buildings whenever the faithful result looks bad at game scale or something nicer or more playable is possible; famous places must stay recognisable. Explicit owner decisions (scale, world layout, act borders) still hold, and the world's history is still not to be invented.
- Structure: the story is split into acts and chapters on that one map, and acts unlock regions. Owner's act map: `docs/design/world-acts.png`, with colours in `tools/world/world_layout.json` `acts`. Act 1 is Podlasie-Mazury (owner, 2026-12-15: Florida vibe, hovercraft over swamps, mega-city Białystok, frozen Suwałki, Orthodox Hajnówka); the order of the rest is not decided. Latvia and Estonia: decided later, not on the act map.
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
- Beyond the story frame above, this world's history is not defined: ask the owner, do not invent it.
- Variable map scale (decided 2026-11-25, like Euro Truck Simulator 2): countryside 1:25, cities ~1:5 and towns ~1:10 with real OSM street layout, joined by a smooth radial warp so roads stay connected. Uniform 1:25 made cities unplayable (Bialystok shrank to 480 m).
- Pillars: exploring this Eastern Europe; very deep dialogue, choices, random events and changing history; fun vehicle driving with interesting physics; interaction with the environment; advanced shooting that is never required (the game can be finished without killing, plus a gore setting); reactive, alive animation.
- Travel: private vehicles, public transport (buses), realistic rail connections.
- Tone (owner, 2026-12-15): GTA-style absurdity on the surface, a fairly deep and moving story underneath; shows Eastern Europe from its less mainstream side. The world is modelled on real geography and urbanism but more caricatured, blunt and crazy than reality. Every region, city and sub-region has its own theme (Radom = gambling city like Vegas, Wrocław = steampunk in endless autumn with airships, Warsaw = cyberpunk, Hajnówka = Orthodox theocracy with horror, more in `concept.md`).
- The user and their team do the art. For now the code-drawn look stays, to be given a more unique feel (an ink-drawn style may be tried). Readability is a hard requirement: characters must never turn into blobs, which the current pixel effect causes.

## Collaboration
- New collaborator or first session on a new machine: read `docs/ONBOARDING.md` first (setup, work done, open tasks, workflow).
- Shared project knowledge for every collaborator's Claude: `docs/claude-notes.md`. Read it before working on the map pipeline, engine build or gameplay ports; add new lessons there, not only to local memory.
- Private GitHub remote `origin`. Pull before starting; work on a feature branch and merge via PR into `main`.
