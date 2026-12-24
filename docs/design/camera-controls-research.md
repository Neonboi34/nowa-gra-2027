# Camera and on-foot controls: research and prototype (2026-12-24)

Branch `feature/camera-controls`. Labels: [dev] developer or official, [code] read in source, [player], [review].

## What was wrong (measured, headless, 60 fps)

| Case | Before | Prototype |
|---|---|---|
| Chase, pressing A four times | headings 47, 118, -171, -101 | 90, 90, 90, 90 |
| Chase to top-down, control frame turn | 178 deg | 0 |
| Chase, walking a W-A-S-D square, view turn | 209 deg, peak 138 deg/s | 0 |
| Car start, view turn | 72 deg, peak 64 deg/s | 1 deg, peak 1 deg/s |

The car runs before and after did not start from the same view heading, so compare them loosely.

`CharLoco` is not the cause: a 180 degree run reversal takes 0.50 s with and without the facing slowdown.

## Findings

- Never change the control frame instantly; keep the old one or ease it. [dev] Haigh-Hutchinson, GDC 2005: https://media.gdcvault.com/gdc05/slides/GD_Haigh-Hutchinson_FundamentalsReal-TimeCameraDesign2.pdf
- Keep yaw steady and vary the rest. [dev] Super Mario 3D World: https://iwataasks.nintendo.com/interviews/wiiu/super-mario-3d-world/0/2
- Turn the view on a key press, in fixed steps, and remap input once. [code] Don't Starve Together: https://github.com/taichunmin/dont-starve-together-game-scripts/blob/master/components/playercontroller.lua
- Character-relative keys under a view that does not turn feel inverted when walking down the screen. [player] Rustler: https://steamcommunity.com/app/844260/discussions/0/3092263995628080789/?ctp=2
- A follow camera for driving only became the default. [dev] American Fugitive: https://steamcommunity.com/app/934780/discussions/0/1640919737478091650/
- Constant zoom and angle changes caused nausea. [player] same thread.
- GTA 2 changes only position, height and zoom, never yaw or pitch. [code] https://github.com/CriminalRETeam/gta2_re/blob/690da97ac22986f1801ea2e1628fc34744118e90/Source/Camera.cpp#L294
- Chinatown Wars rotates the view and has a recentre button. [review] https://www.gamesradar.com/grand-theft-auto-chinatown-wars-hands-on/
- The Precinct: players dislike that the view keeps turning with the car after they moved it. [player] https://steamcommunity.com/app/490110/discussions/3/603031052244526151/
- Derive distance and FOV from pitch so the character keeps its size. [dev] Nesky, read in translation: https://habr.com/en/articles/272401/

Not verified: how Chinatown Wars turns the view on foot, camera rules of Hades, Tunic and Death's Door, any controlled study of these control schemes in a top-down game.

## Rules in the prototype

1. All three views share one yaw. Changing the view changes pitch, distance and FOV only.
2. On foot the yaw turns only on Z / C (90 degrees) or X (behind the character).
3. In a car the chase view follows the car at a fixed pitch. Leaving the car keeps the yaw.
4. Pause menu "On-foot controls": "Steady view" (default) or "A/D turn the character", where the view follows the character in every mode and holds while aiming.

## Open

- Next to buildings every view is still pushed to -70..-88 degrees, so the views look alike in dense streets. Candidate: rely on the cutout instead of pitch.
- Zoom still changes with car speed (character size x1.16 to x1.53 during a start).
