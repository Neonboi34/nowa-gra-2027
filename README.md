# Nowa Gra 2027

Top-down 2.5D open world (w duchu pierwszych GTA) w jednej wielkiej Polsce 2027, w świecie podobnym do naszego, ale z inną historią i geografią (szkic mapy: `docs/design/world-map-sketch.png`). Silnik: Godot 4.7.2 w podwójnej precyzji.

## Uruchomienie

1. Otwórz `game/project.godot` w `E:\Godot_double\Godot_v4.7.2_double.exe` (nie w zwykłym Godocie: projekt wymaga builda `precision=double`).
2. F5.

Sterowanie: WASD chód / jazda, Shift bieg, F wsiądź / wysiądź, Spacja ręczny, kółko myszy zoom, I otwiera torbę na postoju (pieszo).

### Torba ramienna

Postać ma torbę na stałe od początku gry. Na suchym lądzie zatrzymaj się, zakończ celowanie lub przeładowanie i wciśnij I. I lub Esc zamyka torbę.

Zebrana broń trafia na siatkę 8 × 5. Gdy brakuje miejsca w jednym kawałku, gra automatycznie porządkuje zawartość. Kliknij broń LPM, obróć ją klawiszem R i kliknij ponownie, by ją odłożyć. Zielony obrys oznacza wolne miejsce, czerwony oznacza kolizję lub wyjście poza siatkę. PPM anuluje przenoszenie. Poza przenoszeniem PPM lub dwuklik wybiera broń.

## Struktura

- `game/` projekt Godota (`scripts/`, `scenes/`, `data/`, `tests/`)
- `game/data/worlds/<świat>/<region>/` dane mapy generowane z OSM (nie edytować ręcznie, nadpisze je generator)
- `tools/osm/` generator mapy (Python, venv w `tools/.venv`)

## Generowanie mapy

Województwo podlaskie budujemy kawałkami. Gotowy kawałek: `podlasie_south` (Białystok - Zabłudów - Michałowo - Bielsk Podlaski - Hajnówka, ~38 km² gry, ~25 min). Miasta (`place=city`) i miasteczka (`place=town`) mają pełną siatkę ulic i zabudowę, między nimi są drogi od motorway do tertiary, kolej, rzeki, jeziora, lasy, pola i mokradła. Wsie nie mają własnych ulic, ale generator stawia przy drogach zagrody tam, gdzie GUGiK LoD1 pokazuje prawdziwą zabudowę wiejską (patrz niżej). Wszystkie kawałki używają tych samych centrów warpu (wszystkie miasta województwa), więc mają wspólne współrzędne gry.

1. Wyciąg Geofabrik (~80 MB) do `tools/osm/cache/pbf/`: `https://download.geofabrik.de/europe/poland/podlaskie-latest.osm.pbf`
2. Filtrowanie PBF (pyosmium, ~4 min). Poza strefami miast zostają tylko drogi główne i warstwy terenu:

```
tools/.venv/Scripts/python -I tools/osm/extract_pbf.py --pbf tools/osm/cache/pbf/podlaskie-latest.osm.pbf --out tools/osm/cache/voiv
```

3. Wycięcie kawałka (~20 s; zostają wszystkie węzły miast i miasteczek, żeby warp był wspólny):

```
tools/.venv/Scripts/python -I tools/osm/clip_src.py --src-dir tools/osm/cache/voiv --out tools/osm/cache/south --bbox 52.70,22.93,53.24,23.72
```

3b. Dane GUGiK (NMT 1 m z LIDAR-u, przeskalowany do 5 m, oraz budynki 3D LoD1 dla powiatów TERYT) i ważne budynki z OSM; ~1,7 h przy pierwszym pobraniu, potem z cache `tools/osm/cache/gugik/`:

```
tools/.venv/Scripts/python -I tools/osm/fetch_gugik.py --bbox 52.70,22.93,53.24,23.72 --nmt --lod1 2061,2002,2003,2005,2008,2010,2011,2013 --name podlasie_south --workers 8
tools/.venv/Scripts/python -I tools/osm/extract_landmarks.py --pbf tools/osm/cache/pbf/podlaskie-latest.osm.pbf --bbox 52.70,22.93,53.24,23.72 --out tools/osm/cache/south/landmarks.json
tools/.venv/Scripts/python -I tools/osm/extract_villages.py --pbf tools/osm/cache/pbf/podlaskie-latest.osm.pbf --bbox 52.70,22.93,53.24,23.72 --out tools/osm/cache/south/villages.json
```

4. Region:

```
tools/.venv/Scripts/python -I tools/osm/build_region.py --src tools/osm/cache/south/main.json --buildings tools/osm/cache/south/buildings.json --signals tools/osm/cache/south/signals.json --lod1 tools/osm/cache/gugik/lod1_podlasie_south.json.gz --landmarks tools/osm/cache/south/landmarks.json --villages tools/osm/cache/south/villages.json --parkdetail tools/osm/cache/south/parkdetail.json --plazas tools/osm/cache/south/plazas.json --fields --water tools/osm/cache/south/water.json --out game/data/worlds/normal --region podlasie_south --bbox 52.70,22.93,53.24,23.72 --spawn 53.13162,23.15907 --stage-cache
tools/.venv/Scripts/python -I tools/osm/preview.py game/data/worlds/normal/podlasie_south podglad.png
```

Przycinanie ulic w miastach (`cityprune.py`) i dogęszczanie zabudowy są włączone domyślnie; `--no-cityprune` / `--no-cityfill` wyłączają je do porównań. Pełny build `podlasie_south` trwa ok. 46 min + teren.

`build_region.py` zapisuje też `walks.json.gz`, graf pieszych: linie chodników 1,25 m od krawężnika, ścieżki OSM (footway, path, pedestrian, living_street, cycleway) i ścieżki w parkach, przejścia przy skrzyżowaniach (przy sygnalizacji w miejscu zebry) oraz przejścia z OSM (`footway=crossing`) w środku kwartału. Przejścia na drogach primary/secondary/tertiary, przy rondach i oznaczone w OSM dostają zebrę w warstwie `marks`. Krawędź: `[a, b, rodzaj (0 chodnik, 1 ścieżka, 2 przejście), szerokość x10, punkty]`, przejście ma jeszcze `[krawędź drogi, węzeł skrzyżowania lub -1, zebra]`.

Szybkie iteracje nad grafem pieszych: `--walk-stage` liczy wszystko do grafu, zapisuje `walks.json.gz` i cache wejść `tools/osm/cache/<kawałek>/walkin_<region>.pkl` (z `--stage-cache`) i kończy bez chunków; `--walk-only` przelicza sam graf z tego cache w kilkadziesiąt sekund. Zebry trafiają do chunków tylko przy pełnym buildzie.

Teren (po `build_region.py`, nadpisuje `height.bin` i sekcję `terrain` w `region.json`, ~3 min):

```
tools/.venv/Scripts/python -I tools/osm/build_terrain.py --src tools/osm/cache/south/main.json --region-dir game/data/worlds/normal/podlasie_south --preview tools/osm/cache/south/terrain_preview.png
```

Wysokości: NMT GUGiK (`--dem gugik`, domyślnie; arkusze PUWG 1992 i PL-2000 przeliczone na wspólną siatkę 5 m), poza zasięgiem danych Terrain Tiles (AWS Open Data, terrarium; SRTM + EU-DEM, cache `tools/osm/cache/dem/`). Wygładzanie w skali rzeczywistej (50 m dla NMT, 180 m dla terrarium) i w grze (14 m), pionowo x0.3 względem rzeczywistości, spadek ograniczony do 7%, drogi mają własny profil (maks. 5%) wcięty w teren, woda w obniżeniach.

Ważne budynki (kościoły, ratusze, dworce, pałace, muzea, uczelnie, szpitale, zabytki) dostają zarezerwowane działki w prawdziwym miejscu (`region.json` -> `landmarks`, budynek `k: landmark`, `lm`: id OSM). Działka ma prawdziwy obrys ściśnięty w poziomie współczynnikiem `k` (0.25-1), wysokość jest prawdziwa z LoD1. Na razie stoi tam prosty placeholder pod model od grafików.

Wsie (`gen_villages`, wymaga `--lod1`): budynki LoD1 poza miastami są przypisywane do najbliższej drogi (primary..residential, do 14 m gry). Tam, gdzie w oknie +-12 m wzdłuż drogi jest co najmniej 6 prawdziwych budynków, powstaje działka: zagroda podlaska (dom szczytem do drogi, obora z boku, stodoła w poprzek z tyłu, rodzaj budynku `barn`) albo dom podmiejski z szopą. Działki mają płot z bramą, sad i drewutnię i są wycięte z pól i lasu. W skali 1:25 jedna zagroda w grze odpowiada ~450 m prawdziwej wiejskiej ulicy. Nazwy wsi i przysiółków z `villages.json` trafiają do `places` w `region.json` (nazwy lokalizacji w HUD), ale nie do warpu.

Ulice wsi (opcjonalne, `--village-roads`): `extract_pbf.py` odrzuca drogi residential/unclassified poza strefami miast, więc większość wsi nie ma ulicy. `tools/osm/extract_village_roads.py --pbf ... --villages tools/osm/cache/south/villages.json --bbox 52.70,22.93,53.24,23.72 --out tools/osm/cache/south/village_roads.json` (~40 s) zapisuje takie drogi w promieniu 3 km od wsi. `village_roads.py` (wywoływane z `build_region.py`, ~4 s) dla wsi z >= 10 budynków LoD1 w 300 m wybiera najlepszą ulicę (najwięcej budynków w 50 m, do 2,5 km), dołącza ją do sieci (najkrótszy łącznik do zachowanej drogi) i oddaje jako `unclassified` z flagą `vs` na krawędzi. Ulice wsi nie dostają chodników ani zatok parkingowych i nie są przycinane przez roadfix/cityprune. Wsie w dysku warpu miasta są pomijane. Ronda powstają tylko tam, gdzie powstałyby bez ulic wsi, a końce ulic są przycinane (ogony za ostatnią zabudową, haczyki i ostre zakręty na końcu). Bez flagi wynik generatora jest taki sam jak dawniej; z flagą pierwszy etap robi dodatkowy `select_roads` (~85 s na całym podlasie_south). Metryki: `tools/osm/village_metrics.py <region_dir> --villages ...`.

Wygląd ulicówki (gen_villages + gra): zagrody są obracane do stycznej drogi w środku frontu działki (nie do cięciwy), front działki to niski sztachetowy płot przy poboczu w jednym kolorze na działkę (brąz, czerwień, zieleń, błękit; prop 37 `picket`, 5. element = indeks koloru), przy wjazdach do wsi stoją krzyże przydrożne (prop 38 `cross`, 5. element 0 = łaciński, 1 = prawosławny, gdy w 300 m jest cerkiew), a we wsi najwyżej jedna kapliczka (prop 18). Budynki wsi mają w chunku `"st": "vil"` i dostają w grze paletę wiejską (drewno, ochra, przygaszony błękit i zieleń, dachy z blachy czerwone/niebieskie/zielone albo eternit) zamiast miejskiej.

Rynki i place (`--plazas`, `warp.PLAZAS`): chronione place z prawdziwym obrysem OSM w skali 1:2 (bańka warpu `plaza`, rdzeń w metrach rzeczywistych), z kostką pieszą, prawdziwymi obrysami pierzei w stylu `rynek`, ławkami, latarniami i bez ruchu przez plac. Teraz: Rynek Kościuszki (Białystok), Plac Ratuszowy (Bielsk Podlaski, relacja OSM `r7186784`, rdzeń 100 m) i Rynek 11 Listopada (Choroszcz, `r11330719`, rdzeń 125 m); Zabłudów nie ma placu (decyzja właściciela). Wpis w `PLAZAS` ma `city` (miasto lub miasteczko będące gospodarzem skali), opcjonalne `osm` (id obszaru `w...`/`r...`; bez niego plac to `place=square` o danej nazwie), `lat`/`lon` środka, `scale` i `core`. Po zmianie listy trzeba odświeżyć dane: `tools/.venv/Scripts/python -I tools/osm/extract_plazas.py --pbf tools/osm/cache/pbf/podlaskie-latest.osm.pbf --out tools/osm/cache/south/plazas.json` (~3 min), potem przebudować region i teren. Każda bańka przesuwa globalnie współrzędne gry (80-120 m w podlasie_south), dlatego przypięte miejsca śledzą warp przez kotwicę.

Przypięte miejsca (`--pins <katalog>`, domyślnie `tools/osm/pins`, pusty ciąg wyłącza): `tools/osm/pin_spot.py create --name <nazwa> --seed x,z --anchor x,z --plazas "<aktywne wtedy place>"` zapisuje z zatwierdzonych chunków `game/data/worlds/normal/podlasie_south` wielokąt wokół miejsca, jego budynki, propsy, drzewa, piksele splatu i geometrię dróg do kontroli kawałek sieci ulic (krawędzie, ronda, miejsca parkingowe, warstwy jezdni, chodników, krawężników i oznakowania w promieniu 70 m od kotwicy) oraz kotwicę (pozycja rzeczywista i stara pozycja w grze) w `tools/osm/pins/<nazwa>.json`. `build_region.py` po wygenerowaniu zastępuje wszystko wewnątrz wielokąta przypiętymi obiektami przesuniętymi o delta = nowy warp(kotwica) - stara pozycja i drukuje `PIN AUDIT` (ostrzeżenie `PIN WARNING`, gdy przypięty obiekt nachodzi na nową drogę, chodnik lub budynek). Aktualnie przypięte: podwórze przy ul. Surażskiej w Zabłudowie (14335, -1200). Kontrola po przebudowie: `tools/osm/pin_spot.py check tools/osm/pins/zabludow_surazska.json <katalog regionu>`.

Skala 1:25, odwzorowanie PUWG 1992, 1 jednostka = 1 m gry, chunki 256 m.

## Testy (headless, bez okna gry)

```
Godot_v4.7.2_double.console.exe --headless --path game --script res://tests/smoke_world.gd
Godot_v4.7.2_double.console.exe --headless --path game --script res://tests/smoke_vehicle.gd
Godot_v4.7.2_double.console.exe --headless --path game --script res://tests/smoke_bus.gd
```

## Licencje

Dane mapy: (c) OpenStreetMap contributors, ODbL. Atrybucja musi być widoczna w grze i w napisach.
Dane wysokości: Terrain Tiles (Tilezen, AWS Open Data) z SRTM (NASA, domena publiczna) i EU-DEM (Produced using Copernicus data and information funded by the European Union - EU-DEM layers). Przed premierą sprawdzić pełną listę atrybucji: https://github.com/tilezen/joerd/blob/master/docs/attribution.md
