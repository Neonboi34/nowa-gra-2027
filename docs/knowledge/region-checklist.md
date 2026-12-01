# Checklist: building a new region (or a new piece of one)

Order matters: each step feeds the next. Commands are in README.md and claude-notes.md; this list is about what to check.

## 1. Know the place first

- [ ] Write or extend a region profile (`<voivodeship>.md`, template: `podlaskie.md`): identity, village type, house types and colours, roofs, churches, landscape, signature landmarks.
- [ ] For each signature place: `fetch_refs.py --landmark ..` or `--wikidata ..`; read `sheet.jpg` and `ortho.jpg`. Note facade colour, roof form and colour, towers/domes, what surrounds it (garden, square, churchyard).
- [ ] Orthophoto pairs of 3-5 typical spots (city core, town, village, valley) to know the target density and layout before generating.

## 2. Data

- [ ] PBF extract and clip (`extract_pbf.py`, `clip_src.py --bbox`, keep every city/town place node so pieces share one warp). Keep pieces ~40 km2.
- [ ] Landmarks (`extract_landmarks.py`), villages (`extract_villages.py`), park detail (`extract_parkdetail.py`) for the same bbox.
- [ ] GUGiK LoD1 for every powiat touched (TERYT codes), NMT sheets (`fetch_gugik.py`). Check LoD2 availability for the region (roof shapes) and BDOT10k for land cover gaps.
- [ ] Optional: GTFS feeds of local operators for real bus lines.

## 3. Dev loop (small bboxes, ~8-12 min each)

- [ ] One city-core bbox, one town, one countryside bbox with a village.
- [ ] `preview.py` + orthophoto pair at the same spots; `map_metrics.py`; coverage table (roads / sidewalks / buildings, see scale-and-generation.md).
- [ ] Landmarks: placed/skipped list and reduced-growth log; none on gardens, squares or churchyards of other landmarks; drift ideally under 30 m.
- [ ] Parks and gardens: real paths, trees, beds where OSM has them.
- [ ] Wetlands, fields, forests: right look per subtype (open marsh is not forest).

## 4. Full build

- [ ] Full `build_region.py` with all inputs (`--buildings --signals --lod1 --landmarks --villages --parkdetail --stage-cache`), then always `build_terrain.py` (build_region drops the terrain key).
- [ ] Before restarting a slow or failed build, audit every later stage for the same slow pattern (claude-notes, long-build lesson).
- [ ] Headless: `--import`, `--check-only` for changed scripts, `smoke_traffic.gd` with a few `--bsig` values (look at the METRICS lines, run several).

## 5. Hand-off to the owner

- [ ] Numbered in-game test checklist: what to look at, where (place names), what is expected.
- [ ] Update claude-notes.md (lessons) and the audit file (fixed / still open).
- [ ] Credit line "(c) OpenStreetMap contributors, ODbL" still visible in game/credits.
