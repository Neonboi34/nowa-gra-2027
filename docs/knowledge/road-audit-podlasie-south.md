# Podlasie South road audit

The current export has **318.401 km of playable road**. The first targets are compressed junction geometry and roads that duplicate nearby connections. The audit found **389 sharp kinks, 137 tiny loops, 337 links under 8 m between junctions, and 37 sustained parallel edge pairs**. Roundabout crowding is more common than exact exit duplication under the routing test. There are **20 close exit pairs across 17 roundabouts** and **3 pairs with identical reachable node sets**.

## Run

From the repository root in PowerShell.

```powershell
tools/.venv/Scripts/python.exe -B tools/osm/road_audit.py game/data/worlds/normal/podlasie_south --png --json tools/osm/cache/road_audit/podlasie_south.json
```

The measured run took **16.15 s** with JSON and PNG enabled. The JSON contains finding coordinates, edge or node IDs where applicable, counts, and summary statistics. The six PNGs are in `tools/osm/cache/road_audit/podlasie_south/`. The overview is 1012 × 1252 px and the five crops are 680 × 832 px each. North is up. Omit either output flag for a quicker console run. Use `--exit-gap N` to change the 10 m roundabout spacing threshold.

## Counts and likely generator stages

The exported graph has 4,685 edges and 6,304 node records. The degree histogram uses the 4,664 edges intersecting the playable polygon along a positive length and their 3,857 incident nodes.

| Check | Result | Likely generator stage or interpretation |
|---|---:|---|
| Short stubs / long dead ends / major dead ends | 2 / 193 / 2 | [`select_roads`](../../tools/osm/build_region.py#L217) keeps surviving runs after proximity thinning. [`prune_stubs`](../../tools/osm/roadfix.py#L552) only prunes short tips with a junction at the other end and exempts ring, village and border cases. [`cityprune.prune`](../../tools/osm/cityprune.py#L447) applies a second dead-end pass in scope, with class, density, frontage, and water restrictions. [`village_roads.trim_tail`](../../tools/osm/village_roads.py#L252) applies only to selected village additions. |
| Sharp kinks / zigzags / bulges / self-intersections | 389 / 118 / 95 / 3 | [`smooth_network`](../../tools/osm/build_region.py#L704) smooths chains before ring construction and the late repairs. [`roadfix.fix_network`](../../tools/osm/roadfix.py#L614) joins near misses and calls [`fix_angles`](../../tools/osm/roadfix.py#L467), which can reshape junction arms via [`_rotate_arm`](../../tools/osm/roadfix.py#L363). Late pin splices are another candidate at locally patched sites. The export alone cannot attribute a bend to one pass. |
| Tiny loops / short junction edges / junction clusters | 137 / 337 / 327 | [`build_graph`](../../tools/osm/build_region.py#L300) inserts near-end connectors and nodes geometric intersections. Its 1.5 m merge still leaves distinct junctions across a much wider game-scale conflict area. [`roadfix.join_touching`](../../tools/osm/roadfix.py#L242) can split edges again. Seven short links belong to rings. |
| Near-duplicate parallel edges / alternate routes | 37 / 973 directed pairs, 559 unordered pairs | The width-based gaps in [`select_roads`](../../tools/osm/build_region.py#L217) and local cleanup in [`join_touching`](../../tools/osm/roadfix.py#L242) can leave routes with similar geometry and function. [`cityprune.prune`](../../tools/osm/cityprune.py#L142) limits its scope and uses class, frontage, and block criteria. Equal-length alternatives also occur in healthy grids. |
| Roundabouts / close exit pairs / redundant exit pairs | 76 / 20 / 3 | [`find_roundabouts`](../../tools/osm/build_region.py#L2032) finds OSM candidates. [`make_roundabouts`](../../tools/osm/build_region.py#L2081) gathers disk-cut approaches, groups arms roughly 5 m apart and derives radius from maximum nearby width. [`cityprune.prune`](../../tools/osm/cityprune.py#L287) protects some approaches by class and a minimum arm count. |
| Degree 1 / 2 / 3 / 4 / 5 | 822 / 769 / 2,097 / 168 / 1 | [`build_graph`](../../tools/osm/build_region.py#L300) creates graph topology. [`roadfix.dissolve`](../../tools/osm/roadfix.py#L579) retains degree-two nodes at class, width or direction changes and on rings. |
| Disconnected components | 20 total, 19 outside the largest | The largest spans 311.228 km, or 97.75% of playable length. [`drop_isolated`](../../tools/osm/roadfix.py#L316) preserves near-boundary components and runs before city pruning and pin splicing. |
| Long straights / width jumps | 21 / 161 | Long tangents can originate in the warped input in [`select_roads`](../../tools/osm/build_region.py#L217). [`road_width`](../../tools/osm/build_region.py#L203) assigns width by class and tags. [`main` road-surface construction](../../tools/osm/build_region.py#L4728) joins constant-width buffers with discs and geometric cleanup. |
| Source-water spans with no matching structure / building centreline crossings | 34 / 0 | [`water.find_crossings`](../../tools/osm/water.py#L384) rejects some spans based on length and water on both sides, then [`finish`](../../tools/osm/water.py#L1056) cuts visible water around the road. [`crossing_tidy.tidy`](../../tools/osm/crossing_tidy.py#L64) merges deck geometry and removes nearby culvert walls. The building check is consistent with the road-subtracted lot and [`gen_buildings`](../../tools/osm/build_region.py#L1202) stages. |
| Steep spans, one maximum per edge | 285 edges at or above 5% | Terrain smoothing, slope limiting and vertical scaling in [`build_terrain.main`](../../tools/osm/build_terrain.py#L651) reduce relief before [`road_profiles`](../../tools/osm/build_terrain.py#L489) and [`burn_roads`](../../tools/osm/build_terrain.py#L551). The final raster blends road profiles, decks and shaped banks. Its sampled slopes can exceed the nominal profile cap. |

Roundabout exit counts are **2 exits on 2 rings, 3 on 35, 4 on 33, 5 on 5, and 6 on 1**. Exits count distinct outbound attachment nodes. The JSON also retains the number of outbound arms. Radius is measured from the ring centre to the lane centreline.

| Ring class | Rings | Median radius | Observed range |
|---|---:|---:|---:|
| Residential | 5 | 9.65 m | 9.65 m |
| Tertiary | 17 | 10.25 m | 10.25–15.00 m |
| Secondary | 30 | 11.00 m | 11.00–14.30 m |
| Primary | 11 | 12.50 m | 12.50 m |
| Trunk | 13 | 15.00 m | 15.00 m |

The playable grid vertices range from **−5.039 m to 22.409 m** for **27.448 m of relief**. The padded grid ranges from −5.151 m to 24.738 m. Across 81,915 grade intervals covering 318.396 km, the length-weighted absolute grade percentiles are **0.969%, 1.757%, 2.788%, 3.561%, 5.221%** at P50, P75, P90, P95 and P99, with a **14.305% maximum**. **51.29%** of sampled distance is below 1% grade and **79.91%** is below 2%.

## Twenty priority examples

These are ranked editorially for likely visibility or driving impact, using severity within each category and coverage across the region. Locations are in game metres `(x, z)`. A corridor marker identifies the vicinity of the issue. For rings the table uses the centre.

| Rank | (x, z) | What to inspect |
|---:|---|---|
| 1 | (12251.82, −2557.19) | Six-exit secondary roundabout, radius 11 m, with two close pairs and a minimum separation of 5.65 m. |
| 2 | (10869.66, −231.93) | Five-exit tertiary roundabout, radius 10.25 m. One exit pair 6.64 m apart reaches the same external node. |
| 3 | (12978.00, −2739.74) | Five-exit secondary roundabout with identical external reach from an exit pair 11.95 m apart. |
| 4 | (11785.52, −2177.82) | Exit pair 13.89 m apart reaches the same three external nodes. |
| 5 | (13759.86, −3260.31) | Sharpest sampled kink, 151.9° on edge 3526. |
| 6 | (15343.15, 807.11) | 138.6° kink on edge 3042. |
| 7 | (14213.87, −2736.36) | Edge 4646 deviates 10.48 m from its local chord and returns to a similar heading. |
| 8 | (12607.41, 1586.81) | Edge 4343 retraces 0.53 m at a self-overlap. |
| 9 | (12302.07, −3103.61) | Eight junction nodes within 20 m of the marked junction. |
| 10 | (13546.94, −1550.25) | A 1.61 m link joins two non-ring junctions. |
| 11 | (12022.91, −2880.12) | Two edges make a 3.32 m perimeter loop. |
| 12 | (16065.35, −2090.43) | Two residential edges run parallel for 110.94 m at 11.15 m median separation. |
| 13 | (11005.43, −3820.23) | Two residential edges run parallel for 108.54 m at 11.44 m median separation. |
| 14 | (11054.45, −2538.72) | Two disjoint routes between nodes 3473 and 4001 measure 146.90 m and 147.46 m. |
| 15 | (16231.00, −3049.11) | A 1,026.82 m tertiary branch ends without a nearby access proxy. |
| 16 | (14114.13, −2733.07) | A 211.70 m branch includes a primary edge and ends on a residential edge. |
| 17 | (12188.85, −3020.05) | A 3.39 m tertiary stub with no nearby access proxy. |
| 18 | (15479.48, 804.79) | Residential centreline runs 10.04 m through source water without matching bridge or culvert evidence. |
| 19 | (15304.58, 933.18) | Highest sampled road grade, 14.30% on edge 3123. Check transition geometry here before increasing relief. |
| 20 | (16311.36, −4308.76) | A 667.70 m playable component consists of one isolated edge. Check continuity into the next region before reconnecting it. |

## Fixes ranked by visible impact

1. **Rebuild compressed junctions and smooth their approaches before meshing.** Collapse micro-links where turn permissions, grade separation, and frontage allow it. Move the surviving node to make space for the actual road widths. Fit curvature-limited approaches through the simplified graph, including both sides of late arm rotations. Use a minimum radius by road class and check heading change, self-overlap, and road-envelope clearance after pins. Taper large width changes over the available approach. Permit local departures from the mapped alignment while preserving recognisable streets, crossings, landmark placement and exit direction.
2. **Choose roundabout approaches before rebuilding the ring.** Group candidate links by the destination and network they serve. Simulate removing or combining a close arm using directed reach and detour tests, preserving two-way access and lane-separated approaches where they have a distinct role. Merge redundant arms upstream and feed one clean approach to the ring. Reserve more distance for wide or fast approaches. Enlarge a compact ring only when the retained arms need it, and prefer a compact priority junction where three clean legs fit better.
3. **Prune duplicate corridors and resolve dead ends in one access-aware pass.** Where parallel roads share the same job, keep the better aligned or higher-class route, transfer the frontage or access links, and retest directed connectivity. Preserve legitimate urban blocks, divided roads, and service access. Carry provisional access anchors from LoD1, parking, entrances and field frontage into the road pass, then validate after lots and crops are emitted. Drop empty short branches, repair credible near misses, and give selected long rural branches a destination or turnaround. Review boundary components jointly with the adjacent export.
4. **Design rolling rural alignments with terrain before the final road burn.** Pass a coarse unburned DEM into corridor selection. Where relief supports it, let selected roads follow ridges and shallow saddles with longer climbs, crests and descents, as on rolling roads around Suwałki. Tune smoothing and vertical scale per landscape, share elevations at junctions, retain bridge clearance and class-specific slope limits, and check grade and crest transitions after rasterisation. Pair the horizontal alignment with the vertical profile on long corridors. Flat landscapes and recognisable straight roads can keep their character.
5. **Add rural ditches as a terrain and drainage feature.** [`roadside.make_hook`](../../tools/osm/roadside.py#L121) calls [`clear_chunk`](../../tools/osm/roadside.py#L85) for roadside clearance. Generate ditches from rural shoulder offsets after alignment and cross-section decisions. Carry drainage downhill and break it at junctions, gates, driveways, bridges and wetland banks. Use culverts at access crossings and inspect the 34 water candidates first. A narrow ditch needs a separate cross-section mesh or locally finer ground sampling to read cleanly on a 4 m terrain grid.

## Measurement details

- **Boundary and access.** Centreline length and point findings stay inside the exported playable polygon. Graph degree uses the original endpoints of active edges, so edges extending outside can still affect connectivity. Of the 822 degree-one endpoints, 41 were outside or within 15 m of the boundary, 586 matched an access proxy, and 195 remained. The branch length follows degree-two nodes to the next junction or leaf and uses original graph lengths. A disconnected road can contribute two endpoints. The access radius adds half the terminal road width to 10 m for footprints, 8 m for gate props, 7 m for parking, 6 m for plot geometry and 4 m for field triangles. The 586 exclusions included 534 building, 263 gate, 43 field and 23 parking hits, with overlap. This export lacks explicit plot access links. Gates and footprints stand in for plots, and cropland proximity can mistake a field boundary for access. A major branch contains motorway, trunk, primary or secondary anywhere on the chain. One of the two ends is itself on a major-class edge.
- **Shapes.** Kinks use two headings across roughly 8 m, with adjacent samples above 60° collapsed to a local peak. Zigzags use opposite turns of at least 25° spaced 4–24 m apart. Bulges bow at least 5 m off an approximately 30 m chord with entry and exit headings within 25°. These can include intentional manoeuvres. Tiny loops are closed edge geometry or unique shortest replacement cycles up to 60 m, scored without direction and excluding roundabout ring edges. They represent a sample of short cycles. Parallel candidates require a continuous run of at least 30 m and half the shorter playable piece, headings within 20° modulo direction and lateral gap up to 15 m. Junction clusters are maximal sampled neighbourhoods of at least three junction nodes within 20 m of a centre junction and can overlap. A width jump is at least 3 m and 1.5× at a degree-two node. Straights come from chords at least 250 m long after 1 m simplification.
- **Routes.** Parallel roads can serve different properties or opposite directions. The alternate-route check looks for two internally node-disjoint, directed paths within 150 m, with the longer path no more than 25% longer. It keeps the shortest candidate per first edge and destination, so other qualifying routes can be missed. The 973 ordered pairs correspond to 559 unordered pairs, with multiple pairs potentially describing one physical corridor. Roundabout exit reach follows permitted travel beyond the ring for 150 m including the first arm, with ring nodes blocked. An exact matching nonempty reachable set counts as a redundant pair. Partial overlap and destinations differing by one node are outside that count. Both routing tests limit edges to those wholly in the playable polygon.
- **Water and footprints.** The audit reconstructs source spans using variable-width river segment buffers and lake outlines. Of the 288 spans at least 2 m long, 162 had a road bridge near the midpoint and 92 had a nearby culvert headwall. The remaining 34 are inspection candidates. Dry fords, water along the edge, structure offsets and merged headwall props can all affect this test. Building checks require at least 1 m of centreline overlap with an exported footprint. Road shoulders, triangle overlaps and ditch coverage were outside the measured checks.
- **Grades.** Samples are at most one terrain cell apart using the triangular interpolation convention in [`terrain_tri`](../../tools/osm/build_terrain.py#L370), with intervals shorter than 1 m excluded. This measures the final ground grid below the centreline. Deck height, original pre-burn relief and perceived grade in the game camera require separate checks.
