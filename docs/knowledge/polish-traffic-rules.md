# Polish traffic rules and habits that the AI and world should show

Driving is a game pillar; these are the rules that make traffic read as Polish. Marked (src) where checked, (rule) where it is common knowledge not re-checked in this pass.

| Rule | Detail | Game use |
|---|---|---|
| Right-hand priority | at uncontrolled junctions the vehicle from the right goes first (rule) | `_car_on_right` in TrafficManager; Podlasie towns and villages are full of unsigned junctions |
| Zipper merge (jazda na suwak) | mandatory since 6 Dec 2019: when lanes end, vehicles alternate one by one (src) | lane-drop merges should alternate, not force-yield one side |
| Emergency corridor (korytarz życia) | mandatory since 6 Dec 2019 in jams: leftmost lane moves left, all others move right (src) | police and ambulance in jams: cars pull to the sides instead of stopping dead |
| Green arrow (zielona strzałka, S-2) | right turn on red allowed after a full stop, yielding to everyone (rule) | signalled junctions with an arrow: AI stops, then turns right on red if clear |
| Pedestrians | drivers yield to pedestrians on and entering the crossing (changed in 2021, rule) | pedestrians step onto zebras, cars stop |
| Built-up area | 50 km/h day and night (night 60 removed in 2021, rule), residential zone 20 km/h, outside built-up areas 90 on ordinary roads, 120 expressways, 140 motorways (rule) | village entry/exit signs change AI target speed |
| Dipped headlights | on all day, all year (rule) | AI cars always have low beams on |
| Trams | on tracks often have priority; common in big cities (not in Białystok, which has buses only) (rule) | relevant for other regions |

Habits worth simulating (rule, for flavour, not law): flashing hazard lights as a "thank you" after letting someone merge, slow tractors and horse carts on village roads in the east, buses pulling out of stop bays expecting to be let in, cars parked half on the sidewalk in old towns, speed bumps and raised crossings near schools, kerbside parking bays along kamienica streets.
