# Region profile: Podlaskie (world "normal", region podlasie_south)

What makes this region look like itself. Use it when tuning generator rules, building kinds, colours and props for Podlaskie, and as the template for profiles of the next voivodeships. Photos: `tools/refs/cache/<slug>/sheet.jpg` (fetch with `fetch_refs.py`).

## Identity

- Borderland: Catholic, Orthodox (about a quarter of the region historically), Tatar Muslim (mosques at Kruszyniany and Bohoniki, outside podlasie_south), Jewish heritage (Tykocin). Churches and cerkwie often stand in the same village.
- Wood: the countryside is still largely wooden houses; towns mix wooden one-storey houses, 19th c. brick, PRL bloki and new estates.
- Nature: Białowieża forest (old-growth mixed forest, east), Narew and Biebrza valleys (huge open wetlands and wet meadows, "Polish Amazon"), storks nesting on poles and roofs, birch and lime rows along roads.

## Villages (most of the map area at 1:25)

Reference: `trzescianka` (Commons category "Trześcianka"), the "Kraina Otwartych Okiennic" villages Trześcianka, Puchły, Soce on the Narew.
- Layout: ulicówka (street village). One long straight road, houses on both sides, gable end to the road, close rhythm (roughly 20-30 m real per plot), the farmyard and outbuildings behind. Podlasie "zagroda wydłużona" (bielsko-hajnowski type): outbuildings attached in a line behind the house, often under one continuous roof.
- House: one storey + attic, timber log walls clad with horizontal or vertical boards, 2-3 windows on the gable facing the street, steep gable roof (about 40-45 deg). Colours: brown, ochre/yellow, sky blue, green, sometimes red; window frames, carved lintels (nadokienniki), corner boards and gable ornaments in white or a contrasting colour; open painted shutters (blue, white, green).
- Roofs: painted metal sheet (red, blue, green, grey), old asbestos-cement corrugated sheets (grey "eternit", PRL era), newer tiles. Rarely thatch now.
- Street edge: low painted picket fences (sztachety: brown, red, green, blue) right at the edge of a wide grass verge; ditch; no sidewalk in most villages, short new paved pieces near shops and cerkwie (red paving at entrances); concrete power poles with a street lamp every few plots; old lime/willow/birch trees on the verge.
- Small things: roadside shrines (a painted pillar with an icon box, green or blue, often with a cross on top), wooden and metal crosses at the village entrance (Catholic Latin cross or Orthodox three-bar cross, often fenced and decorated with towels), wells with a roof, benches by the gate, milk can stands (older), firewood stacks against walls, storks' nests on poles.
- Village centre: wooden cerkiew in a fenced churchyard with trees (Trześcianka: bright green walls and roofs, golden onion domes), a white plastered shop / community hall, a bus stop shelter.

### Measured village palette (k-means over 20 Commons photos of Trześcianka, sky/foliage/asphalt masked)

Base (all pixels left after masking): beige plaster #cbbaa8 / #ab9b89, weathered wood #5c523d, #7e6e41, honey wood #a38353, white trim #f2eee6, dark shadow #27201e. Saturated accents: painted blue #2b88d8 (15% of saturated pixels: shutters, walls, roofs), warm wood #a97e56 and #725b3d, ochre yellow #cbba78; red fences and roofs show up in the photos but were split across clusters. Use: village house walls from wood browns, ochre, honey, muted blue and green, always with white or contrasting trim; roofs painted red, blue, green metal or grey eternit. The current game `HOUSE_COLORS` (chunk_builder.gd) are beige/cream plasters and one brick red, with no wood browns and no blue: fine for towns, wrong for Podlasie villages.

## Towns (1:10)

- Zabłudów, Michałowo, Narew, Kleszczele, Bielsk Podlaski, Hajnówka, Choroszcz, Wasilków.
- Old small towns have a rynek (square, often a green square in Podlasie), a regular grid around it, one-storey wooden or brick houses with eaves to the street around the rynek, a brick church and a cerkiew, a few 2-3 storey 19th c. buildings. Orthophoto of Zabłudów: compact dense grid, every street lined with houses, long strip fields right behind the backyards.
- PRL additions: a few 4-5 storey bloki, a school, a health centre, a GS shop pavilion, garages; post-2000: Biedronka/Dino-type discount boxes with parking, petrol stations at the edge, single-family houses with tiled gable roofs.
- Landmarks seen: Hajnówka Holy Trinity orthodox church (`sobor_swietej_trojcy`): white walls, sweeping curved grey-green metal roofs, dark onion domes on tall drums, separate white bell tower; 1970s-90s organic design, not a classic cerkiew shape. Bielsk Podlaski (`bielsk_centre`, `bielsk_podlaski`): town hall on the market, a wide paved central square with 2-3 storey red-roofed buildings, several cerkwie, one of them wooden and painted sky blue with a silver-grey roof and blue onion domes; a medieval castle mound (gród) in the town park with a brick monument, ponds and a bike path.

## Białystok (city, 1:5)

- Axis: Lipowa street from Rynek Kościuszki (white reconstructed town hall in the middle) west to the church of St Nicholas (orthodox cathedral) and the Farny pair.
- Farny / cathedral (`bazylika_archikatedralna_...`): huge red-brick neo-gothic basilica (1900-1906) with two tall towers and green copper spires, attached to the small white baroque old church. The red brick vs white contrast is the landmark.
- Branicki Palace (`palac_branickich`): baroque U-shaped palace, warm yellow facade with white pilasters and trim, grey-green copper mansard roofs, small green domes on the corner pavilions, red-tile roofs on the side wings (oficyny), cour d'honneur with lawns to the north-east, French parterre with eight broderie beds, fountains and white statues to the south-west, canal and bosquets around (`ogrod_branickich` ortho).
- Fabric: 19th-20th c. kamienice along Lipowa/Sienkiewicza/Warszawska, many 1960s-80s bloki estates (Piaski, Antoniuk, Białostoczek), wooden houses in Bojary, new 2010s-2020s blocks everywhere, big modern churches from the 1980s-2000s (Kościół św. Rocha: modernist white tower).
- Public transport: BKM city buses (official GTFS available, see data-sources.md); articulated buses in a green and white city livery (use generic colours only, no operator branding).
- Postwar centre (refs `bialystok_lipowa`, `bialystok_bloki`): the centre was heavily destroyed in WW2 and rebuilt in the 1950s, so much of Lipowa and the streets around it are 3-4 storey buildings with hipped roofs (red tile or grey sheet), plain cream, yellow and pastel facades, simple window grids, shops on the ground floor; only a few ornate prewar kamienice survive (e.g. a red-and-white corner tenement with turrets). In game this means: the default "kamienica" in Białystok's core should often be a 3-4 storey building with a hipped roof, not a flat-roofed 5-storey tenement with a cornice.
- Lipowa street look: granite setts on the carriageway in the central part, wide granite-slab sidewalks, a row of trees with metal tree grates, planters and benches, old-style lamp posts, cathedral spires closing the view.
- Bloki today: most 1960s-80s panel blocks are insulated and repainted: pastel bands (orange, blue, yellow, salmon), some bold patterns (an 11-storey block in a red and white checker), entrances with brick-clad canopies; 1950s low blocks with hipped roofs near the centre; 2010s-2020s developer blocks in graphite and white with glass-railed balconies.

## Landscape and land cover

- Fields: long narrow strips (often 20-60 m wide, hundreds of metres long), alternating crops and colours; meadows in valleys; small orchards behind houses.
- Narew valley near Narew: wide open wet meadows and sedge marsh with a meandering river and oxbows, almost no trees. OSM `natural=wetland` here must render as open grass/reeds, not forest.
- Forests: pine on sand, mixed and alder carr in wet places; Białowieża old-growth with spruce, oak, hornbeam, lime. Pine covers ~58% of State Forests nationally (2018, falling as oak and beech grow). The game's forest mix (72% conifer in forests, 6% elsewhere, `ChunkBuilder` tree pass) fits pine forests; the Białowieża area should be mixed (~40% conifer) and wet woods mostly alder and birch. Villages, roadsides and parks: lime, maple, birch, willow, horse chestnut, fruit trees behind houses.
- Roads: regional roads with white edge lines, no shoulders, grass verges with ditches and tree rows; villages have 50 km/h signs at both ends.
