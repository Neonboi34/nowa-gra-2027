# Variable scale and procedural generation: what works

Lessons for generating any region with the ETS2-style variable scale, plus techniques worth reusing. Read before changing warp scales, road thinning, lots, buildings or roofs.

## Our scales vs ETS2

- Ours (`tools/osm/warp.py`): countryside 1:25, villages 1:16 (only if a village were a warp centre; they are not), towns 1:10, cities 1:5, smooth radial blend between them.
- Euro Truck Simulator 2 (SCS): countryside about 1:19 (UK 1:15); cities 1:3 in newer map areas, older cities reportedly 1:5 (big) and 1:10 (small). ETS2 cities are not complete street grids: they show the main roads, depots and a skyline of facades. They get away with 1:3 because the player never walks the whole city.
- We are a top-down GTA-like game where the player walks and drives every street, so we keep the real street network. That makes the compression bite much harder than in ETS2.

## What compression does (measured 2026-11-29, podlasie_south after the landmark/garden rebuild)

Share of a square window around each centre (chunk layers, buildings counted by centroid):

| Place (scale) | Roads | Sidewalks | Buildings | Buildings / ha |
|---|---|---|---|---|
| Białystok core 320 m (1:5) | 24% | 20% | 17% | 12.8 |
| Bielsk Podlaski 300 m (1:10) | 33% | 22% | 7% | 7.6 |
| Hajnówka 300 m (1:10) | 25% | 16% | 7% | 5.8 |
| Zabłudów 220 m (1:10) | 21% | 13% | 6% | 7.0 |
| Michałowo 200 m (1:10) | 33% | 19% | 2% | 2.0 |

Rules of thumb for real places: roads take roughly 15-25% of a town centre, building coverage is about 40-60% in kamienica cores and 15-25% in single-family areas. Ours is inverted: paved area 34-55%, buildings 2-17%. The orthophoto pairs (`audit-podlasie-south.md`) show the same thing: real towns are dense rows of houses along every street, ours are roads with a few houses.

Why: positions shrink 5-10x but road widths, sidewalks (and buildings, partly) keep real size. A real 100 m block becomes 10-20 m, which is less than the two sidewalks plus one building depth. The rest of the block is grey yard.

### Real vs game buildings (GUGiK LoD1 vs chunk buildings, same zones)

| Zone | Real n (>= 25 m2) | Real area med / p90 | Real h med / p90, >15 m | Game n | Game area med / p90 | Game h med / p90, >15 m |
|---|---|---|---|---|---|---|
| Białystok core (1.5 km real / 300 m game) | 3345 | 182 / 787 m2 | 7.6 / 17.3 m, 22% | 424 | 110 / 220 m2 | 12.0 / 18.1 m, 30% |
| Białystok 1.5-6 km | 34451 | 100 / 316 | 6.8 / 10.8, 4% | 1580 | 91 / 319 | 8.0 / 16.2, 15% |
| Town centres, 4 towns (1 km real / 100 m game) | 6886 | 85 / 228 | 5.0 / 9.2, 2% | 81 | 73 / 204 | 5.9 / 12.5, 5% |
| Countryside | 96951 | 93 / 189 | 4.8 / 6.9, 0.1% | 6746 | 75 / 152 | 6.4 / 8.8, 2.4% |

What it means:
- Buildings per km2 in towns are about the same as real (~650 vs ~550 per km2) and of similar size. The towns look empty because the street network is ~10x denser per km2 than real: positions shrink 10x, street widths do not. Fix the streets (pruning), not the house count.
- Game heights run taller than real (median +1-4 m, more >15 m buildings) because filler picks kamienice and bloki where real centres also have one-storey houses, outbuildings and garages. Real Podlasie towns are low: median 5 m, 2% above 15 m.
- Countryside game buildings are taller (6.4 vs 4.8 m median) and include bloki, kamienice and shops far from towns; real countryside is almost all 1-storey houses and barns.

## Rules for scaling (keep / compress)

- Keep real size: vehicles, people, doors, windows, storey heights, lane widths, kerbs, props, trees, hedges.
- Compress: distances between things, block sizes, field sizes, river lengths.
- In between: building footprints. City buildings end up at about 0.5x linear (kamienica median 96 m2 in game vs ~350 m2 real). Landmarks use k >= 0.25 plus a minimum wing thickness of 7 m (`plan_landmarks`), with real body height capped by footprint.
- Never keep the real height on a strongly shrunk footprint without capping it: that is how the windowless 17.7 m "blocks" happened.

### Block sizes and a pruning prototype (roads.json, 2026-11-29)

Blocks = polygonized street centrelines in a window around each centre; width = diameter of the largest inscribed circle, centreline to centreline (a residential street plus two sidewalks eats ~13 m of that).

| Place | Street density | Block width p25 / med / p75 | Blocks < 45 m | After greedy pruning: removed length | Width p25 / med / p75 after |
|---|---|---|---|---|---|
| Bielsk Podlaski (440 m window) | 46 km/km2 | 14 / 25 / 38 m | 85% | 9% (45 of 332 edges) | 37 / 47 / 58 m |
| Hajnówka (440 m) | 34 | 12 / 21 / 28 | 94% | 9% (40 of 232) | 22 / 45 / 67 |
| Zabłudów (320 m) | 26 | 13 / 22 / 30 | 100% | 7% (11 of 83) | 26 / 30 / 48 |
| Białystok core (600 m, target 40 m) | 35 | 22 / 32 / 46 | 70% | 4% (29 of 443) | 22 / 48 / 68 |

Real towns have roughly 10-20 km of street per km2 (rule). Greedy prototype: repeatedly take the narrowest block under the target, remove its shortest minor edge (residential / service / unclassified / living_street) whose removal keeps both end nodes connected and does not increase the number of graph components; stop when no block is under target or no edge qualifies. Removing only 4-9% of street length (the short links that cut blocks into slivers) doubles the median block width. What stays dense: through roads (tertiary and up, never removed) and dead-end streets (they do not bound blocks). For production in `build_region.py`: run after graph hygiene and before lots; also keep edges used by bus routes, edges to landmarks and to the only access of any OSM building cluster, bridges; rebuild walks after. Measure and simulate with `tools/.venv/Scripts/python.exe -I tools/osm/block_metrics.py <region_dir> "Bielsk Podlaski:220" "Zabłudów:160" --prune 45`.

## Recommended next steps (not done yet; owner decision where marked)

1. **Street pruning by scale.** Done 2026-12-01: `tools/osm/cityprune.py` (rules in `docs/claude-notes.md`, "City pruning"). Measured in 300 m windows (`block_metrics.py --cover`), old -> new full build: Bielsk Podlaski roads 31 -> 23 %, sidewalks 20 -> 16 %, buildings 8 -> 15 %, street density 53 -> 37 km/km2; Hajnówka roads 25 -> 21 %, buildings 7 -> 10 %; Zabłudów buildings 6 -> 9 %. Paved share in town centres is still ~35-40 % (main roads stay, sidewalks keep full width), so step 2 is the next lever.
2. **Sidewalk width by scale.** Sidewalks are 13-22% of the area. In 1:10 towns use the narrow real minimum on residential streets (or a verge without pavement, which is what Podlasie towns really have), keep full sidewalks only on main streets.
3. **Frontage fill.** Partly done 2026-12-01 (`--cityfill`): denser house rows, attached rows in town cores, a street-first gap filler, backyard sheds and green gardens (claude-notes "City fill"). Still open: town centres stay airy around landmarks (6 m clearance) and commercial lots keep sparse shops; real market squares other than Rynek Kościuszki are not protected as plazas yet.
4. **City scale (owner decision).** Białystok core at 1:5 reads as sparse; 1:3-1:4 for the core like newer ETS2 cities would give room for real perimeter blocks, at the cost of a bigger map and a warp rebuild.
5. **Fields.** Real strip fields 20-60 m wide become 1-2 m at 1:25. Aggregate into strips at least 8-12 m wide in game, alternating crop colours along the real strip direction (OSM farmland polygons, BDOT10k PT classes).

## Techniques worth reusing

- **Roofs on any footprint**: straight skeleton gives hip roofs for L/U/complex shapes. Python: `bpypolyskel` (built for hipped roofs, cleans the skeleton, needs `mathutils`), `polyskel` / `shapely-polyskel` / `ladybug-geometry-polyskel` (dated algorithm, known failures on some inputs). Gable roofs: skeleton with end faces turned vertical (Laycock and Day). The game currently uses an inset "mansard" (`Geometry2D.offset_polygon`) for non-rectangles: robust and cheap; a generator-side skeleton would give true hip roofs.
- **Facades**: split grammars (CGA shape, Müller et al. 2006): building -> floors -> bays -> window or wall. Ours is shader-side (walls.gdshader reads kind and style from UV2); keep adding rules there (bay rhythm per kind, shopfronts on the street side only, entrances facing the street) instead of geometry.
- **Lots**: OBB recursive split and straight-skeleton strips (Vanegas et al. 2012, "Procedural generation of parcels in urban modeling") give believable plot shapes; ours = urban minus road buffer cut into cells plus ray-measured frontage. Strips perpendicular to the street are the Polish pattern for both villages and towns.
- **Scatter**: Poisson-disk with per-class minimum distances; real positions first (OSM trees, GUGiK tree models), random fill second; `clean_items` last.
- **Detail rules**: benches along park paths, bins next to benches, lamps every N m along paths and streets, carpet beaters and sandpits in bloki yards, garages in rows behind bloki, crosses at village entrances, shrines at junctions.
- **Landmarks first**: reserve real important places before filler (claude-notes rule), with grown wings, towers from LoD1 max, garden features as blockers.
- **Validation loop**: dev bbox build (~8-12 min) -> `preview.py` -> orthophoto pair at the same place (`fetch_refs.py --latlon .. --ortho ..`) -> `map_metrics.py` -> coverage table above. Only then a full build (~35 min + terrain 3 min for podlasie_south).
