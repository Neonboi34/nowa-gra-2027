# Location knowledge base

How to build and generate believable Polish places for this game. Written for Claude sessions and collaborators; shorter operational lessons live in `docs/claude-notes.md`.

| File | Read it when |
|---|---|
| `region-checklist.md` | starting a new region or piece, or doing a full rebuild |
| `data-sources.md` | you need data you do not have yet (roofs, land cover, heritage, transit) or an OSM tag question |
| `scale-and-generation.md` | changing warp scales, street thinning, lots, buildings, roofs, scatter; measured density numbers |
| `polish-places.md` | deciding what a Polish street, estate, village, garden or roof looks like, with typical sizes and measured plot widths |
| `podlaskie.md` | anything in Podlaskie; template for other voivodeship profiles |
| `voivodeships.md` | planning the next region: one-row starting profile per voivodeship |
| `architecture-eras.md` | styling filler by era (the era mix of this world is not decided) |
| `public-transport.md` | bus stops, bus routes, rail timetables: real numbers from GTFS |
| `polish-traffic-rules.md` | traffic AI behaviour, signs and speeds that should feel Polish |
| `audit-podlasie-south.md` | picking the next improvement for the current map; how to make game vs orthophoto pairs |
| [`road-audit-podlasie-south.md`](road-audit-podlasie-south.md) | reviewing measured road geometry, connectivity, roundabouts and terrain grades |

Rules that come from the owner and apply everywhere:
- Looks and play beat fidelity (2026-11-30, important): bend real geography, roads, paths, water, fields and buildings whenever the faithful result looks bad at game scale or a nicer option exists. The measurements in this folder are references, not targets; famous places stay recognisable (claude-notes "Fidelity rule").
- Real important places get reserved landmark plots at or near their real spot; filler never takes them (claude-notes "Generator lessons").
- Look at reference photos and the orthophoto before making or styling a real place (`tools/refs/fetch_refs.py`). References are never shipped or traced into assets.
- Zero AI-generated art; procedural shapes and free-licensed placeholders only.

Other regions (voivodeships, plus Lviv, Grodno, Polabia and Czechoslovak regions): write `<voivodeship>.md` from the same headings as `podlaskie.md` before generating them (identity, villages, towns, city, landscape), with refs and 3-5 orthophoto pairs.
