# Project notes for Claude sessions

Shared knowledge for every collaborator's Claude. Keep it up to date when a lesson is learned; local per-user memory does not travel with the repo.

## Working together
- Remote: private GitHub repo. `git pull` before starting, work on a feature branch, open a PR into `main`.
- Do not commit `tools/.venv/`, `tools/osm/cache/`, `game/.godot/`, `export/`.
- Paths in CLAUDE.md (`E:\Godot_double\...`) are the owner's machine. Other machines need their own double-precision Godot 4.7.2 build (recipe below) and should adjust the path locally.

## Godot double-precision build
- Build dir on the owner's machine `E:\godot-build`: source `godot-4.7.2-stable`, toolchain `llvm-mingw-20261117-ucrt-x86_64`, SCons in a venv. MSVC was not usable there.
- Command (Bash, TEMP/TMP inside the build dir): `scons platform=windows target=editor precision=double use_mingw=yes use_llvm=yes mingw_prefix="<llvm-mingw dir>" d3d12=no accesskit=no -j11` (~13 min clean).
- Patch: `thirdparty/xatlas/xatlas.cpp` needs `#include <stdlib.h>` (new libc++ no longer pulls realloc/free/qsort).
- Export templates (`target=template_release` / `template_debug`, same flags) are not built yet; a double project needs double templates to export.
- Verification is headless: `--headless --path game --import`, then `--check-only --script res://...`. The editor LSP (port 6005) only gives diagnostics while the editor has the project open.

## Export data files
- Chunks are `game/data/worlds/<world>/<region>/chunks/c_X_Z.json.gz` (gzip, read with decompress_dynamic GZIP); region.json and roads.json are plain JSON; terrain heights are raw float32 `height.bin`.
- No export preset yet. When creating one, add `*.json, *.json.gz, *.bin` to "Filters to export non-resource files", or they are silently left out of the .pck.

## Map pipeline (tools/osm)
- Podlasie is built in pieces: `extract_pbf.py` (whole voivodeship -> cache/voiv) -> `clip_src.py --bbox` (keeps every city/town place node so all pieces share one warp) -> `build_region.py --bbox` -> `build_terrain.py`.
- `podlasie_south` (bbox 52.70,22.93,53.24,23.72: Bialystok, Zabludow, Michalowo, Bielsk Podlaski, Hajnowka): 38 km2, 642 chunks, ~25 min + terrain ~3 min. main.gd and smoke tests load it. The old `podlasie` slice uses a different warp and is not compatible. Joining pieces into one streamed world is not done yet. Keep pieces ~40 km2; the full province build stalls.
- `build_region.py` rewrites region.json without the `terrain` key: always rerun `build_terrain.py` after it.
- Before restarting a long build, grep the whole pipeline for the same slow pattern and fix all of it first (e.g. prepared `contains_xy`/`.contains(Point)` on huge multipolygons; use STRtree indexes). Check `tools/osm/preview.py` PNG renders before loading in game.
- Iteration flags: `--bus-only` (~1 min), `--walk-stage` / `--walk-only` (~35 s), `--stage-cache`. Full rebuild needs `--buildings --signals --stage-cache`.

### Generator lessons
- Road thinning tests 4 m pieces and only counts a conflict when the piece projects inside an accepted segment, otherwise roads come out dashed.
- Graph is built geometrically (unary_union noding + snapping dangling ends), not from OSM node ids.
- Residential landuse stops short of main roads: urban mask = closing buffer(+9)/(-4), plus a circle only for place=city.
- Buildings come from lots = urban minus road buffer, cut into cells. Walkways are cut by building footprints after building generation.
- Bus stops: one per ~150 m of route. `bus_path` carries heading across edges < 10 m and bans turns > 1.9 rad.
- Main-road classes are forced two-way (roundabouts and links stay one-way), otherwise one-way traps appear.
- Graph hygiene: merge nodes < 1.5 m apart, drop duplicate parallel edges, prune stubs < max(18 m, 3w), dissolve degree-2 chains.
- `smooth_network`: Taubin smoothing (lam 0.5 / mu -0.53, 24 passes), only deg!=2 nodes fixed. Urban parallel-road gap 4.0 m.
- Roundabouts are rebuilt at a fixed radius (9.5-15 m) as one-way CCW rings with `rb:1` edges.
- `clean_items` drops trees/props on the road area and must stay the last step. Decor is not fed to the tree-vs-prop STRtree.
- `triangulate` drops polygons < 0.3 m2. Every ground layer goes through `surface.gdshader` (forces an up normal; otherwise black).
- Shapely: always `prepare()` big geometries, never buffer them inside loops.

### Walk network
- `tools/osm/walk_graph.py` builds `walks.json.gz`: curb lines inside the sidewalk band, crossings at junction arms, mid-edge crossings, OSM `footway=crossing`. Water gaps up to 40 m are bridged with sidewalk decks. Trunk roads are crossed only at signals, roundabouts and OSM crossings.
- Trap: shapely overlay of huge curb rings with the band never finishes; use segmentize + vectorised `contains_xy`.
- In game `PedNetwork` (city/ped_network.gd) runs A*; goals must be in the same component.

### Terrain
- DEM: AWS Terrain Tiles terrarium z12, cached in tools/osm/cache/dem. Defaults: vertical x0.3, game blur 14 m, slope cap 7%, road grade 5%.
- The inverse warp needs Newton iteration (fixed-point does not converge for ~1/3 of points).
- In Godot use the static `Terrain` helpers (`Terrain.at/at2/place`) for any world placement; never spawn at y=0.

## Gameplay port from GTA58
- Combat, police, pickups and save were ported from the owner's earlier Rust game. Conversion: GTA58 pixels / 20 = game metres. Damage, HP (civ 40, player 100), fire rates, armor (85% blocked), fees (wasted 8%, busted 12% + half ammo), wanted decay kept 1:1.
- `take_damage(amount, info)` is duck-typed on Player, Pedestrian, Fighter, Vehicle.
- Still missing: jobs (taxi etc.), phone, radio, helicopter/tank at 5 stars, nemesis captains, director difficulty, cover-finding AI.

## Traffic
- `game/tests/smoke_traffic.gd` measures cars, impacts, red runs, stuck cars and physics ms. Keys: avoid dead-end lanes, stop lines before the whole junction cluster, "don't block the box", incremental path projection.
