# Public transport: real numbers for Podlaskie

Game pillar: buses and realistic rail. Measured from real GTFS feeds (downloaded 2026-11-29 into `tools/refs/cache/gtfs/`, gitignored; sources and licences in data-sources.md).

## Białystok city buses (BKM GTFS, Saturday 2026-11-28)

- 62 routes, 1085 stops, 2827 trips that Saturday (weekday is higher); median 50 trips per route per day, busiest 125.
- Stop spacing along routes: p25 329 m, median 429 m, p75 557 m. Median route 9.8 km with 22 stops.
- At the 1:5 city scale a 429 m spacing is ~86 m in game. The generator places one stop per ~150 m of game route (claude-notes "Bus stops"), i.e. ~750 m real: real stops are ~1.7x denser. Either import the real stops (warped positions, real names) or lower the spacing to ~90-110 m game inside the 1:5 zone; keep ~150 m+ where the scale is 1:10 or wider.
- Real routes could replace generated loops: GTFS `shapes.txt` gives route geometry; snap it to the game road graph after warping, keep the route number and terminus names.

## Rail in podlasie_south (polish_trains GTFS, Wednesday 2026-12-02)

- 137 trips touch the region that day: 89 PolRegio regional, 48 PKP Intercity.
- Calls per station (both directions, one weekday): Białystok 127, Białystok Zielone Wzgórza 112 (Warsaw line), Bielsk Podlaski 28, Hajnówka 23, Wasilków 20, Białystok Stadion and Nowe Miasto 20, small halts 13-26.
- In-region patterns: Białystok - Zielone Wzgórza (Warsaw direction) 23 each way; Białystok - Bojary 12-13; Białystok - Wasilków 9-10 (towards Sokółka); Białystok - Hajnówka 7-8 (via Bielsk Podlaski); Białystok - Borsukówka 4.
- Game reading: the Warsaw line is busy (IC and regional, about two an hour), branch lines to Bielsk/Hajnówka and Wasilków have roughly one train every 1.5-2 hours, small halts a handful per day. A realistic timetable in game time should keep that rhythm (scaled to the game clock), with the station building, platform and level crossings placed from OSM.

## Intercity buses

Private and PKS operators run most village connections in Podlaskie; their GTFS coverage is patchy. Look for operator feeds on Transitland / Mobility Database per region before inventing village bus lines.
