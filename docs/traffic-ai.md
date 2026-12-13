# Traffic AI audit

## Existing behavior and weaknesses

- Following uses a fixed 2.2 m clearance and 4 m/s² braking model. At equal speed it has no desired time gap and its sampled lead speed can send abrupt changes to the throttle and brake controller.
- Lead detection walks a corridor along the planned path. It checks pedestrian positions without predicting their motion and has no approach speed for an empty zebra. Zebras and active crossing state are available through the pedestrian network and pedestrian manager.
- The road network already sets speed by road class. The driver already looks ahead at curvature and lower speed limits. Bend speed and event braking use fixed acceleration estimates that can diverge from available grip and braking force.
- A seeded aggression multiplier affects free speed and corner speed. There is no separate policy for following distance, amber decisions, or passing patience.
- The road graph has one path per legal direction on each edge. Width cannot identify separate same-direction lanes, turn assignments, or merge points. Same-direction lane changes require lane topology. The existing two-way pass uses a lateral offset and checks the opposing corridor before committing. Once alongside, it cannot safely cancel by steering back into the lead.
- Stalled obstacle bypass uses a fixed lateral excursion and temporarily ignores the obstacle. Its path may exceed available road width, and it has no opposing-corridor check of its own.
- Civilian drivers have no siren yield or combat noise response. Vehicles expose siren state, combat publishes gunshot and explosion events, and the audio system already exposes the horn.
- Obstacle queries allocate a concatenated array per scan and visit multiple grid cells. Lead and conflict scans also resample the path. AI already staggers thinking by physics LOD, and scans run less often for distant cars.

## Measurements

All smoke runs use fixed 120 FPS. Both traffic and corner replays must be compared before drawing conclusions because simulation can diverge between runs.

The first launch tried to run scripts before the global class cache existed. Godot exited with missing class parse errors. A headless import with application data and temporary files redirected into `game/.godot` succeeded and the baseline was restarted.

The two standalone bus scenes drive the raw route. The bus attached to the traffic manager in `smoke_traffic` exercises the shared junction logic. The smoke traffic red-run count is the legacy driver counter. Its increment sits below the red-stop early exit and it cannot reliably detect a vehicle coasting across a red stop line.

| Smoke metric | Baseline run 1 | Baseline run 2 |
|---|---:|---:|
| Traffic impacts | 5 | 2 |
| Traffic stuck / reported red runs | 0 / 0 | 0 / 0 |
| Traffic longest stop / longest without a red | 31 s / 11 s | 20 s / 7 s |
| Traffic deadlocks found / resolved / nudges | 5 / 4 / 10 | 6 / 6 / 17 |
| Traffic stopped in box, max / mean | 5 / 1.48 | 5 / 1.68 |
| Traffic offscreen despawns | 4 | 9 |
| Traffic mean speed | 17.6 km/h | 17.0 km/h |
| Traffic mean physics | 7.24 ms | 7.36 ms |
| Traffic AI per physics frame / call | 0.824 / 0.111 ms | 0.843 / 0.112 ms |
| Manager per physics frame / call | 0.213 / 0.213 ms | 0.209 / 0.209 ms |
| Bus AI per physics frame / call | 0.134 / 0.268 ms | 0.131 / 0.261 ms |
| Police AI per physics frame / call | 0.003 / 0.115 ms | 0.016 / 0.126 ms |
| Traffic speed reversals per car-minute | Uninstrumented | 18.59 |
| Sampled completed passes | Uninstrumented | 0 |
| Traffic mean speed as a share of class limit | Uninstrumented | 42.4% |
| Corners hits / km / hits per km | 0 / 29.16 / 0.00 | 3 / 28.52 / 0.11 |
| Corners off-road samples / samples over 0.6 m tracking error | 1.9% / 962 | 1.7% / 787 |
| Corners mean speed / longest stop / reported red runs | 18.7 km/h / 20 s / 0 | 18.6 km/h / 20 s / 0 |
| Corners moving / parked cars / deadlocks found and resolved | 48 / 7 / 3 and 3 | 50 / 7 / 6 and 5 |
| Raw bus progress / max deviation / stops at 240 s | 1,144 of 2,215 m / 7.5 m / 6 | 1,144 of 2,215 m / 7.5 m / 6 |
| Raw bus route completion / max speed / max deviation / samples over 2.5 m / stops | 415 s / 42.1 km/h / 8.12 m / 502 / 10 | 415 s / 42.1 km/h / 8.12 m / 502 / 10 |

Baseline checks passed for traffic mix, police and vehicle entry. The police following test recorded a 10.65 m minimum bumper gap, an 11.84 m final gap and a 14.9 m/s final speed. The stationary target test recorded a 1.08 m minimum gap and a completed stop. Officers reboarded after 122 frames.

## Intermediate run

The first implementation added a 0.65 s following headway, runtime braking and grip estimates, and reusable conflict prediction storage. These runs precede the personality, crossing and event changes.

| Metric | First traffic replay | Second traffic replay |
|---|---:|---:|
| Impacts / stuck / reported red runs | 1 / 0 / 0 | 6 / 0 / 0 |
| Longest stop / longest without a red | 20 s / 7 s | 20 s / 10 s |
| Deadlocks found / resolved / nudges | 6 / 6 / 7 | 3 / 2 / 12 |
| Stopped in box, max / mean | 6 / 2.17 | 4 / 1.56 |
| Mean physics / traffic AI per physics frame | 6.71 / 0.784 ms | 6.82 / 0.772 ms |
| Mean speed / speed trend reversals per car-minute | 16.6 km/h / 17.10 | 17.6 km/h / 17.37 |
| Sampled completed passes / speed as share of class limit | 0 / 41.5% | 0 / 43.7% |

The intermediate corner replay recorded 2 hits in 28.55 km (0.07/km), 2.0% off-road samples, 874 samples over 0.6 m tracking error, 18.3 km/h mean speed, a 20 s longest stop, zero reported red runs, and 3 of 3 deadlocks resolved. Four of the six impact callbacks in intermediate traffic replay 2 came from two contacts involving the same car.

## Driver behavior

- The following target combines a minimum 2.2 m clearance, a speed-dependent headway and a closing-speed allowance. Braking and corner estimates read the vehicle's brake force, mass, tire grip, surface grip and wetness. Steering continues to use the corner path and the vehicle's current steering cap.
- Cautious, normal and aggressive drivers draw their profile from the spawn seed. The profile shapes cruise speed, headway, reaction allowance, amber stopping and patience before trying the existing two-way pass.
- Mapped zebra approaches can slow to 6.5 m/s. Active pedestrian crossings project motion into the lead detection corridor and are treated as stationary targets for speed control when the projected pedestrian occupies that corridor.
- The stopped-vehicle bypass requires a wide, straight two-way stretch, room beyond the obstacle, distance from a junction, and a clear opposing corridor before departure. The maneuver uses route-relative distances that survive path rebasing.
- Civilian cars can honk at a player blocking the path using the existing horn waveform. They slow and move toward the road edge where there is room when an active siren approaches from behind. Gunshots and explosions use the existing character events. Flight temporarily raises cruise demand within the path and junction constraints and favors future continuations away from the source. Cautious drivers pause briefly after a strong player collision.
- Lead and conflict scans share the obstacle search. Conflict samples are reused, and the distant-driver scheduling stays in place. The grid rebuild and route extension still allocate storage as needed.

The speed trend metric samples changes of at least 0.35 m/s at 0.25 s intervals. It includes ordinary braking and acceleration cycles. The speed ratio uses the active AI path limit, which includes junction speed caps. Passes are inferred from the passing state and clearance beyond the lead at sampling time. The urban smoke fixture gives little coverage of passing opportunities, zebra yielding and player-triggered reactions.

## Full behavior comparison

| Traffic metric | Baseline runs 1 / 2 | Full behavior runs 1 / 2 |
|---|---:|---:|
| Impacts | 5 / 2 | 2 / 0 |
| Stuck | 0 / 0 | 0 / 0 |
| Reported red runs | 0 / 0 | 0 / 0 |
| Longest stop | 31 / 20 s | 21 / 20 s |
| Longest stop without a red | 11 / 7 s | 5 / 5 s |
| Deadlocks found / resolved | 5 / 4 and 6 / 6 | 3 / 3 and 3 / 3 |
| Deadlock nudges | 10 / 17 | 12 / 6 |
| Stopped in box, max | 5 / 5 | 8 / 6 |
| Stopped in box, mean | 1.48 / 1.68 | 2.14 / 1.73 |
| Offscreen despawns | 4 / 9 | 3 / 1 |
| Mean speed | 17.6 / 17.0 km/h | 16.9 / 18.2 km/h |
| Mean physics | 7.24 / 7.36 ms | 7.19 / 8.51 ms |
| Traffic AI per physics frame | 0.824 / 0.843 ms | 0.855 / 0.849 ms |
| Traffic AI per call | 0.111 / 0.112 ms | 0.114 / 0.113 ms |
| Manager per physics frame | 0.213 / 0.209 ms | 0.210 / 0.215 ms |
| Bus AI per physics frame | 0.134 / 0.131 ms | 0.130 / 0.134 ms |
| Police AI per physics frame | 0.003 / 0.016 ms | 0.032 / 0.035 ms |
| Speed trend reversals per car-minute | Uninstrumented / 18.59 | 16.83 / 17.89 |
| Sampled completed passes | Uninstrumented / 0 | 0 / 1 |
| Mean speed as a share of the AI path limit | Uninstrumented / 42.4% | 42.2% / 45.3% |

The second full behavior replay reported 1.15 ms more physics time than the slower baseline despite a 0.006 ms traffic AI increase over the slower baseline. The box counter includes stopped vehicles inside the manager's bounding circles, including some signal queues. Both its peak and mean rose in these replays, even though deadlocks and the longest non-red stop fell.

| Smoke metric | Baseline runs 1 / 2 | Full behavior runs 1 / 2 |
|---|---:|---:|
| Corner hits | 0 / 3 | 0 / 4 |
| Corner distance | 29.16 / 28.52 km | 28.28 / 27.89 km |
| Corner hits per km | 0.00 / 0.11 | 0.00 / 0.14 |
| Corner off-road samples | 1.9% / 1.7% | 1.8% / 1.8% |
| Corner samples over 0.6 m tracking error | 962 / 787 | 792 / 573 |
| Corner mean speed | 18.7 / 18.6 km/h | 18.4 / 17.9 km/h |
| Corner deadlocks found / resolved | 3 / 3 and 6 / 5 | 2 / 2 and 10 / 7 |

The second corner replay hit a signal at the same spot as the baseline minibus, near (12433.6, -2919.2), and logged three moving-vehicle impacts. The verification build caps the cornering multiplier at 1.0, treats crossing vehicles as having zero forward escape speed in the following model, and reuses the grip and braking calculation within each curve scan.

## Final before and after

| Traffic metric | Before, runs 1 / 2 | After, runs 1 / 2 |
|---|---:|---:|
| Impacts | 5 / 2 | 1 / 2 |
| Stuck | 0 / 0 | 0 / 0 |
| Reported red runs | 0 / 0 | 0 / 0 |
| Longest stop | 31 / 20 s | 20 / 21 s |
| Longest stop without a red | 11 / 7 s | 12 / 7 s |
| Deadlocks found / resolved | 5 / 4 and 6 / 6 | 4 / 3 and 6 / 4 |
| Deadlock nudges | 10 / 17 | 5 / 15 |
| Stopped in box, max | 5 / 5 | 8 / 7 |
| Stopped in box, mean | 1.48 / 1.68 | 1.84 / 2.08 |
| Offscreen despawns | 4 / 9 | 8 / 4 |
| Mean speed | 17.6 / 17.0 km/h | 17.4 / 16.5 km/h |
| Mean physics | 7.24 / 7.36 ms | 6.29 / 6.92 ms |
| Traffic AI per physics frame / call | 0.824 / 0.111 and 0.843 / 0.112 ms | 0.752 / 0.102 and 0.793 / 0.107 ms |
| Manager per physics frame | 0.213 / 0.209 ms | 0.199 / 0.214 ms |
| Bus AI per physics frame | 0.134 / 0.131 ms | 0.124 / 0.129 ms |
| Police AI per physics frame | 0.003 / 0.016 ms | 0.028 / 0.003 ms |
| Speed trend reversals per car-minute | Uninstrumented / 18.59 | 17.61 / 16.83 |
| Sampled completed passes | Uninstrumented / 0 | 0 / 0 |
| Mean speed as a share of the AI path limit | Uninstrumented / 42.4% | 43.4% / 41.5% |

The final traffic replays reduced total impacts, speed trend reversals and measured CPU time. The box occupancy peak and mean remained higher. There were 10 deadlocks with 7 resolutions, compared with 11 deadlocks and 10 resolutions at baseline. The test recorded zero vehicles stopped for over 20 seconds outside red-light queues in both builds.
