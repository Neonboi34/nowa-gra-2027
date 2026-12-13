# Vehicle handling

## Measurement

The handling benchmark uses fresh factory vehicles for each maneuver on the flat terrain fallback. Cars cannot collide with each other. Traction and braking use the production control API. The default run measures the shared vehicle behavior without player assists. The optional `--player` run applies the player steering and grip settings.

- Acceleration uses full throttle for up to 90 simulated seconds. Top speed is the highest measured speed.
- Braking starts at the stated speed and measures displacement until the car slows below 0.4 m/s. Speeds above a model's measured top speed are skipped.
- Turning uses 45% steering and a speed controller. The table reports diameter from the mean speed and yaw rate over the last three seconds. JSON also includes actual speed, peak lateral acceleration and the time to reach 0.1 rad/s of yaw.
- The rollover sweep uses full steering and one reversal, with entry speeds from 30 to 120 km/h in 10 km/h steps, up to each model's top speed. A blank threshold means the event did not occur at the eligible test speeds. Two-wheelers use their existing lean model.
- The 60 km/h handbrake test releases the brake and centers the steering after a 0.6 s application. The lift test compares peak sideslip after lifting with a steady-throttle run. The top-speed test applies a brief steering pulse and records residual yaw after release.

## Tuning targets

| Class | Target |
| --- | --- |
| Micro, compact | Light turn-in and an easy recovery when throttle is released |
| Sedan, wagon | Predictable grip and a repeatable service stop, with a calmer response from the wagon |
| Sport, luxury | More precise inputs in the sport class, with steadier steering in the luxury class |
| Van, truck, bus | Restrained steering at speed, usable low-speed lock and progressively less grip at the limit |
| Tractor | Useful grip on loose surfaces and deliberate steering response |
| Motorbike, scooter, bicycle | Distinct steering and braking feel, with the existing rider lean |

## Baseline findings and changes

- Player grip made several tall vehicles lift a wheel at 40 km/h in the J-turn sweep. The baseline box truck lifted at 90 km/h with shared controls. The revised player settings scale the extra grip down for heavy vehicles, vans, SUVs and tractors, and taper available steering as speed rises. The roll solver still determines wheel lift and tipping.
- The player micro reached 64 degrees of sideslip after the handbrake input, against 32 degrees in the sedan and 4 degrees in the bus. The rear axle now loses and recovers lateral grip progressively, with class-dependent brake behavior and some yaw damping during the slide. On two-wheelers, the same control applies a gentler rear brake with added yaw damping, and the steering cap follows the available lean more closely at speed.
- The baseline steering response at 30 km/h was about 0.05 s in passenger cars and 0.09–0.13 s in trucks and the bus. Class-dependent steering preserves quick turn-in for light cars and limits abrupt inputs at road speed.
- The player tire curve uses a smooth decline beyond peak slip. The force limit blends combined braking, throttle and cornering demand. Longitudinal tire force shifts load between axles, and a partial load-following brake bias helps the loaded axle do more work. The keyboard assist blends in countersteering around neutral and damps excessive yaw.
- The existing surface query supplies asphalt, softer shoulders, yards, grass, fields and forest. The vehicle gives the shoulder and yard a looser grip response and blends grip changes across boundaries. Rain uses the existing `Atmosphere.wetness`, including residual wetness after rain.
- Shared controls retain the existing steering cap, drivetrain and brake law. A small tire force denominator floor prevents division by zero when a driverless two-wheeler has no wheel contact. The model drive fixture supplies a rider for two-wheelers, and the optional mesh export follows the current body node layout.
- The shared procedural car body now includes front amber markers and rear reflectors. The six additions use distinct paint palettes and reuse the existing body roles, lamp and part layout, livery anchors and deformation path.

| Model | Type | Handling class |
| --- | --- | --- |
| Pipra | Modern city car | Micro |
| Kantrel | Boxy older hatchback | Compact |
| Lentara | Long estate | Wagon |
| Brenska | Compact crossover | SUV |
| Pacznik | High-roof delivery van | Van |
| Pomost | Light flatbed truck | Truck |

The traffic tables live in `game/scripts/traffic/traffic_mix.gd` in this worktree. The changes there add only the new model weights. Both player and AI still call the same Vehicle control methods.

## Before and after

Values are before → after. Circle entries show diameter in metres with actual mean km/h in parentheses. A car that cannot sustain 60 km/h under the commanded steering still reports the observed speed and diameter. A dash means the maneuver was ineligible or the event did not occur.

### Shared controls and AI-relevant limits

| Model | Top km/h | Brake 50 m | Brake 100 m | Circle 30 | Circle 60 |
| --- | ---: | ---: | ---: | ---: | ---: |
| micro | 119.5 → 119.5 | 10.18 → 10.18 | 37.32 → 37.32 | 17.5 (30.1) → 17.5 (30.1) | 41.1 (51.6) → 41.1 (51.6) |
| hatch | 181.8 → 181.8 | 9.13 → 9.13 | 34.01 → 34.01 | 17.8 (30.0) → 17.8 (30.0) | 50.7 (60.3) → 50.7 (60.3) |
| sedan | 208.4 → 208.4 | 8.97 → 8.97 | 33.98 → 33.98 | 19.0 (30.0) → 19.0 (30.0) | 48.5 (60.1) → 48.5 (60.1) |
| wagon | 192.3 → 192.3 | 9.26 → 9.26 | 34.26 → 34.26 | 20.1 (30.0) → 20.1 (30.0) | 50.9 (60.1) → 50.9 (60.1) |
| coupe | 254.5 → 254.5 | 8.70 → 8.70 | 33.88 → 33.88 | 19.4 (30.0) → 19.4 (30.0) | 47.5 (60.0) → 47.5 (60.0) |
| luxury | 244.1 → 244.1 | 8.87 → 8.87 | 34.09 → 34.09 | 21.9 (30.0) → 21.9 (30.0) | 49.8 (60.0) → 49.8 (60.0) |
| suv | 192.3 → 192.3 | 9.56 → 9.56 | 34.43 → 34.43 | 20.5 (30.0) → 20.5 (30.0) | 52.0 (60.1) → 52.0 (60.1) |
| van | 155.9 → 155.9 | 10.09 → 10.09 | 37.41 → 37.41 | 25.2 (30.1) → 25.2 (30.1) | 55.7 (60.4) → 55.7 (60.4) |
| box_truck | 110.2 → 110.2 | 12.17 → 12.17 | 46.25 → 46.25 | 30.5 (30.3) → 30.5 (30.3) | 45.3 (46.8) → 45.3 (46.8) |
| bus | 79.7 → 79.7 | 11.98 → 11.98 | — → — | 34.4 (30.2) → 34.4 (30.2) | 52.0 (49.2) → 52.0 (49.2) |
| tractor_big | 44.1 → 44.1 | — → — | — → — | 15.9 (21.1) → 15.9 (21.1) | — → — |
| moto_sport | 269.8 → 269.8 | 11.59 → 11.59 | 38.18 → 38.18 | 13.8 (30.0) → 13.8 (30.0) | 48.0 (60.0) → 48.0 (60.0) |
| moto_old | 98.7 → 98.7 | 12.03 → 12.03 | — → — | 13.8 (30.0) → 13.8 (30.0) | 35.2 (51.5) → 35.2 (51.5) |
| scooter | 48.9 → 48.9 | — → — | — → — | 10.6 (22.0) → 10.6 (22.0) | — → — |
| bicycle | 27.0 → 27.0 | — → — | — → — | — → — | — → — |

### Player controls

| Model | 0–50 s | 0–100 s | Brake 50 m | Circle 60 | Peak lateral g at 60 | First wheel lift km/h | Handbrake slip ° | Lift-off slip change ° |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| micro | 5.14 → 5.14 | 23.17 → 23.17 | 9.84 → 9.46 | 29.8 (47.8) → 24.3 (42.6) | 1.31 → 1.36 | — → — | 63.6 → 58.8 | 3.9 → 3.9 |
| hatch | 2.93 → 2.93 | 9.05 → 9.05 | 8.88 → 8.64 | 41.6 (60.2) → 40.2 (60.1) | 1.45 → 1.46 | — → — | 44.7 → 43.8 | 5.9 → 5.3 |
| sedan | 2.62 → 2.62 | 8.05 → 8.05 | 8.60 → 8.28 | 41.1 (60.1) → 41.0 (60.1) | 1.42 → 1.44 | — → — | 32.1 → 38.9 | 5.7 → 4.9 |
| wagon | 2.57 → 2.57 | 9.03 → 9.03 | 8.88 → 8.56 | 43.1 (60.1) → 44.1 (60.1) | 1.36 → 1.34 | — → — | 28.1 → 33.3 | 6.2 → 5.6 |
| coupe | 1.79 → 1.79 | 5.04 → 5.04 | 8.39 → 8.23 | 40.3 (60.0) → 39.9 (60.0) | 1.42 → 1.44 | — → — | 21.2 → 36.7 | 8.1 → 7.1 |
| luxury | 1.78 → 1.78 | 5.34 → 5.34 | 8.47 → 8.20 | 42.4 (60.0) → 44.2 (60.0) | 1.34 → 1.29 | — → — | 21.0 → 26.6 | 7.6 → 7.2 |
| suv | 2.23 → 2.23 | 7.80 → 7.80 | 9.22 → 8.67 | 44.1 (60.1) → 49.2 (60.1) | 1.34 → 1.21 | — → — | 32.7 → 39.3 | 6.9 → 7.1 |
| van | 3.77 → 3.77 | 14.18 → 14.18 | 9.70 → 9.33 | 47.8 (60.4) → 54.8 (60.4) | 1.21 → 1.07 | 90 → 100 | 25.9 → 29.0 | 4.0 → 4.0 |
| box_truck | 9.38 → 9.38 | 43.42 → 43.42 | 12.15 → 11.93 | 34.1 (43.9) → 43.5 (45.4) | 1.20 → 0.88 | 40 → 60 | 16.1 → 17.2 | 0.8 → 1.8 |
| bus | 7.98 → 7.98 | — → — | 11.93 → 11.71 | 37.6 (45.2) → 52.0 (48.6) | 0.93 → 0.79 | 40 → 60 | 3.8 → 2.9 | 0.7 → 1.8 |
| tractor_big | — → — | — → — | — → — | — → — | — → — | 40 → — | — → — | — → — |
| moto_sport | 1.14 → 1.23 | 2.34 → 2.55 | 11.31 → 10.90 | 40.5 (60.0) → 54.7 (60.0) | 1.51 → 1.09 | — → — | 31.4 → 12.8 | 167.4 → 169.8 |
| moto_old | 4.72 → 4.72 | — → — | 11.81 → 11.51 | 23.4 (45.9) → 55.5 (59.4) | 1.60 → 1.24 | — → — | 180.0 → 33.5 | 26.3 → 34.8 |
| scooter | — → — | — → — | — → — | — → — | — → — | — → — | — → — | — → — |
| bicycle | — → — | — → — | — → — | — → — | — → — | — → — | — → — | — → — |

### New models on shared controls

| Model | 0–50 s | 0–100 s | Top km/h | Brake 50 m | Brake 100 m | Circle 30 | Circle 60 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| pipra | 3.81 | 14.06 | 143.4 | 9.14 | 33.88 | 16.6 (30.0) | 38.4 (52.9) |
| kantrel | 3.67 | 11.48 | 151.7 | 10.00 | 36.70 | 18.3 (30.0) | 59.9 (60.6) |
| lentara | 3.24 | 9.33 | 197.5 | 9.02 | 33.79 | 20.5 (30.0) | 51.4 (60.2) |
| brenska | 3.30 | 9.32 | 173.5 | 9.41 | 34.22 | 18.4 (30.0) | 51.1 (60.3) |
| pacznik | 4.07 | 13.37 | 150.7 | 10.12 | 37.26 | 18.9 (30.0) | 54.4 (58.9) |
| pomost | 10.36 | 51.44 | 102.8 | 12.16 | 46.70 | 30.5 (30.3) | 44.3 (46.0) |

### Surface comparison, player sedan

| Surface | Stop from 50 km/h, metres |
| --- | ---: |
| Dry asphalt | 8.60 → 8.28 |
| Wet asphalt | 8.98 → 8.45 |
| Loose yard / gravel | 8.86 → 8.45 |
| Grass | 9.38 → 8.82 |

All catalog rows, including steering latency, full rollovers, peak sideslip, total yaw rotation and residual yaw, are available in the four benchmark JSON files.

In the player runs, the box truck and bus moved their first wheel-lift threshold from 40 to 60 km/h. The van moved from 90 to 100 km/h. The selected sweep produced wheel lift and no complete tip-over. The sport motorcycle handbrake peak dropped from 31.4 to 12.8 degrees and the older motorcycle dropped from 180.0 to 33.5 degrees. A sustained, steered lift still produced a large sideslip peak on the sport motorcycle (173.3 to 173.1 degrees). That maneuver remains a playtest risk. Top-speed steering pulses settled to below 0.01 degrees per second of residual yaw in the final player runs.

The shared-control braking distances and circle diameters match to the displayed precision. Across all existing models the largest top-speed change was under 0.01 km/h. Timings and turn diameters are flat-ground values. Traffic adds slopes, blocking and swept body overlap.


## Traffic smoke comparison

These are default runs at fixed FPS 120. The scripts count impact reports. A single contact can emit more than one report.

| Metric | Baseline | First after run | Final after run |
| --- | ---: | ---: | ---: |
| `smoke_traffic` impact reports | 0 | 1 | 2 |
| `smoke_traffic` stuck at end | 0 | 0 | 0 |
| `smoke_traffic` longest current stop | 20 s | 28 s | 20 s |
| `smoke_traffic` longest non-red stop | 5 s | 7 s | 4 s |
| `smoke_traffic` mean physics time | 7.34 ms | 6.86 ms | 6.74 ms |
| `smoke_corners` hit reports | 0 | 2 | 0 |
| `smoke_corners` distance | 28.64 km | 27.40 km | 29.13 km |
| `smoke_corners` hits per km | 0.00 | 0.07 | 0.00 |
| `smoke_corners` longest stop | 20 s | 20 s | 20 s |
| `smoke_corners` off-road samples | 2.0% | 1.7% | 1.7% |

Both smoke scripts exited zero. The final traffic run had two impact reports for the same vehicle at the same location and speed, 1.8 m/s. The first after corner run reported two moving-vans hits at the same simulated time. The final corner run returned to zero hits. The traffic test publishes impact counts and the corner test publishes hits per kilometre and longest stops. The counts varied across runs, so these runs alone do not establish the cause of the increased traffic reports.

## Validation commands

The commands below use the double-precision console build. Test output is under `tools/vehicles/cache/handling/baseline` and `tools/vehicles/cache/handling/after`. The catalog's first after run caught an out-of-bounds roof box and a drive fixture that supplied no rider on two-wheelers. The corrected run is `after/test_vehicle_models.log`.

```powershell
$env:TEMP = 'E:\wt_vehicles\tools\vehicles\cache\tmp'
$env:TMP = $env:TEMP
$env:APPDATA = $env:TEMP
$godot = 'E:\Godot_double\Godot_v4.7.2_double.console.exe'
$game = 'E:\wt_vehicles\game'

& $godot --headless --path $game --import
& $godot --headless --path $game --check-only --script res://scripts/vehicles/vehicle.gd
& $godot --headless --path $game --check-only --script res://scripts/vehicles/vehicle_models.gd
& $godot --headless --path $game --check-only --script res://scripts/traffic/traffic_mix.gd
& $godot --headless --path $game --check-only --script res://tests/bench_handling.gd
& $godot --headless --path $game --check-only --script res://tests/test_vehicle_models.gd

& $godot --headless --path $game -s res://tests/test_vehicle_models.gd --fixed-fps 60
& $godot --headless --path $game -s res://tests/test_vehicle_models.gd --fixed-fps 60 -- --dump=E:\wt_vehicles\tools\vehicles\cache\dump.json
& $godot --headless --path $game -s res://tests/test_vehicle_impacts.gd
& $godot --headless --path $game -s res://tests/test_two_wheel.gd
& $godot --headless --path $game -s res://tests/test_vehicle_entry.gd
& $godot --headless --path $game -s res://tests/smoke_vehicle.gd
& $godot --headless --path $game -s res://tests/test_traffic_mix.gd
& $godot --headless --path $game -s res://tests/smoke_traffic.gd --fixed-fps 120
& $godot --headless --path $game -s res://tests/smoke_corners.gd --fixed-fps 120

& $godot --headless --path $game --fixed-fps 120 -s res://tests/bench_handling.gd -- --label=before
& $godot --headless --path $game --fixed-fps 120 -s res://tests/bench_handling.gd -- --player --label=before-player
& $godot --headless --path $game -s res://tests/bench_handling.gd --fixed-fps 120 -- --label=after
& $godot --headless --path $game -s res://tests/bench_handling.gd --fixed-fps 120 -- --player --label=after-player
```


All eight required tests and both benchmark modes exited zero in the baseline and final suites. The final import and all five script checks exited zero. The catalog verified 107 mesh/livery/option combinations. The mesh preview was inspected from the exported geometry in `tools/vehicles/cache/handling/preview.png`.
