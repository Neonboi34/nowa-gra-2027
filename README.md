# Nowa Gra 2027

Top-down 2.5D open world (w duchu pierwszych GTA) w alternatywnych Polskach 2027. Silnik: Godot 4.7.2 w podwójnej precyzji.

## Uruchomienie

1. Otwórz `game/project.godot` w `E:\Godot_double\Godot_v4.7.2_double.exe` (nie w zwykłym Godocie: projekt wymaga builda `precision=double`).
2. F5.

Sterowanie: WASD chód / jazda, Shift bieg, F wsiądź / wysiądź, Spacja ręczny, kółko myszy zoom, trzymaj F3 debug.

## Struktura

- `game/` projekt Godota (`scripts/`, `scenes/`, `data/`, `tests/`)
- `game/data/worlds/<świat>/<region>/` dane mapy generowane z OSM (nie edytować ręcznie, nadpisze je generator)
- `tools/osm/` generator mapy (Python, venv w `tools/.venv`)

## Generowanie mapy

```
tools/.venv/Scripts/python -I tools/osm/build_region.py --src tools/osm/cache/<plik>.json --out game/data/worlds/normal --region podlasie --bbox S,W,N,E --spawn lat,lon
tools/.venv/Scripts/python -I tools/osm/preview.py game/data/worlds/normal/podlasie podglad.png
```

Skala 1:25, odwzorowanie PUWG 1992, 1 jednostka = 1 m gry, chunki 256 m.

## Testy (headless, bez okna gry)

```
Godot_v4.7.2_double.console.exe --headless --path game --script res://tests/smoke_world.gd
Godot_v4.7.2_double.console.exe --headless --path game --script res://tests/smoke_vehicle.gd
Godot_v4.7.2_double.console.exe --headless --path game --script res://tests/smoke_bus.gd
```

## Licencje

Dane mapy: (c) OpenStreetMap contributors, ODbL. Atrybucja musi być widoczna w grze i w napisach.
