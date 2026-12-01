# Polish places: building blocks and typical numbers

Generic knowledge for generating any Polish region. Values marked (src) come from a source listed at the end; values marked (rule) are working rules of thumb, good enough for generation but not checked against a standard. Real sizes; see scale-and-generation.md for what to do with them at 1:5 / 1:10 / 1:25.

## Settlement types

| Type | Where | Look | Generator notes |
|---|---|---|---|
| Medieval chartered town core | most towns | square rynek, regular grid, church at a corner of the square, town hall in the middle (big towns) or none (many small Podlasie towns) | Keep the rynek open (no buildings except the real town hall, paved or green), line it with continuous frontage; protect it from landmark drift. Białystok's Rynek Kościuszki is a long triangle-ish paved plaza, not a square. |
| 19th / early 20th c. kamienice | city cores, along old roads | continuous street wall, 3-5 storeys, gate passage to a courtyard, outbuildings (oficyny) around small courtyards, shops on the ground floor, crowning cornice | Frontage close to 100% along the street, courtyards inside the block. |
| Interwar villas and modernism | city edges (e.g. Warsaw Żoliborz style) | detached 2-storey villas in gardens, white modernist blocks with rounded corners and ribbon windows | Rare in Podlasie; may matter more depending on this world's history. |
| PRL bloki estates (1960s-1980s) | every city and town | 4-5 storey slabs without lifts, 10-11 storey slabs and 12-16 storey towers with lifts, free-standing in green, parking, playgrounds, carpet beaters (trzepak), rows of metal garages, single-storey shop pavilion, later a church at the edge | Large green yards between slabs, slabs parallel or in combs, paths cutting diagonally. |
| Dom kostka (1960s-1980s) | towns, suburbs, villages | 2-storey cube, flat or almost flat roof, high ground floor over a basement, grey or beige "baranek" render, metal panel fence | Very characteristic of the Polish suburb; no pitched roof. |
| Developer estates (2000s-2027) | everywhere around cities | fenced 4-6 storey blocks with balconies and underground parking; suburbs of single-family houses with gable roofs, graphite or red tiles, paved driveways | |
| Villages | countryside | street village (ulicówka), oval village around a green (owalnica), chain village along a valley (łańcuchówka), row village (rzędówka), scattered colonies after land consolidation (kolonie) (src: Zaborski classification) | See podlaskie.md for the Podlasie street village. |
| Allotments (ROD) | between housing and rail or industry | dense grid of fenced plots, each with a small garden house, fruit trees, vegetable beds | Plot max 500 m2 (formerly 300-500); garden house max 35 m2, max 5 m with a pitched roof / 4 m flat (src: ROD act). |

## Buildings: numbers

- Storey height (rule): PRL slab 2.7-2.8 m floor to floor (OWT-67 module 2.7 m (src)); modern housing 2.9-3.1 m; kamienica 3.4-4.5 m ground floor, 3.2-3.8 m upper floors; offices 3.4-3.8 m.
- Kamienica plot (src: Warsaw around 1900): frontage 22-29 m mid-block, 29-36 m on corners; gate passage at least 1.82 m wide; courtyards could legally be tiny (9 m2). Front building depth (rule) 12-16 m; outbuildings 4-6 m deep single-bay, 10-13 m double-bay (src, Kraków study, older period).
- PRL slab (rule): depth 10-12 m, one staircase serves about 20-25 m of length, 4-5 storeys = about 12-15 m tall, 11 storeys about 30-33 m; balconies on the long sides; flat roof with small rooftop boxes.
- Dom kostka (rule): about 9-11 m square, 6.5-7.5 m tall, basement half above ground.
- Village house (rule): 6-8 m wide gable to the street, 10-14 m deep, eaves 2.8-3.2 m, ridge 6-8 m.
- Barn (rule): 8-12 m wide, 15-30 m long, wooden boards or brick, big double door on the long side.

### Measured plot rhythm (ULDK parcels along a street, 2026-11-29)

Parcels hit by sample points 22 m to both sides of the longest street, every 8 m. Frontage is approximate (parcel area within 26 m of the road / 26).

| Place | Street | Parcels | Frontage p25 / median / p75 | Median area | Median long side |
|---|---|---|---|---|---|
| Zabłudów (small town centre) | residential | 112 | 9 / 11 / 15 m | 740 m2 | 51 m |
| Białystok centre (near Lipowa) | residential | 33 | 7 / 11 / 14 m | 440 m2 | 40 m |
| Narew (former town, now village) | tertiary | 100 | 8 / 13 / 17 m | 1 410 m2 | 95 m |
| Trześcianka (Podlasie street village, OSM place node) | village street | 54 | 10 / 12 / 15 m | 2 780 m2 | 156 m |

- Narew (a former town, now a large street village) farmsteads, ULDK parcels + LoD1 buildings: median 2 buildings per plot (p25 1, p75 2); the front building (house) stands 14/19/30 m (p25/med/p75) from the road centreline, 69/88/117 m2, 4.6 m tall (one storey + attic); outbuildings 46/60/88 m2 at 40/53/70 m from the road, i.e. a yard of ~30 m between house and barn.
- Trześcianka plots are 12 m wide and ~156 m long strips from the street into gardens and fields.
- Fields are strips: an arable parcel near Zabłudów was 30 m x 335 m (ULDK). Field strips and plot strips share the direction perpendicular to the village road.
- Town and city plots are about 11 m wide: a house or kamienica every ~11 m of frontage. At 1:10 that is 1.1 m in game, so a game town street shows houses almost touching (2-4 m gaps), each standing for several real plots. Rows of houses, not scattered boxes.
- Tool: `tools/.venv/Scripts/python.exe -I tools/refs/plot_rhythm.py <lat> <lon> [--radius 400] [--classes secondary|tertiary]` (Overpass for the street closest to the point, ULDK parcels both sides, sampled 450 m each way from the point). Put the point on the main village street (take it from the orthophoto or an OSM place node; Wikidata village coordinates are often rounded to ~1 km). Run it for 2-3 villages and towns of every new region and add rows here.

## Roofs and materials

- Red ceramic tile: old towns, churches, prewar houses; graphite or red concrete tile on new houses.
- Corrugated asbestos-cement ("eternit", grey) on PRL rural houses and barns; painted metal sheet (red, green, blue) on wooden houses; tar paper (papa) on flat roofs of bloki, garages, pavilions, dom kostka.
- Copper (green patina) or dark sheet metal on church spires, palace roofs, domes; orthodox domes green, blue or gold.
- Walls: red brick (neo-gothic churches, 19th c. factories and barracks), plaster in pastels (kamienice, palaces), grey render "baranek" (PRL), white or pastel insulation render with colour panels on retrofitted bloki (very common in 2027), timber boards (villages).

## Streets

- Lane widths in the 1999 road regulation (src): GP/G roads 3.50 m, Z 3.00 m, L 2.75 m, D 2.50 m. The current rules are the regulation of 24 June 2022 (Dz.U. 2022 poz. 1518); check it for exact values before relying on them.
- Speed: 50 km/h in built-up areas, residential zones 20 km/h, 90 outside built-up areas on ordinary roads (rule, current law).
- Look: asphalt carriageway, granite or concrete kerbs, sidewalks of grey concrete paving blocks (polbruk) with red blocks at driveways and crossings, white zebra crossings, guard railings near schools, street lamps on concrete or steel poles, bus shelters (glass or old concrete), bike paths in red asphalt in cities.
- Signs: warning signs are yellow triangles with a red border (Polish specific), information signs blue. Keep sign faces generic in the game (no copied sign art needed, simple shapes in the right colours read as Polish).

## Everyday details that make a place read as Polish

Carpet beaters and sandpits in bloki yards; rows of metal garages; concrete panel fences around industry, rail and old bases; satellite dishes and glazed balconies on bloki; corner shops in converted ground floors; kiosks; small shrines and crosses; wayside Virgin Mary figures in courtyards; candles on graves; allotment gardens; storks (east); church bells at noon; PKP stations with platform roofs and a pedestrian tunnel.

## Gardens and green spaces

- Baroque garden (Branicki, Wilanów, Rogalin): axis from the palace, parterre of broderie beds outlined by low box hedges (0.3-0.6 m), coloured gravel or flowers inside, gravel paths, fountains on the axis, white statues on pedestals at bed corners, bosquets (blocks of trees cut by straight alleys), canals. In game: `flower` layer for beds, hedges (prop 26) around them, `gravel` paths, fountains (27), statues (28).
- Landscape park (English style): irregular lawns, groves, winding paths, ponds with islands, single big old trees (oaks, limes).
- PRL city park: straight concrete or hexagonal-tile paths, benches, a fountain basin, playground, open-air stage (muszla koncertowa), war memorial.
- Planty: green belt along former town walls (Kraków).
- Cemeteries: dense stone and terrazzo graves, crosses, candles (lanterns), lime and birch alleys, a chapel, perimeter wall with a gate; orthodox cemeteries have three-bar crosses, often in pine woods on a hill; Jewish cemeteries (kirkuty) are fenced, with stone matzevot, often overgrown.

## Sources

- Village classification: Zaborski typology, summarised by UMCS and zpe.gov.pl (dlibra.umcs.lublin.pl/Content/38184, zpe.gov.pl/pdf/PkJ3ED9JZ).
- Kamienica plots: P. Kilanowski, Warsaw tenement plots (rcin.org.pl/Content/238981); Kraków plot depths: Ochrona Zabytków 1955 t.8 n.4.
- OWT-67 module: Białystok University of Technology paper (yadda baztech BPB1-0043-0005).
- ROD: Act on family allotment gardens, consolidated text 2021 (eli.gov.pl DU/2021/1073).
- Roads: regulation of 2 March 1999 (archived, arslege.pl) and its replacement Dz.U. 2022 poz. 1518 (eli.gov.pl DU/2022/1518).
- Dom kostka: muratordom.pl articles on 1970s cube houses (no official dimensions found).
